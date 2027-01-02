package io.legado.app.data.entities

/**
 * 边界替身：Book / BookChapter / BookSource（CacheBook 与 CacheBookService 用到的字段面）。
 * 字段名与上游实体逐字一致；Book.isLocal / Book.update 扩展在 io.legado.app.help.book 桩里。
 */
class Book(
    var bookUrl: String = "",
    var name: String = "",
    var origin: String = "",
    var tocUrl: String = "",
    var totalChapterNum: Int = 0,
    var durChapterIndex: Int = 0,
    var type: Int = 0,
    var originName: String = "",
) {
    override fun toString(): String = "Book(" + bookUrl + ")"
}

class BookChapter(
    var bookUrl: String = "",
    var index: Int = 0,
    var title: String = "",
) {
    override fun toString(): String = "BookChapter(" + bookUrl + "#" + index + ")"
}

class BookSource(
    var bookSourceUrl: String = "",
    var bookSourceName: String = "",
) {
    override fun toString(): String = "BookSource(" + bookSourceUrl + ")"
}
