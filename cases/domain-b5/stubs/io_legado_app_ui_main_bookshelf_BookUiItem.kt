package io.legado.app.ui.main.bookshelf

import io.legado.app.data.entities.BookShelfItem

/** 边界替身：上游 BookUiItem（book: BookShelfItem）在本用例只用 book.name/author/bookUrl。 */
data class BookUiItem(
    val book: BookShelfItem,
)
