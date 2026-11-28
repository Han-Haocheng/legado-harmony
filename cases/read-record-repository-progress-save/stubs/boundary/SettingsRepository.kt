package io.legado.app.data.repository

import androidx.datastore.preferences.core.Preferences
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.flow

/**
 * 边界替身：上游 SettingsRepository 是 AppConfigStore / datastore 实现（平台面，约 40KB）。
 * save 路径只读两种值：Boolean（总开关 readRecordEnabled）与 String（作者归属决定）。
 * 替身按「偏好键名 -> 值」取值；不建模快照层、落盘回灌、distinctUntilChanged —— 单线程内存模型下不可观测。
 */
class SettingsRepository(
    private val values: MutableMap<String, Any> = mutableMapOf(),
) {
    fun <T : Any> getPreference(key: Preferences.Key<T>, defaultValue: T): Flow<T> = flow {
        val raw = values[key.name]
        @Suppress("UNCHECKED_CAST")
        emit(if (raw != null) raw as T else defaultValue)
    }

    fun getString(key: String, defaultValue: String = ""): Flow<String> = flow {
        val raw = values[key]
        emit(if (raw is String) raw else defaultValue)
    }

    fun put(key: String, value: Any) {
        values[key] = value
    }
}
