package kotlinx.coroutines.flow

import kotlin.coroutines.Continuation
import kotlin.coroutines.CoroutineContext
import kotlin.coroutines.EmptyCoroutineContext
import kotlin.coroutines.startCoroutine
import probe.Probe

/** 边界替身：flow / MutableSharedFlow / collectIndexed（同步顺序；SharedFlow.tryEmit 记录到 Probe）。 */
interface FlowCollector<in T> {
    suspend fun emit(value: T)
}

interface Flow<out T> {
    suspend fun collect(collector: FlowCollector<T>)
}

interface SharedFlow<out T> : Flow<T>

class MutableSharedFlow<T>(extraBufferCapacity: Int = 0) : SharedFlow<T> {
    fun tryEmit(value: T): Boolean {
        Probe.record("flow:" + value.toString())
        return true
    }

    override suspend fun collect(collector: FlowCollector<T>) {
    }
}

fun <T> MutableSharedFlow<T>.asSharedFlow(): SharedFlow<T> = this

fun <T> flow(block: suspend FlowCollector<T>.() -> Unit): Flow<T> = object : Flow<T> {
    override suspend fun collect(collector: FlowCollector<T>) {
        collector.block()
    }
}

suspend fun <T> Flow<T>.collectIndexed(action: suspend (index: Int, T) -> Unit) {
    var index = 0
    this.collect(object : FlowCollector<T> {
        override suspend fun emit(value: T) {
            action(index, value)
            index++
        }
    })
}

private fun runSuspend(block: suspend () -> Unit) {
    var failure: Throwable? = null
    block.startCoroutine(object : Continuation<Unit> {
        override val context: CoroutineContext get() = EmptyCoroutineContext

        override fun resumeWith(result: Result<Unit>) {
            failure = result.exceptionOrNull()
        }
    })
    failure?.let { throw it }
}
