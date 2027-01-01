package io.legado.app.domain.gateway

/** 边界替身：UrlUtil 只读 currentSettings.recordLog。 */
data class OtherSettings(val recordLog: Boolean = false)

interface OtherSettingsGateway {
    val currentSettings: OtherSettings
}
