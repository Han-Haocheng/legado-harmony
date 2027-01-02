package io.legado.app.help.book

import io.legado.app.constant.BookType
import io.legado.app.data.entities.Book
import io.legado.app.model.localBook.LocalBook

/** 上游 BookExtensions.kt:60-72 / 619-621 的 isImage / isLocal / isLocalModified 扩展（逐行对齐）。 */
val Book.isImage: Boolean
    get() = type and BookType.image > 0

val Book.isLocal: Boolean
    get() {
        if (type == 0) {
            return origin == BookType.localTag || origin.startsWith(BookType.webDavTag)
        }
        return type and BookType.local > 0
    }

fun Book.isLocalModified(): Boolean {
    return isLocal && LocalBook.getLastModified(this).getOrDefault(0L) > latestChapterTime
}
