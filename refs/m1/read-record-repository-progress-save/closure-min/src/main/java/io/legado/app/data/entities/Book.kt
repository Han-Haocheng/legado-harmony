package io.legado.app.data.entities

/**
 * 边界替身：上游 Book 是 Room 实体（100+ 字段，平台面）。save 路径只读一个字段
 * `disableReadRecord`（单本书是否关闭阅读记录，上游 ReadRecordRepository.kt L365），
 * 因此替身只保留它 + 三个键字段；其余字段、Room 注解与表结构不在本切片内。
 */
data class Book(
    val bookUrl: String = "",
    val name: String = "",
    val author: String = "",
    val disableReadRecord: Boolean = false,
)
