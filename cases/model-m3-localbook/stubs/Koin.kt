package org.koin.core.context

/** [case-glue] 边界替身：Koin GlobalContext.get().get<T>() 注册表。 */
class Koin {
    inline fun <reified T : Any> get(): T = GlobalContext.registry[T::class.java] as T
}

object GlobalContext {
    val registry = HashMap<Class<*>, Any>()
    @JvmStatic
    fun get(): Koin = Koin()
    fun <T : Any> register(clazz: Class<T>, value: T) { registry[clazz] = value }
}
