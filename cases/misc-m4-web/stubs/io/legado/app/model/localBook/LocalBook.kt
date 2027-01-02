package io.legado.app.model.localBook

import java.io.InputStream

/** 边界替身：LocalBook.saveBookFile / importFile（KtorServer /addLocalBook 成功路径用）。 */
object LocalBook {
    val savedNames: MutableList<String> = mutableListOf()
    val savedSizes: MutableList<Int> = mutableListOf()
    val importedUris: MutableList<String> = mutableListOf()
    var nextUri: String = "file://local/book.epub"

    fun saveBookFile(input: InputStream, fileName: String): String {
        savedNames.add(fileName)
        savedSizes.add(input.readBytes().size)
        return nextUri
    }

    fun importFile(uri: String) {
        importedUris.add(uri)
    }

    fun reset() {
        savedNames.clear()
        savedSizes.clear()
        importedUris.clear()
    }
}
