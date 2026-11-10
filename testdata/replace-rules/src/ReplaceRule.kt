package io.legado.app.data.entities

/**
 * 从上游 ReplaceRule.kt 抽取的纯逻辑版本：去掉 Parcelable / Room / R.string 依赖，
 * 保留字段与正则相关行为，供 golden 基准使用。
 */
data class ReplaceRule(
    var id: Long = 0L,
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
    var timeoutMillisecond: Long = 3000L,
    var order: Int = Int.MIN_VALUE,
) {
    val regex: Regex by lazy { pattern.toRegex() }

    fun isValid(): Boolean {
        if (pattern.isEmpty()) return false
        if (isRegex) {
            try {
                Regex(pattern)
            } catch (_: Exception) {
                return false
            }
            if (pattern.endsWith('|') && !pattern.endsWith("\\|")) return false
        }
        return true
    }

    fun getValidTimeoutMillisecond(): Long = if (timeoutMillisecond <= 0) 3000L else timeoutMillisecond
}
