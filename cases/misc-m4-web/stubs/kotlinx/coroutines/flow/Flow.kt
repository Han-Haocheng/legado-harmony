package kotlinx.coroutines.flow

/** 边界替身：kotlinx.coroutines.flow 的最小面（Flow/collect/first/flowOf）。 */
fun interface FlowCollector<in T> {
    suspend fun emit(value: T)
}

interface Flow<out T> {
    suspend fun collect(collector: FlowCollector<T>)
}

suspend fun <T> Flow<T>.first(): T {
    var result: T? = null
    var found = false
    collect {
        if (!found) {
            result = it
            found = true
        }
    }
    @Suppress("UNCHECKED_CAST")
    return result as T
}

fun <T> flowOf(vararg elements: T): Flow<T> = object : Flow<T> {
    override suspend fun collect(collector: FlowCollector<T>) {
        for (e in elements) collector.emit(e)
    }
}
