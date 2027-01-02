package io.legado.app.domain.gateway

/** [case-glue] 边界替身：ReadSettingsGateway / DownloadCacheSettingsGateway（Koin 注入的当前设置）。 */
class ReadSettings {
    var tocCountWords: Boolean = true
    var preDownloadNum: Int = 3
}

class DownloadCacheSettings {
    var threadCount: Int = 4
    var imageRetainNum: Int = 0
}

interface ReadSettingsGateway {
    val currentSettings: ReadSettings
}

interface DownloadCacheSettingsGateway {
    val currentSettings: DownloadCacheSettings
}

class StubReadSettingsGateway(override val currentSettings: ReadSettings = ReadSettings()) : ReadSettingsGateway

class StubDownloadCacheSettingsGateway(
    override val currentSettings: DownloadCacheSettings = DownloadCacheSettings()
) : DownloadCacheSettingsGateway
