package kotlinx.coroutines

/**
 * 边界替身：真实 kotlinx-coroutines 的调度器（平台面）。save 路径只在 Dispatchers.IO 上执行一次同步的
 * bookDao 查询（上游 L364-366），替身内联执行；不建模线程池、取消与背压。
 */
interface CoroutineContext

interface CoroutineDispatcher : CoroutineContext

object Dispatchers {
    val IO: CoroutineDispatcher = object : CoroutineDispatcher {}
}

suspend fun <T> withContext(context: CoroutineContext, block: suspend () -> T): T = block()
