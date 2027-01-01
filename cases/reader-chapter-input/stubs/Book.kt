package io.legado.app.data.entities

/** 边界替身：ReaderChapterInput 持有 + isPayable 读 isLocal（经 help.book.isLocal 扩展）。 */
class Book(
    val bookUrl: String = "",
    val name: String = "",
    var local: Boolean = false,
)
