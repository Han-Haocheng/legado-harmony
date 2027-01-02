package io.legado.app.domain.gateway

class DownloadCacheSettings(var threadCount: Int = 4)

interface DownloadCacheSettingsGateway {
    val currentSettings: DownloadCacheSettings
}
