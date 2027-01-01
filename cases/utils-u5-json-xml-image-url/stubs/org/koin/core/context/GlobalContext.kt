package org.koin.core.context

/** 边界替身：上游 Koin GlobalContext.get().get<T>()（本切片只取 OtherSettingsGateway）。 */
class KoinContext(val beans: MutableList<Any>) {
    inline fun <reified T : Any> get(): T = beans.filterIsInstance<T>().first()
}

object GlobalContext {
    val beans: MutableList<Any> = mutableListOf()
    fun get(): KoinContext = KoinContext(beans)
}
