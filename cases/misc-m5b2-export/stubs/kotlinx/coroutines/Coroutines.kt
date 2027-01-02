package kotlinx.coroutines

import kotlin.coroutines.Continuation
import kotlin.coroutines.CoroutineContext
import kotlin.coroutines.EmptyCoroutineContext
import kotlin.coroutines.startCoroutine

object TestScheduler {
    private var now: Long = 1767225600000L
    private var spins: Int = 0

    fun currentTime(): Long {
        spins++
        if (spins >= 64) {
            spins = 0
            now += 100
        }
        return now
    }

    fun reset() {
        spins = 0
    }
}

/** 边界替身：kotlinx.coroutines 最小同步实现（launch 同步跑到挂起点；本用例无 suspend 挂起点）。 */
class Job : CoroutineContext.Element {
    override val key: CoroutineContext.Key<*> get() = Key
    internal var active: Boolean = true
    internal var parent: Job? = null
    internal var cancelledFlag: Boolean = false

    val isCancelled: Boolean get() = cancelledFlag
    val isActive: Boolean get() = active && (parent?.isActive ?: true)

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

object Dispatchers {
    val IO: CoroutineDispatcher = object : CoroutineDispatcher() {}
    val Default: CoroutineDispatcher = IO
    val Main: CoroutineDispatcher = IO
}

val CoroutineContext.isActive: Boolean get() = this[Job]?.isActive ?: true
val CoroutineScope.isActive: Boolean get() = coroutineContext.isActive

fun CoroutineScope.cancel() {
    coroutineContext[Job]?.cancel()
}

fun CoroutineScope.ensureActive() {
    val job = coroutineContext[Job]
    if (job != null && !job.isActive) throw IllegalStateException("Job cancelled")
}

fun CoroutineContext.ensureActive() {
    val job = this[Job]
    if (job != null && !job.isActive) throw IllegalStateException("Job cancelled")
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
        override val context: CoroutineContext get() = merged

        override fun resumeWith(result: Result<Unit>) {
            job.active = false
            val failure = result.exceptionOrNull()
            if (failure != null) throw failure
        }
    })
    return job
}

suspend fun <R> coroutineScope(block: suspend CoroutineScope.() -> R): R {
    return block(ContextScope(EmptyCoroutineContext))
}