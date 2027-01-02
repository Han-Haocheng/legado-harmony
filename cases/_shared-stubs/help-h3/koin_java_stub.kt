package org.koin.java

/** 边界替身：org.koin.java.KoinJavaComponent.get(T::class.java)（返回 harness 注入的单例） */
object KoinJavaComponent {
    var settingsRepository: Any? = null

    @Suppress("UNCHECKED_CAST")
    fun <T> get(clazz: Class<T>): T = settingsRepository as T
}