package kotlinx.coroutines.sync

import kotlin.coroutines.Continuation
import kotlin.coroutines.resume
import kotlin.coroutines.suspendCoroutine
import kotlinx.coroutines.VirtualScheduler

/**
 * 语义替身：单线程互斥量（内容取自 cases/_shared-stubs/coroutines/Sync.kt）。
 *
 * 与共享桩的唯一差异：withLock 声明为 `suspend inline`。上游 SaveMarkingUseCase 的
 * `saveMutex.withLock { ... }` 块里有挂起点（find / upsert），而共享桩的
 * `suspend fun <T> Mutex.withLock(block: () -> T)` 是非 inline 的，Kotlin 会报
 * "suspension functions can only be called within coroutine body"。真实 kotlinx 的 withLock
 * 本身就是 `suspend inline fun`，inline 后才能让块内挂起点继承协程上下文。
 * 语义不变：FIFO 等待队列、unlock 直接把锁交给队头、单线程模型。
 */
class Mutex {
    private var locked = false
    private val waiters: ArrayDeque<Continuation<Unit>> = ArrayDeque()

    val isLocked: Boolean get() = locked
    val waiterCount: Int get() = waiters.size

    suspend fun lock() {
        if (!locked) {
            locked = true
            return
        }
        suspendCoroutine<Unit> { continuation ->
            waiters.addLast(continuation)
        }
    }

    fun unlock() {
        if (waiters.isNotEmpty()) {
            val next = waiters.removeFirst()
            VirtualScheduler.enqueue(Runnable { next.resume(Unit) })
        } else {
            locked = false
        }
    }
}

suspend inline fun <T> Mutex.withLock(block: () -> T): T {
    lock()
    try {
        return block()
    } finally {
        unlock()
    }
}
