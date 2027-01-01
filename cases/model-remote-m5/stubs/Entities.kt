package io.legado.app.data.entities

class Book(
    var bookUrl: String = "",
    var name: String = "",
    var originName: String = "",
    var origin: String = "",
    var author: String = "",
)

class BookChapter(
    var index: Int = 0,
    var title: String = "",
    var isVolume: Boolean = false,
    var bookUrl: String = "",
)

class BookSource(
    var bookSourceUrl: String = "",
)
