package io.legado.app.data.entities

// [case-glue] 边界替身：上游 Book 是 Room 实体（数十字段 + @Entity）。
// 本切片只用到 bookUrl / name / originName / intro 四个字段，字段名与可空性照上游。
class Book {
    var bookUrl: String = ""
    var name: String = ""
    var originName: String = ""
    var intro: String? = null
}
