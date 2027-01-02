package kotlinx.coroutines.flow

/** [case-glue] 边界替身：BookHelp.saveImages/flowImages 用到的 asFlow / toList（同步收集）。 */
fun <T> List<T>.asFlow(): Flow<T> = flow {
    for (item in this@asFlow) emit(item)
}

suspend fun <T> Flow<T>.toList(): List<T> {
    val out = ArrayList<T>()
    this.collect(object : FlowCollector<T> {
        override suspend fun emit(value: T) { out.add(value) }
    })
    return out
}
