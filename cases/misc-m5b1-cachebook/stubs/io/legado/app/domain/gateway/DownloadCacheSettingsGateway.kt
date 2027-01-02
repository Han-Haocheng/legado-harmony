package io.legado.app.domain.gateway

/** 边界替身：DownloadCacheSettings 的最小字段面（cacheBookThreadCount 1..256，默认 8）。 */
class DownloadCacheSettings(
    var cacheBookThreadCount: Int = 8
)

/** 边界替身：DownloadCacheSettingsGateway（只保留 currentSettings）。 */
interface DownloadCacheSettingsGateway {
    val currentSettings: DownloadCacheSettings
}
