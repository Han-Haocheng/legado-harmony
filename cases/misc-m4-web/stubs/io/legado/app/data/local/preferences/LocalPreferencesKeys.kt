package io.legado.app.data.local.preferences

import androidx.datastore.preferences.core.intPreferencesKey
import androidx.datastore.preferences.core.stringPreferencesKey

/** 边界替身：LocalPreferencesKeys 用到的两个键（值与上游一致）。 */
object LocalPreferencesKeys {
    val SEARCH_SCOPE = stringPreferencesKey("search_scope")
    val MATCH_MODE = intPreferencesKey("match_mode")
}
