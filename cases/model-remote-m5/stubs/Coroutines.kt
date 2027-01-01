package kotlinx.coroutines

import kotlin.coroutines.CoroutineContext
import kotlin.coroutines.EmptyCoroutineContext
import kotlin.coroutines.startCoroutine

open class CancellationException(message: String? = null) : Exception(message)

interface CoroutineScope

enum class CoroutineStart { DEFAULT, LAZY }

object Dispatchers {
    val IO: CoroutineContext = EmptyCoroutineContext
}

suspend fun delay(ms: Long) {
    Thread.sleep(ms)
}

fun <T> runBlocking(block: suspend CoroutineScope.() -> T): T {
    var result: Result<T>? = null
    val continuation = object : kotlin.coroutines.Continuation<T> {
        override val context: CoroutineContext = EmptyCoroutineContext
        override fun resumeWith(r: Result<T>) { result = r }
    }
    val scope = object : CoroutineScope {}
    block.startCoroutine(scope, continuation)
    return result!!.getOrThrow()
}
