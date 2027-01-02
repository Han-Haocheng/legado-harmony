package org.koin.core.component

import org.koin.core.context.GlobalContext

interface KoinComponent

inline fun <reified T : Any> KoinComponent.inject(): Lazy<T> = lazy {
    GlobalContext.get().rawGet(T::class) as T
}
