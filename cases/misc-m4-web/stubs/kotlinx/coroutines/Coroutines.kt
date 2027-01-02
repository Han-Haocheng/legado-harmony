package kotlinx.coroutines

import kotlin.coroutines.Continuation
import kotlin.coroutines.CoroutineContext
import kotlin.coroutines.EmptyCoroutineContext
import kotlin.coroutines.startCoroutine

/**
 * 边界替身：kotlinx.coroutines 的最小面（本仓库没有 coroutines-core 依赖）。
 * 只承载 5 个上游文件用到的符号：CoroutineScope/launch/Dispatchers/Job/runBlocking/withContext/CancellationException。
 * 语义：launch 同步跑完 block（上游在 CIO 线程池里异步跑），runBlocking 要求协程不发生真实挂起。
 */
interface CoroutineScope {
    val coroutineContext: CoroutineContext
}

class Job {
    var isCancelled: Boolean = false
    fun cancel() {
        isCancelled = true
    }
}

object Dispatchers {
    val IO: CoroutineContext = EmptyCoroutineContext
    val Main: CoroutineContext = EmptyCoroutineContext
}

class CancellationException(message: String? = null) : Exception(message)

fun <T> runBlocking(block: suspend () -> T): T {
    var result: Any? = null
    var failure: Throwable? = null
    var completed = false
    block.startCoroutine(object : Continuation<T> {
        override val context: CoroutineContext
            get() = EmptyCoroutineContext

        override fun resumeWith(r: Result<T>) {
            r.onSuccess { result = it }
            r.onFailure { failure = it }
            completed = true
        }
    })
    failure?.let { throw it }
    if (!completed) {
        throw IllegalStateException("stub runBlocking: coroutine suspended")
    }
    @Suppress("UNCHECKED_CAST")
    return (if (result == null) Unit else result) as T
}

fun CoroutineScope.launch(context: CoroutineContext = EmptyCoroutineContext,
                          block: suspend CoroutineScope.() -> Unit): Job {
    val job = Job()
    runBlocking { block(this@launch) }
    return job
}

suspend fun <T> withContext(context: CoroutineContext, block: suspend CoroutineScope.() -> T): T {
    val scope = object : CoroutineScope {
        override val coroutineContext: CoroutineContext = context
    }
    return block(scope)
}
