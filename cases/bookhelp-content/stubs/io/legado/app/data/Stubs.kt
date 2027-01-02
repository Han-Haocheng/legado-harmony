package io.legado.app.data

import io.legado.app.data.entities.BookChapter

/** [case-glue] 边界替身：appDb.bookChapterDao（BookHelp.saveText/countCachedChapters 口径）。 */
class ChapterDaoStub {
    var chaptersByBook: (String) -> List<BookChapter> = { emptyList() }
    val updates = ArrayList<BookChapter>()
    val offsetUpdates = ArrayList<String>()

    fun getChapterList(bookUrl: String): List<BookChapter> = chaptersByBook(bookUrl)
    fun update(bookChapter: BookChapter) { updates.add(bookChapter) }
    fun updateOffsets(bookUrl: String, index: Int, diff: Long) {
        offsetUpdates.add(bookUrl + "#" + index + "#" + diff)
    }
}

class AppDbStub {
    val bookChapterDao = ChapterDaoStub()
}

val appDb = AppDbStub()
