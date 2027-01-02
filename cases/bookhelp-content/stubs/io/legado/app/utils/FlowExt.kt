package io.legado.app.utils

import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.FlowCollector

/** [case-glue] 边界替身：上游 utils/FlowExtensions.kt 的 onEachParallel —— 同步顺序执行 action（无并发交错）。 */
fun <T> Flow<T>.onEachParallel(concurrency: Int, action: suspend (T) -> Unit): Flow<T> = object : Flow<T> {
    override suspend fun collect(collector: FlowCollector<T>) {
        this@onEachParallel.collect(object : FlowCollector<T> {
            override suspend fun emit(value: T) {
                action(value)
                collector.emit(value)
            }
        })
    }
}
