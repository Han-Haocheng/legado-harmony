package kotlinx.coroutines.sync

import kotlin.coroutines.Continuation
import kotlin.coroutines.resume
import kotlin.coroutines.suspendCoroutine
import kotlinx.coroutines.VirtualScheduler

/**
 * 语义替身：单线程互斥量。等待者按 FIFO 排队，unlock 直接把锁交给队列头（不会出现惊群）。
 * 需要 drain() 才会推进等待者。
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

/**
 * 与上游 `kotlinx.coroutines.sync.withLock` 对齐：真实实现是 `public suspend inline fun`。
 * **必须 inline**：调用块内出现挂起点（如 SaveMarkingUseCase 的 `find` / `upsert`）时，
 * 非 inline 签名会让 kotlinc 报 "suspension functions can only be called within coroutine body"；
 * 内联后 lambda 继承协程上下文。语义不变：FIFO 等待队列、unlock 直接把锁交给队头、单线程模型。
 */
suspend inline fun <T> Mutex.withLock(block: () -> T): T {
    lock()
    try {
        return block()
    } finally {
        unlock()
    }
}
