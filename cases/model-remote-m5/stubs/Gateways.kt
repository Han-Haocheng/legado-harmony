package io.legado.app.domain.gateway

class OtherSettings(var defaultBookTreeUri: String? = null)

interface OtherSettingsGateway {
    val currentSettings: OtherSettings
}
