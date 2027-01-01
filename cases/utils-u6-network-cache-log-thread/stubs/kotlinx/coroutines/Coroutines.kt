package kotlinx.coroutines

import kotlin.coroutines.CoroutineContext
import kotlin.coroutines.EmptyCoroutineContext

/** 最小替身（stub）：HandlerUtils.runOnIO 只用 CoroutineScope.launch(Dispatchers.IO) { }；同步执行。 */
interface CoroutineScope {
    val context: CoroutineContext
}

object Dispatchers {
    val IO: CoroutineContext = EmptyCoroutineContext
}

object TestScope : CoroutineScope {
    override val context: CoroutineContext = EmptyCoroutineContext
}

fun CoroutineScope.launch(context: CoroutineContext, block: () -> Unit): Boolean {
    block()
    return true
}
