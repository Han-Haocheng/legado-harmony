package org.koin.core.context

import kotlin.reflect.KClass

/** 边界替身：org.koin.core.context.GlobalContext（最小注册表；harness 注册、inject 解析）。 */
class KoinStub {
    private val registry: MutableMap<KClass<*>, Any> = mutableMapOf()

    fun <T : Any> register(clazz: KClass<T>, instance: T) {
        registry[clazz] = instance
    }

    @Suppress("UNCHECKED_CAST")
    fun <T : Any> get(clazz: KClass<T>): T = registry[clazz] as T

    fun clear() {
        registry.clear()
    }
}

object GlobalContext {
    private val koin: KoinStub = KoinStub()

    fun get(): KoinStub = koin
}
