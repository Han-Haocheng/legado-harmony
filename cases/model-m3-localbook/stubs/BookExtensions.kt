package io.legado.app.help.book

import io.legado.app.data.entities.Book
import io.legado.app.data.entities.BookSource
import android.net.Uri
import android.os.ParcelFileDescriptor
import java.io.File

/** [case-glue] 上游 help/book/BookExtensions.kt 的格式扩展属性（按 originName 后缀判）。 */
val Book.isEpub: Boolean get() = originName.endsWith(".epub", ignoreCase = true)
val Book.isMobi: Boolean get() = originName.endsWith(".mobi", ignoreCase = true) ||
    originName.endsWith(".azw3", ignoreCase = true) || originName.endsWith(".azw", ignoreCase = true)
val Book.isPdf: Boolean get() = originName.endsWith(".pdf", ignoreCase = true)

/** [case-glue] 上游 Book.getLocalUri：file:// -> Uri(path=去前缀, scheme=file)，content:// 同形。 */
fun Book.getLocalUri(): Uri {
    if (bookUrl.startsWith("content://")) return Uri(bookUrl.removePrefix("content://"), "content")
    return Uri(bookUrl.removePrefix("file://"), "file")
}

/** [case-glue] 上游 help/book/BookHelp 的图片/文件口（只留 M-3 五文件调用的静态面）。 */
object BookHelp {
    val imageByBookSrc = HashMap<String, File>()
    val existByBookSrc = HashMap<String, Boolean>()
    val saveCalls = ArrayList<String>()
    val refreshCalls = ArrayList<String>()
    var refreshResult = LinkedHashSet<File>()
    val pfdByBookUrl = HashMap<String, ParcelFileDescriptor?>()
    var pfdFallback: ParcelFileDescriptor? = null

    fun getImage(book: Book, src: String): File {
        val key = book.bookUrl + "|" + src
        return imageByBookSrc.getOrPut(key) { File("/books/" + book.bookUrl.substringAfterLast('/') + "/" + src) }
    }

    fun isImageExist(book: Book, src: String): Boolean = getImage(book, src).exists()

    suspend fun saveImage(bookSource: BookSource?, book: Book, src: String) {
        saveCalls.add(book.bookUrl + "|" + src)
    }

    suspend fun refreshImageCopies(bookSource: BookSource?, book: Book, src: String): Set<File> {
        refreshCalls.add(book.bookUrl + "|" + src)
        return refreshResult
    }

    fun getBookPFD(book: Book): ParcelFileDescriptor? {
        if (pfdByBookUrl.containsKey(book.bookUrl)) return pfdByBookUrl[book.bookUrl]
        return pfdFallback
    }
}
