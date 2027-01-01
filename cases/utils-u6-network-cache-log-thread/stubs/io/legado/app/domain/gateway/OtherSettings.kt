package io.legado.app.domain.gateway

class SettingsStub {
    var recordLog: Boolean = false
}

interface OtherSettingsGateway {
    val currentSettings: SettingsStub
}

object SettingsGatewayStub : OtherSettingsGateway {
    override val currentSettings: SettingsStub = SettingsStub()
}
