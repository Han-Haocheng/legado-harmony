package io.legado.app.model.localBook

import io.legado.app.data.entities.Book
import io.legado.app.data.entities.BookChapter
import java.io.ByteArrayInputStream
import java.io.InputStream

/** [case-glue] 边界替身：LocalBook.getContent（本地书正文读取由 harness 夹具提供）。 */
object LocalBook {
    var contentProvider: (Book, BookChapter) -> String? = { _, _ -> null }
    val calls = ArrayList<String>()
    fun getContent(book: Book, chapter: BookChapter): String? {
        calls.add(book.bookUrl + "#" + chapter.index)
        return contentProvider(book, chapter)
    }
    fun getBookInputStream(book: Book): InputStream = ByteArrayInputStream(ByteArray(0))
}

/** [case-glue] 边界替身：TextFile.clear()（saveToLocalTxt 后清静态缓存；本 case 无缓存）。 */
object TextFile {
    var clearCount: Int = 0
    fun clear() { clearCount++ }
}
