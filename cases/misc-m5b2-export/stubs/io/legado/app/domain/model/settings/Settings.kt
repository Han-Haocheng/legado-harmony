package io.legado.app.domain.model.settings

import io.legado.app.domain.model.manga.MangaExportFormat

class BookExportSettings(
    var bookExportFileName: String? = null,
    var episodeExportFileName: String = "",
    var exportCharset: String = "UTF-8",
    var exportUseReplace: Boolean = true,
    var exportToWebDav: Boolean = false,
    var exportNoChapterName: Boolean = false,
    var enableCustomExport: Boolean = false,
    var exportType: Int = 0,
    var exportPictureFile: Boolean = false,
    var parallelExportBook: Boolean = false,
    var mangaExportFormat: MangaExportFormat = MangaExportFormat("cbz"),
)

class TranslationSettings(var targetLanguage: String = "zh")

class OtherSettings(var replaceEnableDefault: Boolean = true)

class ReadSettings(var chineseConverterType: Int = 0)
