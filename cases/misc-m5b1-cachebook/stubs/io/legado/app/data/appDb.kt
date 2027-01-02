package io.legado.app.data

import io.legado.app.data.entities.Book
import io.legado.app.data.entities.BookChapter
import io.legado.app.data.entities.BookSource
import io.legado.app.domain.model.CacheableBook
import probe.Probe

/** 边界替身：appDb 的 bookDao / bookSourceDao / bookChapterDao（可脚本化数据表 + 事件记录）。 */
class StubBookDao {
    val books: LinkedHashMap<String, Book> = LinkedHashMap()
    val cacheable: MutableList<CacheableBook> = mutableListOf()

    fun getBook(bookUrl: String): Book? = books[bookUrl]

    fun getCacheableBooks(bookUrls: Set<String>): List<CacheableBook> =
        cacheable.filter { it.bookUrl in bookUrls }

    fun update(vararg books: Book) {
        for (book in books) {
            Probe.record("db.book.update:" + book.bookUrl + ":total=" + book.totalChapterNum)
        }
    }
}

class StubBookSourceDao {
    val sources: LinkedHashMap<String, BookSource> = LinkedHashMap()

    fun getBookSource(key: String): BookSource? = sources[key]
}

class StubBookChapterDao {
    val chapterCounts: LinkedHashMap<String, Int> = LinkedHashMap()

    fun getChapterCount(bookUrl: String): Int = chapterCounts[bookUrl] ?: 0

    fun insert(vararg chapters: BookChapter) {
        Probe.record("db.chapter.insert:" + chapters.joinToString(";") { it.bookUrl + "#" + it.index })
    }
}

object appDb {
    val bookDao: StubBookDao = StubBookDao()
    val bookSourceDao: StubBookSourceDao = StubBookSourceDao()
    val bookChapterDao: StubBookChapterDao = StubBookChapterDao()

    fun reset() {
        bookDao.books.clear()
        bookDao.cacheable.clear()
        bookSourceDao.sources.clear()
        bookChapterDao.chapterCounts.clear()
    }
}
