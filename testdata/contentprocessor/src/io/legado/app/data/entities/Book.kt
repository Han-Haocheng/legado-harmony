package io.legado.app.data.entities

/**
 * ContentProcessor.getContent 路径实际用到的 Book 字段的最小抽取版。
 *
 * 上游 Book 是 Room 实体 + Parcelable（name/origin/kind/wordCount/... 约 40 个字段），
 * 这里只保留 getContent 真正读到的部分：
 *   - name：去重复标题的正则允许「书名」出现在标题前（(\\s|\\p{P}|书名)*）
 *   - origin：规则作用域过滤用（本抽取版由调用方预先过滤好规则，字段保留以免签名失真）
 *   - isEpub / isMobi / isImage：getUseReplaceRule 里「图片类书源、epub 本地书默认关闭净化」的判定
 *   - useReplaceRule / reSegment：两个阅读配置开关
 */
class Book(
    val name: String = "",
    val origin: String = "",
    val isEpub: Boolean = false,
    val isMobi: Boolean = false,
    val isImage: Boolean = false,
    private val useReplaceRule: Boolean? = null,
    private val reSegment: Boolean = false,
) {
    /** 逐行对照上游 Book.getUseReplaceRule(defaultReplaceEnabled) */
    fun getUseReplaceRule(defaultReplaceEnabled: Boolean): Boolean {
        if (useReplaceRule != null) {
            return useReplaceRule
        }
        //图片类书源 epub本地 默认关闭净化
        if (isImage || isEpub) {
            return false
        }
        return defaultReplaceEnabled
    }

    /** 上游 Book.getReSegment() = config.reSegment（默认 false） */
    fun getReSegment(): Boolean {
        return reSegment
    }
}
