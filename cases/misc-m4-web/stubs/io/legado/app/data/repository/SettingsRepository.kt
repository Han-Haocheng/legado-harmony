package io.legado.app.data.repository

import androidx.datastore.preferences.core.Preferences
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.flowOf

object StubPrefs {
    val values: MutableMap<String, Any> = LinkedHashMap()
    val reads: MutableList<String> = mutableListOf()
    fun reset() {
        values.clear()
        reads.clear()
    }
}

class SettingsRepository {
    @Suppress("UNCHECKED_CAST")
    fun <T : Any> getPreference(key: Preferences.Key<T>, defaultValue: T): Flow<T> {
        StubPrefs.reads.add("pref:" + key.name)
        val v = StubPrefs.values[key.name] ?: defaultValue
        return flowOf(v as T)
    }
}
