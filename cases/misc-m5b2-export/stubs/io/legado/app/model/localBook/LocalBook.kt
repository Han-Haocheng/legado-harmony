package io.legado.app.model.localBook

import io.legado.app.data.entities.Book
import io.legado.app.data.entities.BookChapter
import probe.Probe

/** 边界替身：LocalBook.getChapterList / getLastModified（数据由 harness 脚本化）。 */
object LocalBook {
    val chapterLists: LinkedHashMap<String, ArrayList<BookChapter>> = LinkedHashMap()
    val lastModified: LinkedHashMap<String, Long> = LinkedHashMap()
    val failChapterList: MutableSet<String> = mutableSetOf()

    fun reset() {
        chapterLists.clear()
        lastModified.clear()
        failChapterList.clear()
    }

    fun getChapterList(book: Book): ArrayList<BookChapter> {
        Probe.record("localBook.getChapterList:" + book.bookUrl)
        if (failChapterList.contains(book.bookUrl)) throw RuntimeException("localBook fail")
        return chapterLists[book.bookUrl] ?: ArrayList()
    }

    fun getLastModified(book: Book): Result<Long> {
        Probe.record("localBook.getLastModified:" + book.bookUrl)
        return Result.success(lastModified[book.bookUrl] ?: 0L)
    }
}
