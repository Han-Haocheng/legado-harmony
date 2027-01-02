package io.legado.app.data.entities

/** 边界替身：data/entities/Book（胶囊适配器用到的字段面：bookUrl/name/author/origin/getDisplayCover）。 */
class Book(
    var bookUrl: String = "",
    var name: String = "",
    var author: String = "",
    var origin: String = "",
    var coverUrl: String? = null,
    var customCoverUrl: String? = null,
) {
    fun getDisplayCover(): String? = if (customCoverUrl.isNullOrEmpty()) coverUrl else customCoverUrl
}
