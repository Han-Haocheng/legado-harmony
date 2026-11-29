/*
 * 边界桩：共享 cases/_shared-stubs/coroutines/Flow.kt 只给了 Flow / map / filter / first / toList，
 * 没有 flowOn；上游 BookSourceDao 的 flowGroups / flowExploreGroups / flowEnabledGroups 用到它。
 * 本切片按既有惯例（见 read-record-repository-stats 的 FlowExtras）在 case 内自备，不扩共享桩。
 * flowOn 是调度语义，单线程转写面不存在，折算为恒等。
 */
package kotlinx.coroutines.flow

import kotlin.coroutines.CoroutineContext

fun <T> Flow<T>.flowOn(context: CoroutineContext): Flow<T> = this
