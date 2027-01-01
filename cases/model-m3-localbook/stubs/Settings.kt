package io.legado.app.help.config

/** [case-glue] 边界替身：下载缓存设置 / 其它设置（ImageProvider 只读两个字段）。 */
class DownloadCacheSettings(var bitmapCacheSize: Int = 50)
class OtherSettings(var replaceEnableDefault: Boolean = false)
