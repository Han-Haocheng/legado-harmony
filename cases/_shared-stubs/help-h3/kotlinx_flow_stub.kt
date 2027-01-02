package kotlinx.coroutines.flow

/** 边界替身：kotlinx.coroutines.flow.Flow + first()（单值一次性读取） */
interface Flow<out T> {
    suspend fun collectValue(): T
}

suspend fun <T> Flow<T>.first(): T = collectValue()