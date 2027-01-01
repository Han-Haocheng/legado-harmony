package org.koin.core.context

import io.legado.app.domain.gateway.OtherSettingsGateway
import io.legado.app.domain.gateway.SettingsGatewayStub

class KoinStub {
    @Suppress("UNCHECKED_CAST")
    fun <T> get(): T = SettingsGatewayStub as T
}

/** 最小替身（stub）：GlobalContext.get().get<OtherSettingsGateway>() → SettingsGatewayStub。 */
object GlobalContext {
    private val koin = KoinStub()
    fun get(): KoinStub = koin
}
