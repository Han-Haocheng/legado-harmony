package io.legado.app.utils

import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.FlowCollector
import kotlinx.coroutines.flow.flow

/** 边界替身：FlowExtensions 的 mapAsync / mapAsyncIndexed（顺序执行，保留 emit 顺序）。 */
fun <T, R> Flow<T>.mapAsync(concurrency: Int, transform: suspend (T) -> R): Flow<R> = flow {
    this@mapAsync.collect(object : FlowCollector<T> {
        override suspend fun emit(value: T) {
            emit(transform(value))
        }
    })
}

fun <T, R> Flow<T>.mapAsyncIndexed(concurrency: Int, transform: suspend (index: Int, T) -> R): Flow<R> = flow {
    var index = 0
    this@mapAsyncIndexed.collect(object : FlowCollector<T> {
        override suspend fun emit(value: T) {
            emit(transform(index, value))
            index++
        }
    })
}
