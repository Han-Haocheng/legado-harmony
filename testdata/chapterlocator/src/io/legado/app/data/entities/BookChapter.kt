package io.legado.app.data.entities

/**
 * BookChapter 实体的批次 1 最小切片：getDurChapter 只读取 title
 * （上游 app/src/main/java/io/legado/app/data/entities/BookChapter.kt）。
 */
data class BookChapter(
    var title: String = "",
)
