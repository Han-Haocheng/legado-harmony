package io.legado.app.data

import io.legado.app.data.entities.Book
import io.legado.app.data.entities.BookChapter
import io.legado.app.data.entities.ReplaceRule
import probe.Probe

/** 边界替身：appDb 的 bookDao / bookChapterDao / replaceRuleDao（脚本化数据表 + 事件记录）。 */
class StubBookDao {
    val books: LinkedHashMap<String, Book> = LinkedHashMap()

    fun getBook(bookUrl: String): Book? = books[bookUrl]

    fun update(vararg books: Book) {
        for (book in books) {
            Probe.record("db.book.update:" + book.bookUrl)
        }
    }
}

class StubBookChapterDao {
    val chapters: LinkedHashMap<String, MutableList<BookChapter>> = LinkedHashMap()
    val chapterCounts: LinkedHashMap<String, Int> = LinkedHashMap()

    fun getChapterList(bookUrl: String): List<BookChapter> = chapters[bookUrl] ?: emptyList()

    fun getChapterCount(bookUrl: String): Int = chapterCounts[bookUrl] ?: (chapters[bookUrl]?.size ?: 0)

    fun delByBook(bookUrl: String) {
        Probe.record("db.chapter.del:" + bookUrl)
        chapters.remove(bookUrl)
    }

    fun insert(vararg chapters: BookChapter) {
        Probe.record("db.chapter.insert:" + chapters.joinToString(";") { it.bookUrl + "#" + it.index })
        for (chapter in chapters) {
            val list = this.chapters.getOrPut(chapter.bookUrl) { mutableListOf() }
            list.add(chapter)
        }
    }
}

class StubReplaceRuleDao {
    fun update(vararg rules: ReplaceRule) {
        Probe.record("db.replaceRule.update:" + rules.size)
    }
}

object appDb {
    val bookDao: StubBookDao = StubBookDao()
    val bookChapterDao: StubBookChapterDao = StubBookChapterDao()
    val replaceRuleDao: StubReplaceRuleDao = StubReplaceRuleDao()
    val bookSourceDao: StubBookSourceDao = StubBookSourceDao()

    fun reset() {
        bookDao.books.clear()
        bookChapterDao.chapters.clear()
        bookChapterDao.chapterCounts.clear()
        bookSourceDao.sources.clear()
    }
}

class StubBookSourceDao {
    val sources: LinkedHashMap<String, io.legado.app.data.entities.BookSource> = LinkedHashMap()
    fun getBookSource(key: String): io.legado.app.data.entities.BookSource? = sources[key]
}
