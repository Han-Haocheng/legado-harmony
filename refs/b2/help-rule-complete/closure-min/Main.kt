import io.legado.app.help.RuleComplete

/**
 * 上游 help/RuleComplete.kt 的 autoComplete 行为 harness。
 * 只调上游代码（stdlib 正则，无外部依赖），把每个输入的返回值打成一行文本；期望值不在这里。
 */
private fun escape(text: String): String = text.replace("\\", "\\\\").replace("\"", "\\\"")

fun main() {
    val rows = mutableListOf<String>()
    fun add(id: String, rules: String?, pre: String?, type: Int) {
        val result = RuleComplete.autoComplete(rules, pre, type)
        rows.add(id + "=" + if (result == null) "null" else result)
    }
    add("c01", null, null, 1)
    add("c02", "", null, 1)
    add("c03", "text", null, 1)
    add("c04", "text##tail", null, 1)
    add("c05", "text##tail##more", null, 1)
    add("c06", "@js:var a=1", null, 1)
    add("c07", "{{x}}", null, 1)
    add("c08", "##abc", null, 1)
    add("c09", "//div[@id=1]", null, 1)
    add("c10", "//div[@id=1]", null, 2)
    add("c11", "//div[@id=1]", null, 3)
    add("c12", "img@text", null, 1)
    add("c13", "@css:img@text", null, 1)
    add("c14", "//img[@class='a']/@text", null, 1)
    add("c15", "text", "@js:x", 1)
    add("c16", "text", "{{pre}}", 1)
    add("c17", "text", null, 9)
    add("c18", "text,{\"a\":1}", null, 1)
    add("c19", "class.name.0@href", null, 2)
    val out = StringBuilder("[{\"scenario\":\"autoComplete\",\"pages\":[")
    for ((index, text) in rows.withIndex()) {
        if (index > 0) out.append(",")
        out.append("{\"text\":\"").append(escape(text)).append("\"}")
    }
    out.append("]}]")
    println(out.toString())
}
