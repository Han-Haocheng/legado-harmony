package org.koin.core.context

/** 边界替身：org.koin.core.context.GlobalContext.get().get<T>()（harness 注入 gateway 单例） */
class Koin {
    val map = HashMap<Class<*>, Any>()
    @Suppress("UNCHECKED_CAST")
    fun <T : Any> get(clazz: Class<T>): T = map[clazz] as T
    inline fun <reified T : Any> get(): T = get(T::class.java)
}

object GlobalContext {
    val koin = Koin()
    fun get(): Koin = koin
}