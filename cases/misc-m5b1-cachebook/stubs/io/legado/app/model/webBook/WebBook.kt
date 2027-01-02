package io.legado.app.model.webBook

import io.legado.app.data.entities.Book
import io.legado.app.data.entities.BookChapter
import io.legado.app.data.entities.BookSource
import probe.Probe

/**
 * 边界替身：WebBook（书源网络面；CacheBookService 目录为空时用它加载详情/目录）。
 *  - getBookInfoAwait 失败即抛（上游返回 Book，异常由 runCatching 捕获）；
 *  - getChapterListAwait 返回 Result（上游 Result<List<BookChapter>>）。
 */
object WebBook {
    var infoBehavior: String = "ok"
    var chapterBehavior: String = "ok"
    var chapters: List<BookChapter> = emptyList()

    fun reset() {
        infoBehavior = "ok"
        chapterBehavior = "ok"
        chapters = emptyList()
    }

    suspend fun getBookInfoAwait(bookSource: BookSource, book: Book, canReName: Boolean = true): Book {
        Probe.record("webBook.info:" + book.bookUrl)
        if (infoBehavior != "ok") {
            throw RuntimeException("info boom")
        }
        return book
    }

    suspend fun getChapterListAwait(
        bookSource: BookSource,
        book: Book,
        runPerJs: Boolean = false,
    ): Result<List<BookChapter>> {
        Probe.record("webBook.chapters:" + book.bookUrl)
        if (chapterBehavior != "ok") {
            return Result.failure(RuntimeException("chapters boom"))
        }
        return Result.success(chapters)
    }
}
