package io.legado.app.data.entities

/**
 * Book 实体的批次 1 最小切片：只保留 getDurChapter(Book, List) 重载实际读取的三个字段
 * （上游 app/src/main/java/io/legado/app/data/entities/Book.kt 的 Room 实体只取字段声明）。
 */
data class Book(
    var durChapterIndex: Int = 0,
    var durChapterTitle: String? = null,
    var totalChapterNum: Int = 0,
)
