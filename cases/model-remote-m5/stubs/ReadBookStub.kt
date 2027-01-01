package io.legado.app.model

import io.legado.app.data.entities.Book
import io.legado.app.data.entities.BookChapter

object ReadBook {
    var book: Book? = null
    val downloadedChapters: MutableSet<Int> = linkedSetOf()
    val downloadFailChapters: MutableMap<Int, Int> = linkedMapOf()
    val finishCalls: MutableList<String> = mutableListOf()
    fun contentLoadFinish(
        book: Book,
        chapter: BookChapter,
        content: String,
        resetPageOffset: Boolean = false,
        canceled: Boolean = false,
        preserveReadAloudPosition: Boolean = false,
    ) {
        finishCalls.add("finish|book=" + book.bookUrl + "|ch=" + chapter.index + "|content=" + content +
            "|reset=" + resetPageOffset + "|canceled=" + canceled + "|preserve=" + preserveReadAloudPosition)
    }
    fun reset() {
        book = null; downloadedChapters.clear(); downloadFailChapters.clear(); finishCalls.clear()
    }
}
