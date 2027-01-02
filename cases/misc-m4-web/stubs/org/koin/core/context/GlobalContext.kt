package org.koin.core.context

/** 边界替身：Koin GlobalContext.get().get<T>()（按类型名注册服务）。 */
object GlobalContext {
    val services: MutableMap<String, Any> = LinkedHashMap()
    fun get(): KoinContext = KoinContext
    fun reset() {
        services.clear()
    }
}

object KoinContext {
    inline fun <reified T : Any> get(): T {
        val v = GlobalContext.services[T::class.java.name] ?: error("no koin binding for " + T::class.java.name)
        @Suppress("UNCHECKED_CAST")
        return v as T
    }
}
