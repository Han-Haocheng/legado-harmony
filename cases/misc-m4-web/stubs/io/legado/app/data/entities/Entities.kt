package io.legado.app.data.entities

/** 边界替身：BookSource / RssSource / SearchBook 的最小字段面（socket/搜索桩用到的字段）。 */
class BookSource(val bookSourceUrl: String = "", val bookSourceName: String = "")

class RssSource(val sourceUrl: String = "", val sourceName: String = "")

class SearchBook(
    var bookUrl: String = "",
    var origin: String = "",
    var originName: String = "",
    var type: Int = 8,
    var name: String = "",
    var author: String = "",
    var kind: String? = null,
    var coverUrl: String? = null,
    var intro: String? = null,
    var wordCount: String? = null,
    var latestChapterTitle: String? = null,
    var tocUrl: String = "",
    var time: Long = 0L,
    var variable: String? = null,
    var originOrder: Int = 0,
    var chapterWordCountText: String? = null,
    var chapterWordCount: Int = -1,
    var respondTime: Int = -1,
    var infoHtml: String? = null,
    var tocHtml: String? = null
)
