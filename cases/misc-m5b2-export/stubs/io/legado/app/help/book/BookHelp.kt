package io.legado.app.help.book

import io.legado.app.data.entities.Book
import io.legado.app.data.entities.BookChapter
import probe.Probe

/** 边界替身：BookHelp 的 getContent / getImage / getImageSuffix（数据由 harness 脚本化）。 */
object BookHelp {
    val contents: LinkedHashMap<String, String?> = LinkedHashMap()
    val imageExists: MutableSet<String> = mutableSetOf()
    val imageBytes: LinkedHashMap<String, String> = LinkedHashMap()

    fun reset() {
        contents.clear()
        imageExists.clear()
        imageBytes.clear()
    }

    fun key(bookUrl: String, index: Int): String = bookUrl + "#" + index

    fun getContent(book: Book, bookChapter: BookChapter): String? {
        val k = key(book.bookUrl, bookChapter.index)
        Probe.record("bookHelp.getContent:" + k)
        return contents[k]
    }

    fun getImage(book: Book, bookChapter: BookChapter, src: String): StubImage {
        Probe.record("bookHelp.getImage:" + key(book.bookUrl, bookChapter.index) + "|" + src)
        val k = book.bookUrl + "|" + src
        val exists = imageExists.contains(k)
        val text = imageBytes[k] ?: ("IMG:" + src)
        return StubImage("/img/" + src, "/img", exists, text.toByteArray(Charsets.UTF_8))
    }

    fun getImageSuffix(src: String): String {
        val name = src.substringBefore('?').substringAfterLast('/')
        val dot = name.lastIndexOf('.')
        val suffix = if (dot >= 0 && dot < name.length - 1) name.substring(dot + 1) else ""
        return if (suffix.isEmpty()) "jpg" else suffix
    }
}
