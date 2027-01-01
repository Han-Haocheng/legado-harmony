package kotlinx.coroutines

import kotlin.coroutines.Continuation
import kotlin.coroutines.EmptyCoroutineContext
import kotlin.coroutines.startCoroutine

/** 边界替身：kotlinx.coroutines.runBlocking（同步驱动 suspend 块；LocalConfig 用 runBlocking 取 Flow.first） */
fun <T> runBlocking(block: suspend () -> T): T {
    var holder: Result<T>? = null
    block.startCoroutine(Continuation<T>(EmptyCoroutineContext) { holder = it })
    val got = holder ?: error("runBlocking stub: suspend block did not complete synchronously")
    return got.getOrThrow()
}