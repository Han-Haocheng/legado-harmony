package io.legado.app.help.book

import io.legado.app.data.entities.Book
import io.legado.app.data.entities.BookChapter

object BookHelp {
    val contents: MutableMap<String, String> = mutableMapOf()
    val imageCounts: MutableMap<Int, Int> = mutableMapOf()
    fun getContent(book: Book, chapter: BookChapter): String? = contents[book.bookUrl + "#" + chapter.index]
    fun countImagesInContent(chapter: BookChapter, content: String): Int {
        val configured = imageCounts[chapter.index]
        if (configured != null) return configured
        return Regex("<img").findAll(content).count()
    }
    fun reset() { contents.clear(); imageCounts.clear() }
}

object BookUpdateTracker {
    var calls: Int = 0
    var lastOrigin: String? = null
    fun reset() { calls = 0; lastOrigin = null }
}

fun Book.update() {
    BookUpdateTracker.calls++
    BookUpdateTracker.lastOrigin = origin
}
