package io.legado.app.data.entities

/** 边界替身：上游 Book（ExportBookshelf 只读 bookUrl/name/author 与 getDisplayIntro()）。 */
data class Book(
    val bookUrl: String,
    val name: String = "",
    val author: String = "",
    val customIntro: String? = null,
    val intro: String? = null,
) {
    /** 上游 Book.kt:185 原式：if (customIntro.isNullOrEmpty()) intro else customIntro */
    fun getDisplayIntro(): String? = if (customIntro.isNullOrEmpty()) intro else customIntro
}
