package io.legado.app.data.local.preferences

import androidx.datastore.preferences.core.booleanPreferencesKey
import androidx.datastore.preferences.core.stringPreferencesKey

/**
 * 边界替身：上游 LocalPreferencesKeys 有 300+ 个键（平台面配置表）。本切片只声明 save 方法族读到的 2 个，
 * 键名与上游逐字一致（enableReadRecord / readRecordAliasDecisions）；其余键不在本切片内。
 */
object LocalPreferencesKeys {
    val ENABLE_READ_RECORD = booleanPreferencesKey("enableReadRecord")

    val READ_RECORD_ALIAS_DECISIONS = stringPreferencesKey("readRecordAliasDecisions")
}
