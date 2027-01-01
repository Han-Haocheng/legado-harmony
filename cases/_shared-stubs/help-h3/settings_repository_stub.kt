package io.legado.app.data.repository

import kotlinx.coroutines.flow.Flow

/** 边界替身：上游 SettingsRepository（LocalConfig 只用到 getPreference(...).first() 与 updatePreference） */
interface SettingsRepository {
    fun <T> getPreference(key: String, defaultValue: T): Flow<T>
    suspend fun updatePreference(key: String, value: Any?)
}

class StubSettingsRepository : SettingsRepository {
    val values = LinkedHashMap<String, Any?>()

    override fun <T> getPreference(key: String, defaultValue: T): Flow<T> = object : Flow<T> {
        @Suppress("UNCHECKED_CAST")
        override suspend fun collectValue(): T =
            if (values.containsKey(key)) values[key] as T else defaultValue
    }

    override suspend fun updatePreference(key: String, value: Any?) {
        if (value == null) values.remove(key) else values[key] = value
    }
}