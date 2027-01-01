package kotlinx.coroutines

import kotlin.coroutines.Continuation
import kotlin.coroutines.CoroutineContext
import kotlin.coroutines.EmptyCoroutineContext
import kotlin.coroutines.startCoroutine

/** [case-glue] 边界替身：Dispatchers.IO + withContext（同步直通；单线程确定性）。 */
object Dispatchers {
    val IO: String = "IO"
    val Default: String = "Default"
}

suspend fun <T> withContext(dispatcher: Any?, block: suspend () -> T): T = block()

/** [case-glue] 同步 runBlocking：桩 withContext 不真挂起，用 startCoroutine 取回结果。 */
fun <T> runBlocking(block: suspend () -> T): T {
    var result: Result<T>? = null
    block.startCoroutine(object : Continuation<T> {
        override val context: CoroutineContext = EmptyCoroutineContext
        override fun resumeWith(r: Result<T>) { result = r }
    })
    return result!!.getOrThrow()
}
