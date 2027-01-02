package io.legado.app.domain.gateway

import io.legado.app.data.entities.Book
import io.legado.app.data.entities.BookChapter
import io.legado.app.domain.model.manga.MangaExportFormat
import io.legado.app.domain.model.settings.BookExportSettings
import io.legado.app.domain.model.settings.OtherSettings
import io.legado.app.domain.model.settings.ReadSettings
import io.legado.app.domain.model.settings.TranslationSettings

class StubCacheFile(private val existsFlag: Boolean) {
    fun exists(): Boolean = existsFlag
}

interface TranslationCacheGateway {
    fun getCacheFile(book: Book, bookChapter: BookChapter, targetLanguage: String): StubCacheFile
    suspend fun readTranslation(book: Book, bookChapter: BookChapter, targetLanguage: String): String?
}

interface BookExportSettingsGateway {
    val currentSettings: BookExportSettings
}

interface TranslationSettingsGateway {
    val currentSettings: TranslationSettings
}

interface OtherSettingsGateway {
    val currentSettings: OtherSettings
}

interface ReadSettingsGateway {
    val currentSettings: ReadSettings
}

interface MangaExportGateway {
    suspend fun export(
        bookUrl: String,
        destination: String,
        format: MangaExportFormat,
        fileNameTemplate: String?,
        onProgress: (completed: Int, total: Int) -> Unit,
    ): String
}