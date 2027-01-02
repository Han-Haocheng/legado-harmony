package kotlinx.coroutines

import kotlin.coroutines.Continuation
import kotlin.coroutines.CoroutineContext
import kotlin.coroutines.EmptyCoroutineContext
import kotlin.coroutines.startCoroutine

/** 边界替身：kotlinx.coroutines 的最小面（launch 同步执行、Job、Dispatchers、withContext 直通）。 */
annotation class FlowPreview

interface CoroutineScope

object StubScope : CoroutineScope

object Dispatchers {
    val IO: Any = Any()
    object Main {
        val immediate: Any = Any()
    }
    val Default: Any = Any()
}

class StubJob {
    operator fun plus(other: Any): StubJob = this
}

fun CoroutineScope(context: Any): CoroutineScope = StubScope

fun SupervisorJob(): StubJob = StubJob()

class Job {
    var isActive: Boolean = true
    fun cancel() {
        isActive = false
    }
}

fun CoroutineScope.launch(block: suspend () -> Unit): Job {
    val job = Job()
    var failure: Throwable? = null
    block.startCoroutine(object : Continuation<Unit> {
        override val context: CoroutineContext = EmptyCoroutineContext
        override fun resumeWith(result: Result<Unit>) {
            result.exceptionOrNull()?.let { failure = it }
        }
    })
    if (failure != null) {
        throw failure!!
    }
    job.isActive = false
    return job
}

fun CoroutineScope.launch(context: Any, block: suspend () -> Unit): Job = launch(block)

suspend fun <T> withContext(context: Any, block: suspend () -> T): T = block()

suspend fun delay(millis: Long) {
}
