package io.legado.app.data.entities

// [case-glue] 边界替身：上游 Book 是 Room 实体（数十个字段 + @Entity + 索引）。
// 本切片只用到 bookUrl / name / originName / author / intro 五个字段，字段名与可空性照上游。
class Book {
    var bookUrl: String = ""
    var name: String = ""
    var originName: String = ""
    var author: String = ""
    var intro: String? = null
}
