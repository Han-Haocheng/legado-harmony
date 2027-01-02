package kotlinx.coroutines

import kotlin.coroutines.CoroutineContext

/** [case-glue] 边界替身：CoroutineContext.ensureActive（单线程同步直通，不取消）。 */
fun CoroutineContext.ensureActive() {}
