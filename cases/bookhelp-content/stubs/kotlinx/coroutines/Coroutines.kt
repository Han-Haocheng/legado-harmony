package kotlinx.coroutines

import java.util.PriorityQueue
import kotlin.coroutines.Continuation
import kotlin.coroutines.CoroutineContext
import kotlin.coroutines.EmptyCoroutineContext
import kotlin.coroutines.coroutineContext
import kotlin.coroutines.resume
import kotlin.coroutines.startCoroutine
import kotlin.coroutines.suspendCoroutine

/**
 * 边界替身：最小确定性协程运行时（虚拟时钟 + 可挂起调度）。
 *
 * CacheBook/CacheBookService 的 delay/launch/execute/await/flow 依赖在此以确定性方式模拟：
 *  - 虚拟时钟固定起点 1767225600000L（2026-01-01T00:00:00Z），只有 TestScheduler.advance/steps 推进；
 *  - delay(ms) 挂起并把续体放到虚拟时间 now+ms；launch 立即跑到第一个挂起点；
 *  - 并发语义不做真实线程并行（flatMapMerge / Executor 都是顺序完成）；
 *  - withTimeout 仅为直通（不模拟超时），Mutex.withLock 仅顺序直通（单线程下无争用）。
 */
object TestScheduler {
    private class Task(val time: Long, val seq: Long, val block: () -> Unit)
    private var seq: Long = 0
    private var now: Long = BASE_TIME
    private var spinReads: Int = 0
    private val queue = PriorityQueue<Task>(compareBy<Task>({ it.time }, { it.seq }))

    const val BASE_TIME: Long = 1767225600000L

    /**
     * 忙等补偿：上游 CacheBook.updateSummary 的 100ms 节流 + runDownloadLoop 的忙等自旋
     * 在真实时间里靠墙钟推进结束；虚拟时钟冻结时会把自旋变成死循环。
     * 约定：连续 64 次读时间且期间没有任何调度步 → 时钟推进 100ms（Kotlin 与 TS 重放同一约定）。
     */
    fun currentTime(): Long {
        spinReads++
        if (spinReads >= 64) {
            spinReads = 0
            now += 100
        }
        return now
    }

    fun schedule(delayMs: Long, block: () -> Unit) {
        queue.add(Task(now + delayMs, seq++, block))
    }

    fun step(): Boolean {
        val task = queue.poll() ?: return false
        spinReads = 0
        if (task.time > now) now = task.time
        task.block()
        return true
    }

    fun steps(count: Int): Int {
        var done = 0
        while (done < count && step()) done++
        return done
    }

    /** 只执行虚拟时间已到期（<= now）的任务，不推进时钟（避免顺手触发 1s ticker）。 */
    fun runCurrent(limit: Int = 200): Int {
        var done = 0
        while (done < limit) {
            val peek = queue.peek() ?: break
            if (peek.time > now) break
            step()
            done++
        }
        return done
    }

    fun advance(deltaMs: Long) {
        spinReads = 0
        val target = now + deltaMs
        while (true) {
            val peek = queue.peek() ?: break
            if (peek.time > target) break
            step()
        }
        now = target
    }

    fun reset() {
        queue.clear()
        seq = 0
        spinReads = 0
        now = maxOf(now, BASE_TIME) + 1000
    }

    fun pending(): Int = queue.size
}

open class CancellationException(message: String?) : Exception(message)

class TimeoutCancellationException(message: String) : CancellationException(message)

class Job : CoroutineContext.Element {
    override val key: CoroutineContext.Key<*> get() = Key
    internal var active: Boolean = true
    internal var parent: Job? = null
    internal var cancelledFlag: Boolean = false

    var isCancelled: Boolean
        get() = cancelledFlag
        internal set(value) { cancelledFlag = value }

    val isActive: Boolean
        get() = active && (parent?.isActive ?: true)

    fun cancel() {
        cancelledFlag = true
        active = false
    }

    companion object Key : CoroutineContext.Key<Job>
}

interface CoroutineScope {
    val coroutineContext: CoroutineContext
}

class ContextScope(override val coroutineContext: CoroutineContext) : CoroutineScope

fun CoroutineScope(context: CoroutineContext): CoroutineScope = ContextScope(context)

fun SupervisorJob(): Job = Job()

open class CoroutineDispatcher : CoroutineContext.Element {
    override val key: CoroutineContext.Key<*> get() = Key
    companion object Key : CoroutineContext.Key<CoroutineDispatcher>
}

abstract class ExecutorCoroutineDispatcher : CoroutineDispatcher() {
    abstract fun close()
}

object Dispatchers {
    val IO: CoroutineDispatcher = object : CoroutineDispatcher() {}
    val Default: CoroutineDispatcher = IO
    val Main: CoroutineDispatcher = IO
}

fun java.util.concurrent.Executor.asCoroutineDispatcher(): ExecutorCoroutineDispatcher =
    object : ExecutorCoroutineDispatcher() {
        override fun close() {
        }
    }

enum class CoroutineStart {
    DEFAULT,
    LAZY,
    UNDISPATCHED,
    ATOMIC
}

val CoroutineContext.isActive: Boolean
    get() = this[Job]?.isActive ?: true

val CoroutineScope.isActive: Boolean
    get() = coroutineContext.isActive

suspend fun currentCoroutineContext(): CoroutineContext = coroutineContext

fun CoroutineScope.cancel() {
    coroutineContext[Job]?.cancel()
}

fun CoroutineScope.launch(
    context: CoroutineContext = EmptyCoroutineContext,
    block: suspend CoroutineScope.() -> Unit
): Job {
    val parent: Job? = coroutineContext[Job]
    val job = Job()
    job.parent = parent
    val merged: CoroutineContext = coroutineContext + context + job
    val scope = ContextScope(merged)
    block.startCoroutine(scope, object : Continuation<Unit> {
        override val context: CoroutineContext
            get() = merged

        override fun resumeWith(result: Result<Unit>) {
            job.active = false
            val failure = result.exceptionOrNull()
            if (failure != null) {
                throw failure
            }
        }
    })
    return job
}

suspend fun <T> withContext(context: CoroutineContext, block: suspend CoroutineScope.() -> T): T {
    return block(ContextScope(coroutineContext))
}

suspend fun <R> coroutineScope(block: suspend CoroutineScope.() -> R): R {
    return block(ContextScope(coroutineContext))
}

suspend fun <T> withTimeout(timeMillis: Long, block: suspend CoroutineScope.() -> T): T {
    return block(ContextScope(coroutineContext))
}

suspend fun delay(millis: Long) {
    if (millis <= 0L) return
    suspendCoroutine<Unit> { cont ->
        TestScheduler.schedule(millis) { cont.resume(Unit) }
    }
}

class CompletableDeferred<T> {
    private var done: Boolean = false
    private var value: T? = null
    private val waiters = mutableListOf<Continuation<T>>()

    fun complete(value: T): Boolean {
        if (done) return false
        done = true
        this.value = value
        val list = waiters.toList()
        waiters.clear()
        for (cont in list) {
            TestScheduler.schedule(0) { cont.resume(value) }
        }
        return true
    }

    suspend fun await(): T {
        if (done) return value as T
        return suspendCoroutine { cont -> waiters.add(cont) }
    }
}

fun <T> runBlocking(block: suspend CoroutineScope.() -> T): T {
    var result: Result<T>? = null
    val scope = ContextScope(EmptyCoroutineContext)
    block.startCoroutine(scope, object : Continuation<T> {
        override val context: CoroutineContext
            get() = EmptyCoroutineContext

        override fun resumeWith(r: Result<T>) {
            result = r
        }
    })
    var guard = 0
    while (result == null && guard < 2000) {
        if (!TestScheduler.step()) break
        guard++
    }
    val r = result ?: throw IllegalStateException("runBlocking: did not complete")
    return r.getOrThrow()
}
