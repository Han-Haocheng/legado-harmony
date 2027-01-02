package org.koin.core.context

import kotlin.reflect.KClass

/** 边界替身：Koin GlobalContext（最小注册表；harness 注册、get<T>() 解析）。 */
class KoinStub {
    private val registry: MutableMap<KClass<*>, Any> = mutableMapOf()

    fun <T : Any> register(clazz: KClass<T>, instance: T) {
        registry[clazz] = instance
    }

    inline fun <reified T : Any> get(): T = rawGet(T::class) as T

    @PublishedApi
    internal fun rawGet(clazz: KClass<*>): Any {
        return registry[clazz] ?: throw IllegalStateException("Koin: not registered " + (clazz.simpleName ?: "?"))
    }

    fun clear() {
        registry.clear()
    }
}

object GlobalContext {
    private val koin: KoinStub = KoinStub()

    fun get(): KoinStub = koin
}
