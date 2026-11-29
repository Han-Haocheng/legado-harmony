package io.legado.app.data.entities

// [case-glue] 边界替身：上游 BookChapter 是 Room 实体。
// PdfFile.getChapterList() 只写 index / bookUrl / title / url 四个字段（PdfFile.kt:180-190）。
class BookChapter {
    var index: Int = 0
    var bookUrl: String = ""
    var title: String = ""
    var url: String = ""
}
