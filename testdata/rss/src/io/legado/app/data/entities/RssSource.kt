package io.legado.app.data.entities

import io.legado.app.utils.splitNotBlank

/**
 * 上游 SPLIT_GROUP_REGEX = "[\\s,;，；]+"；参考实现（.refs/source-l1a）的 AppPattern 只抽了
 * JS_PATTERN/WebJS_PATTERN，这里按上游字面量补一个常量（只影响 addGroup/removeGroup，不进 golden 断言）。
 */
private val SPLIT_GROUP_REGEX = Regex("[\\s,;，；]+")

/**
 * 上游 data/entities/RssSource.kt（约 214 行）逐字段（去 Room/Parcelable/BaseSource 注解）。
 * 平台边界：TextUtils.join -> joinToString；String.format 保留（JVM 上语义相同）。
 */
data class RssSource(
    var sourceUrl: String = "",
    var sourceName: String = "",
    var sourceIcon: String = "",
    var sourceGroup: String? = null,
    var sourceComment: String? = null,
    var enabled: Boolean = true,
    var variableComment: String? = null,
    var jsLib: String? = null,
    var enabledCookieJar: Boolean? = true,
    var concurrentRate: String? = null,
    var header: String? = null,
    var loginUrl: String? = null,
    var loginUi: String? = null,
    var loginCheckJs: String? = null,
    var coverDecodeJs: String? = null,
    var sortUrl: String? = null,
    var singleUrl: Boolean = false,
    var articleStyle: Int = 0,
    var ruleArticles: String? = null,
    var ruleNextPage: String? = null,
    var ruleTitle: String? = null,
    var rulePubDate: String? = null,
    var ruleDescription: String? = null,
    var ruleImage: String? = null,
    var ruleLink: String? = null,
    var ruleContent: String? = null,
    var contentWhitelist: String? = null,
    var contentBlacklist: String? = null,
    var shouldOverrideUrlLoading: String? = null,
    var style: String? = null,
    var enableJs: Boolean = true,
    var loadWithBaseUrl: Boolean = true,
    var injectJs: String? = null,
    var preloadJs: String? = null,
    var startHtml: String? = null,
    var startStyle: String? = null,
    var startJs: String? = null,
    var showWebLog: Boolean = false,
    var lastUpdateTime: Long = 0,
    var customOrder: Int = 0,
    var type: Int = 0,
    var preload: Boolean = false,
    var cacheFirst: Boolean = false,
    var searchUrl: String? = null,
    var redirectPolicy: String = "ASK_CROSS_ORIGIN"
) {

    fun getTag(): String {
        return sourceName
    }

    fun getKey(): String {
        return sourceUrl
    }

    override fun equals(other: Any?): Boolean {
        if (other is RssSource) {
            return other.sourceUrl == sourceUrl
        }
        return false
    }

    override fun hashCode() = sourceUrl.hashCode()

    fun equal(source: RssSource): Boolean {
        return equal(sourceUrl, source.sourceUrl)
                && equal(sourceName, source.sourceName)
                && equal(sourceIcon, source.sourceIcon)
                && enabled == source.enabled
                && equal(sourceGroup, source.sourceGroup)
                && enabledCookieJar == source.enabledCookieJar
                && equal(sourceComment, source.sourceComment)
                && equal(concurrentRate, source.concurrentRate)
                && equal(header, source.header)
                && equal(loginUrl, source.loginUrl)
                && equal(loginUi, source.loginUi)
                && equal(loginCheckJs, source.loginCheckJs)
                && equal(coverDecodeJs, source.coverDecodeJs)
                && equal(sortUrl, source.sortUrl)
                && singleUrl == source.singleUrl
                && articleStyle == source.articleStyle
                && equal(ruleArticles, source.ruleArticles)
                && equal(ruleNextPage, source.ruleNextPage)
                && equal(ruleTitle, source.ruleTitle)
                && equal(rulePubDate, source.rulePubDate)
                && equal(ruleDescription, source.ruleDescription)
                && equal(ruleLink, source.ruleLink)
                && equal(ruleContent, source.ruleContent)
                && enableJs == source.enableJs
                && loadWithBaseUrl == source.loadWithBaseUrl
                && equal(variableComment, source.variableComment)
                && equal(style, source.style)
                && equal(injectJs, source.injectJs)
                && equal(preloadJs, source.preloadJs)
                && equal(startHtml, source.startHtml)
                && equal(startStyle, source.startStyle)
                && equal(startJs, source.startJs)
                && showWebLog == source.showWebLog
                && type == source.type
                && preload == source.preload
                && cacheFirst == source.cacheFirst
                && equal(searchUrl, source.searchUrl)
    }

    private fun equal(a: String?, b: String?): Boolean {
        return a == b || (a.isNullOrEmpty() && b.isNullOrEmpty())
    }

    fun getDisplayNameGroup(): String {
        return if (sourceGroup.isNullOrBlank()) {
            sourceName
        } else {
            String.format("%s (%s)", sourceName, sourceGroup)
        }
    }

    fun addGroup(groups: String): RssSource {
        sourceGroup?.splitNotBlank(SPLIT_GROUP_REGEX)?.toHashSet()?.let {
            it.addAll(groups.splitNotBlank(SPLIT_GROUP_REGEX))
            sourceGroup = it.joinToString(",")
        }
        if (sourceGroup.isNullOrBlank()) sourceGroup = groups
        return this
    }

    fun removeGroup(groups: String): RssSource {
        sourceGroup?.splitNotBlank(SPLIT_GROUP_REGEX)?.toHashSet()?.let {
            it.removeAll(groups.splitNotBlank(SPLIT_GROUP_REGEX).toSet())
            sourceGroup = it.joinToString(",")
        }
        return this
    }

    fun getDisplayVariableComment(otherComment: String): String {
        return if (variableComment.isNullOrBlank()) {
            otherComment
        } else {
            variableComment + "\n" + otherComment
        }
    }
}
