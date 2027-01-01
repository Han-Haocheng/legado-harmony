package kotlinx.coroutines.flow

import kotlin.coroutines.CoroutineContext

/** 边界替身：覆盖本批闭包用到的 Flow 子集（fun interface 使 .collect { } 走 SAM，与真实 kotlinx 一致）。 */
fun interface FlowCollector<in T> {
    suspend fun emit(value: T)
}

interface Flow<out T> {
    suspend fun collect(collector: FlowCollector<T>)
}

suspend fun <T> Flow<T>.toList(): List<T> {
    val result = mutableListOf<T>()
    collect(object : FlowCollector<T> {
        override suspend fun emit(value: T) {
            result.add(value)
        }
    })
    return result
}

fun <T> flow(block: suspend FlowCollector<T>.() -> Unit): Flow<T> = object : Flow<T> {
    override suspend fun collect(collector: FlowCollector<T>) {
        collector.block()
    }
}

fun <T> Flow<T>.flowOn(context: CoroutineContext): Flow<T> = this
