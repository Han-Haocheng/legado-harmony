package kotlinx.coroutines.channels

import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.FlowCollector
import kotlinx.coroutines.flow.ProducerScope

/** 边界替身：kotlinx.coroutines.channels.Channel + awaitClose（发送即记录；接收侧可回放历史）。 */
class Channel<T> {
    private val sent: MutableList<T> = mutableListOf()
    private val collectors: MutableList<FlowCollector<T>> = mutableListOf()

    suspend fun send(element: T) {
        sent.add(element)
        for (collector in collectors.toList()) {
            collector.emit(element)
        }
    }

    fun receiveAsFlowFlow(): Flow<T> = object : Flow<T> {
        override fun collect(collector: FlowCollector<T>) {
            val history = sent.toList()
            sent.clear()
            collectors.add(collector)
            for (element in history) {
                collector.emit(element)
            }
        }
    }
}

fun <T> ProducerScope<T>.awaitClose(block: () -> Unit) {
}
