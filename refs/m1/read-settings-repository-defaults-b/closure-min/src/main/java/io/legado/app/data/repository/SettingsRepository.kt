package io.legado.app.data.repository

/** 边界声明：真实 SettingsRepository 是 datastore / 迁移实现（平台面），本 case 只保留写入口签名。 */
interface SettingsRepository {
    suspend fun putString(key: String, value: String)
    suspend fun putStrings(values: Map<String, String>)
    suspend fun putInt(key: String, value: Int)
    suspend fun putBoolean(key: String, value: Boolean)
    suspend fun putFloat(key: String, value: Float)
}
