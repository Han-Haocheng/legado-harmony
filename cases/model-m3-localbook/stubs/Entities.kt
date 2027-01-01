package io.legado.app.data.entities

/** [case-glue] 边界替身：上游 Book 是 Room 实体（M-3 五文件只用到下列字段/两方法）。 */
class Book(
    var bookUrl: String = "",
    var name: String = "",
    var author: String = "",
    var kind: String? = null,
    var originName: String = "",
    var coverUrl: String? = null,
    var intro: String? = null,
    var type: Int = 0,
    var origin: String = "",
    var useReplaceRule: Boolean? = null,
) {
    fun getUseReplaceRule(defaultReplaceEnabled: Boolean): Boolean = useReplaceRule ?: defaultReplaceEnabled
    fun setUseReplaceRule(useReplaceRule: Boolean) { this.useReplaceRule = useReplaceRule }
}

/** [case-glue] 边界替身：上游 BookChapter 是 Room 实体 + RuleDataInterface 变量协议。 */
class BookChapter(
    var index: Int = 0,
    var bookUrl: String = "",
    var title: String = "",
    var url: String = "",
    var isVolume: Boolean = false,
) {
    private val variableMap = HashMap<String, String>()
    var variable: String? = null
    fun putVariable(key: String, value: String?): Boolean {
        val existed = variableMap.containsKey(key)
        if (value == null) variableMap.remove(key) else variableMap[key] = value
        variable = variableMap.entries.joinToString(",") { it.key + "=" + it.value }
        return existed
    }
    fun getVariable(key: String): String = variableMap[key] ?: ""
}
