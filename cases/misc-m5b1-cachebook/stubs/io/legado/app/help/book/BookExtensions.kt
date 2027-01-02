package io.legado.app.help.book

import io.legado.app.data.appDb
import io.legado.app.data.entities.Book

/** 边界替身：上游 help/book/BookExtensions.kt 的 Book.isLocal 与 Book.update()。 */
val Book.isLocal: Boolean
    get() {
        if (type == 0) {
            return origin == "loc_book" || origin.startsWith("webDav::")
        }
        return (type and 0b100000000) != 0
    }

fun Book.update() {
    appDb.bookDao.update(this)
}
