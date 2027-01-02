package io.legado.app.data.entities

import android.net.Uri

/**
 * 边界替身：Book / BookChapter / BookSource 及 BookExtensions.kt 编译所需实体面。
 * 字段名与上游实体逐字一致；Book.isLocal / isImage / isLocalModified 等扩展在 BookExtensions.kt 真身里。
 */
open class BaseBook(
    var bookUrl: String = "",
    var name: String = "",
    var author: String = "",
    var kind: String? = null,
    var intro: String? = null,
    var customIntro: String? = null,
    var coverUrl: String? = null,
    var customCoverUrl: String? = null,
    var customTag: String? = null,
    var origin: String = "",
    var originName: String = "",
    var tocUrl: String = "",
    var wordCount: String? = null,
    var type: Int = 0,
    var group: Int = 0,
    var latestChapterTitle: String? = null,
    var latestChapterTime: Long = 0L,
    var lastCheckTime: Long = 0L,
    var lastCheckCount: Int = 0,
    var totalChapterNum: Int = 0,
    var durChapterIndex: Int = 0,
    var durChapterTitle: String? = null,
    var durChapterPos: Int = 0,
    var durChapterTime: Long = 0L,
    var remark: String? = null,
    var charset: String? = null,
    var infoHtml: String? = null,
    var tocHtml: String? = null,
    var canUpdate: Boolean = true,
    var disableReadRecord: Boolean = false,
    var order: Int = 0,
    var originOrder: Int = 0,
    var isPrivate: Boolean = false,
)

class Book(
    bookUrl: String = "",
    name: String = "",
    author: String = "",
    kind: String? = null,
    intro: String? = null,
    customIntro: String? = null,
    coverUrl: String? = null,
    customCoverUrl: String? = null,
    customTag: String? = null,
    origin: String = "",
    originName: String = "",
    tocUrl: String = "",
    wordCount: String? = null,
    type: Int = 0,
    group: Int = 0,
    latestChapterTitle: String? = null,
    latestChapterTime: Long = 0L,
    lastCheckTime: Long = 0L,
    lastCheckCount: Int = 0,
    totalChapterNum: Int = 0,
    durChapterIndex: Int = 0,
    durChapterTitle: String? = null,
    durChapterPos: Int = 0,
    durChapterTime: Long = 0L,
    remark: String? = null,
    charset: String? = null,
    canUpdate: Boolean = true,
) : BaseBook(bookUrl, name, author, kind, intro, customIntro, coverUrl, customCoverUrl, customTag,
    origin, originName, tocUrl, wordCount, type, group, latestChapterTitle, latestChapterTime,
    lastCheckTime, lastCheckCount, totalChapterNum, durChapterIndex, durChapterTitle, durChapterPos,
    durChapterTime, remark, charset) {

    var localModified: Boolean = false
    var variableMap: MutableMap<String, String> = LinkedHashMap()
    var useReplaceRule: Boolean? = null
    var reSegment: Boolean? = null
    var splitLongChapterFlag: Boolean = true
    var customCover: String? = null

    fun getRealAuthor(): String = author.replace(Regex("^\\s*作\\s*者[:：\\s]+|\\s+著"), "")

    fun getDisplayIntro(): String = if (!customIntro.isNullOrEmpty()) customIntro!! else (intro ?: "")

    fun getDisplayCover(): String? = if (!customCoverUrl.isNullOrEmpty()) customCoverUrl else coverUrl

    fun getUseReplaceRule(defaultReplaceEnabled: Boolean): Boolean {
        val v = useReplaceRule
        if (v != null) return v
        return defaultReplaceEnabled
    }

    fun getReSegment(): Boolean = reSegment == true
}

class BookChapter(
    var bookUrl: String = "",
    var index: Int = 0,
    var title: String = "",
    var url: String = "",
    var isVolume: Boolean = false,
    var isVip: Boolean = false,
    var baseUrl: String = "",
    var start: Int? = null,
    var end: Int? = null,
    var startFragmentId: String? = null,
    var endFragmentId: String? = null,
    var preContent: String? = null,
    var reviewImg: String? = null,
) {
    fun getDisplayTitle(
        replaceRules: List<ReplaceRule>? = null,
        useReplace: Boolean = true,
        chineseConvert: Boolean = true,
        chineseConverterType: Int = 0,
    ): String {
        probe.Probe.record("chapter.getDisplayTitle:" + bookUrl + "#" + index +
            "|useReplace=" + useReplace + ",chineseConvert=" + chineseConvert +
            ",converterType=" + chineseConverterType + ",rules=" + (replaceRules?.size ?: -1))
        return title
    }

    fun primaryStr(): String = bookUrl + url
}

class BookSource(
    var bookSourceUrl: String = "",
    var bookSourceName: String = "",
    var bookSourceGroup: String? = null,
    var bookSourceType: Int = 0,
    var header: String? = null,
    var customOrder: Int = 0,
    var enabled: Boolean = true,
)

class BookGroup(
    var groupId: Long = 0,
    var groupName: String = "",
    var order: Int = 0,
    var show: Boolean = true,
    var bookSort: Int = 0,
)

class HighlightTagRule(
    var id: Long = 0,
    var name: String = "",
    var pattern: String = "",
    var isRegex: Boolean = true,
    var replacement: String = "",
)

class TagGroupRule(
    var id: Long = 0,
    var groupId: Long = 0,
    var pattern: String = "",
    var isRegex: Boolean = true,
    var replacement: String = "",
)

class ReplaceRule(
    var id: Long = 0,
    var name: String = "",
    var group: String? = null,
    var pattern: String = "",
    var replacement: String = "",
    var scope: String? = null,
    var scopeTitle: Boolean = false,
    var scopeContent: Boolean = true,
    var excludeScope: String? = null,
    var isEnabled: Boolean = true,
    var isRegex: Boolean = true,
    var timeoutMillisecond: Int = 0,
    var order: Int = 0,
) {
    val regex: Regex get() = Regex(pattern)
    fun getValidTimeoutMillisecond(): Long = if (timeoutMillisecond > 0) timeoutMillisecond.toLong() else 1000L
}