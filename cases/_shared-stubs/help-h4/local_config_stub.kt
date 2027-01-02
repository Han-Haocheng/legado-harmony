package io.legado.app.help.config

/**
 * 边界替身：golden 只覆盖 BackupAES 读取 LocalConfig.password；
 * 真实 LocalConfig 走 SharedPreferences + SettingsRepository（DataStore），不在本 case 证据面。
 */
object LocalConfig {
    var password: String? = null
}
