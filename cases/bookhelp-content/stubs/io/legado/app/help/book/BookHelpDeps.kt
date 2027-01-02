package io.legado.app.help.book

import android.net.Uri
import io.legado.app.constant.BookType
import io.legado.app.data.entities.Book

private fun Book.isType(bookType: Int): Boolean = type and bookType > 0

/** [case-glue] 边界替身：上游 help/book/BookExtensions.kt:66-91 的格式/来源判定（逐条同实现）。 */
val Book.isLocal: Boolean
    get() = if (type == 0) {
        origin == BookType.localTag || origin.startsWith(BookType.webDavTag)
    } else {
        isType(BookType.local)
    }

val Book.isLocalTxt: Boolean get() = isLocal && originName.endsWith(".txt", true)
val Book.isEpub: Boolean get() = isLocal && originName.endsWith(".epub", true)
val Book.isOnLineTxt: Boolean get() = !isLocal && isType(BookType.text)
val Book.isImage: Boolean get() = isType(BookType.image)

/** [case-glue] 边界替身：上游 BookExtensions.kt:179-190 getLocalUri（file/content 两态）。 */
fun Book.getLocalUri(): Uri {
    if (bookUrl.startsWith("content://")) return Uri(bookUrl.removePrefix("content://"), "content")
    return Uri(bookUrl.removePrefix("file://"), "file")
}

/** [case-glue] 边界替身：ContentProcessor.invalidateSemanticContent（记录调用；修订号表不在本 case 覆盖）。 */
object ContentProcessor {
    val invalidations = ArrayList<String>()
    fun invalidateSemanticContent(bookUrl: String, chapterIndex: Int?) {
        invalidations.add(bookUrl + "#" + chapterIndex)
    }
}
