package io.legado.app.help.coroutine

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.CoroutineStart
import kotlin.coroutines.Continuation
import kotlin.coroutines.CoroutineContext
import kotlin.coroutines.EmptyCoroutineContext
import kotlin.coroutines.startCoroutine

/** 测试用确定性调度队列：模拟协程回调的异步派发，harness 调用 drain() 推平。 */
object FakeScheduler {
    private val queue = ArrayDeque<() -> Unit>()
    fun post(block: () -> Unit) { queue.addLast(block) }
    fun drain() {
        while (queue.isNotEmpty()) {
            queue.removeFirst()()
        }
    }
    fun clear() { queue.clear() }
}

private fun <T> runSuspendBlock(scope: CoroutineScope, block: suspend CoroutineScope.() -> T): T {
    var result: Result<T>? = null
    val continuation = object : Continuation<T> {
        override val context: CoroutineContext = EmptyCoroutineContext
        override fun resumeWith(r: Result<T>) { result = r }
    }
    block.startCoroutine(scope, continuation)
    return result!!.getOrThrow()
}

/**
 * 上游 help/coroutine/Coroutine.kt 的测试替身（B 档）：保留 onSuccess/onError/onCancel/onFinally/
 * start/cancel/timeout/complete/fail 的可观测语义，回调经 FakeScheduler 异步派发；
 * 失效范围：真实 kotlinx.coroutines 的调度器/取消传播/超时中断（timeout 只记值，不真实中断）。
 */
open class Coroutine<T>(private val action: (() -> T)? = null) {
    var timeoutMs: Long = 0L
        private set
    private var successCallback: (suspend CoroutineScope.(T) -> Unit)? = null
    private var errorCallback: (suspend CoroutineScope.(Throwable) -> Unit)? = null
    private var cancelCallback: (suspend CoroutineScope.() -> Unit)? = null
    private var finallyCallback: (suspend CoroutineScope.() -> Unit)? = null
    private val scope: CoroutineScope = object : CoroutineScope {}
    var state: String = "idle"
        private set

    fun timeout(timeMillis: Long): Coroutine<T> { timeoutMs = timeMillis; return this }
    fun timeout(timeMillis: () -> Long): Coroutine<T> = timeout(timeMillis())
    fun onSuccess(context: CoroutineContext? = null, block: suspend CoroutineScope.(T) -> Unit): Coroutine<T> {
        successCallback = block
        return this
    }
    fun onError(context: CoroutineContext? = null, block: suspend CoroutineScope.(Throwable) -> Unit): Coroutine<T> {
        errorCallback = block
        return this
    }
    fun onCancel(context: CoroutineContext? = null, block: suspend CoroutineScope.() -> Unit): Coroutine<T> {
        cancelCallback = block
        return this
    }
    fun onFinally(context: CoroutineContext? = null, block: suspend CoroutineScope.() -> Unit): Coroutine<T> {
        finallyCallback = block
        return this
    }

    fun start() {
        if (state != "idle") return
        state = "running"
        FakeScheduler.post { execute() }
    }

    protected open fun execute() {
        val act = action ?: return
        try {
            dispatchSuccess(act())
        } catch (e: Throwable) {
            dispatchError(e)
        }
    }

    private fun dispatchSuccess(value: T) {
        if (state == "cancelled") return
        state = "completed"
        val cb = successCallback
        if (cb != null) {
            try {
                runSuspendBlock(scope) { cb.invoke(scope, value) }
            } catch (e: Throwable) {
                dispatchError(e)
                return
            }
        }
        dispatchFinally()
    }

    private fun dispatchError(error: Throwable) {
        if (state == "cancelled") return
        state = "failed"
        val cb = errorCallback
        if (cb != null) {
            try {
                runSuspendBlock(scope) { cb.invoke(scope, error) }
            } catch (e: Throwable) {
                // 上游 callback 抛出会进入 job 取消；本替身只记录为失败，不再二次派发
            }
        }
        dispatchFinally()
    }

    private fun dispatchFinally() {
        val cb = finallyCallback
        if (cb != null) {
            try {
                runSuspendBlock(scope) { cb.invoke(scope) }
            } catch (e: Throwable) {
            }
        }
    }

    open fun cancel() {
        if (state == "completed" || state == "failed" || state == "cancelled") return
        state = "cancelled"
        FakeScheduler.post {
            val cb = cancelCallback
            if (cb != null) {
                try {
                    runSuspendBlock(scope) { cb.invoke(scope) }
                } catch (e: Throwable) {
                }
            }
            dispatchFinally()
        }
    }

    /** pending 任务手动完成（仅测试驱动；产品侧由 Promise resolve 等价） */
    fun complete(value: T) {
        if (state != "running") return
        FakeScheduler.post { dispatchSuccess(value) }
    }
    fun fail(error: Throwable) {
        if (state != "running") return
        FakeScheduler.post { dispatchError(error) }
    }
}

class CompositeCoroutine {
    private val resources: HashSet<Coroutine<*>> = hashSetOf()
    fun add(coroutine: Coroutine<*>): Boolean = resources.add(coroutine)
    fun delete(coroutine: Coroutine<*>): Boolean = resources.remove(coroutine)
    fun clear() {
        val snapshot = resources.toList()
        resources.clear()
        snapshot.forEach { it.cancel() }
    }
}
