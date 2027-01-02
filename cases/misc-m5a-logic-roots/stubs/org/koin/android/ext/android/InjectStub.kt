package org.koin.android.ext.android

import org.koin.core.context.GlobalContext

/** 边界替身：org.koin.android.ext.android.inject（by inject<T>() 从会话注册表取实例）。 */
inline fun <reified T : Any> Any.inject(): Lazy<T> = lazy {
    GlobalContext.get().get(T::class)
}
