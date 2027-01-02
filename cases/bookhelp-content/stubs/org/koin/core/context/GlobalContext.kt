package org.koin.core.context

/** [case-glue] 边界替身：Koin GlobalContext（类型到实例的注册表；harness 注册两个设置 gateway）。 */
class Koin {
    private val instances = HashMap<Class<*>, Any>()
    fun <T : Any> register(clazz: Class<T>, instance: T) { instances[clazz] = instance }
    @Suppress("UNCHECKED_CAST")
    fun <T : Any> get(clazz: Class<T>): T = instances[clazz] as T
    @Suppress("UNCHECKED_CAST")
    inline fun <reified T : Any> get(): T = get(T::class.java)
}

object GlobalContext {
    private val koin = Koin()
    fun get(): Koin = koin
}
