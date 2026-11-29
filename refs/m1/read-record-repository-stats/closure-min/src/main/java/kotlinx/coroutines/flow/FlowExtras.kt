package kotlinx.coroutines.flow

/**
 * 边界桩：共享桩 coroutines/Flow.kt 只有 emit/collect/map/filter/first/toList/flow 这 7 个面，
 * 本切片的 getBookCopySessions 用到 combine 与 flowOn，因此单独补这两个（不扩共享桩，理由见 README「转写面」）。
 *
 * 语义偏差（已登记）：真实 combine 会随任一上游变化多次发射；这里每个上游只取首个快照发一次。
 * 对 getBookCopySessions 无害——它的输出只依赖两个上游的当前值，且 harness/replay 只取一次。
 * flowOn 是线程调度语义，单线程桩里退化成恒等，转写面（store.ts）同样没有调度。
 */
fun <T1, T2, R> combine(
    source1: Flow<T1>,
    source2: Flow<T2>,
    transform: suspend (T1, T2) -> R,
): Flow<R> = flow {
    val first = source1.first()
    val second = source2.first()
    emit(transform(first, second))
}

fun <T> Flow<T>.flowOn(context: Any): Flow<T> = this
