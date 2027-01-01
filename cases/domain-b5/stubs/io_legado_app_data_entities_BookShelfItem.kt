package io.legado.app.data.entities

/** 边界替身：上游 BookShelfItem 的 ExportBookshelf 读面子集（bookUrl/name/author）。 */
data class BookShelfItem(
    val bookUrl: String,
    val name: String = "",
    val author: String = "",
)
