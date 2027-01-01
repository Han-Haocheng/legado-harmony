package io.legado.app.domain.gateway

import io.legado.app.help.config.DownloadCacheSettings
import io.legado.app.help.config.OtherSettings

/** [case-glue] 边界替身：Koin 注入的两个设置 gateway（ImageProvider 只读 currentSettings）。 */
class DownloadCacheSettingsGateway(var currentSettings: DownloadCacheSettings = DownloadCacheSettings())
class OtherSettingsGateway(var currentSettings: OtherSettings = OtherSettings())
