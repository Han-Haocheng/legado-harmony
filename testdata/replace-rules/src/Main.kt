package replaceexp

import io.legado.app.data.entities.ReplaceRule

object Main {

    private fun esc(s: String): String {
        val sb = StringBuilder()
        for (c in s) {
            when (c) {
                '"' -> sb.append("\\\"")
                '\\' -> sb.append("\\\\")
                '\n' -> sb.append("\\n")
                '\r' -> sb.append("\\r")
                '\t' -> sb.append("\\t")
                else -> if (c.code < 0x20) sb.append(String.format("\\u%04x", c.code)) else sb.append(c)
            }
        }
        return sb.toString()
    }

    fun applyRules(text: String, rules: List<ReplaceRule>, forTitle: Boolean): String {
        var out = text
        for (rule in rules.sortedBy { it.order }) {
            if (!rule.isEnabled) continue
            if (rule.pattern.isEmpty()) continue
            val inScope = if (forTitle) rule.scopeTitle else rule.scopeContent
            if (!inScope) continue
            out = try {
                if (rule.isRegex) out.replace(rule.regex, rule.replacement)
                else out.replace(rule.pattern, rule.replacement)
            } catch (_: Exception) {
                out
            }
        }
        return out
    }

    private fun rule(
        name: String,
        pattern: String,
        replacement: String,
        isRegex: Boolean = true,
        order: Int = 0,
        scopeTitle: Boolean = false,
        scopeContent: Boolean = true,
        isEnabled: Boolean = true,
    ) = ReplaceRule(
        name = name, pattern = pattern, replacement = replacement,
        isRegex = isRegex, order = order,
        scopeTitle = scopeTitle, scopeContent = scopeContent, isEnabled = isEnabled,
    )

    @JvmStatic
    fun main(args: Array<String>) {
        val out = ArrayList<String>()
        fun scenario(name: String, text: String, rules: List<ReplaceRule>, forTitle: Boolean = false) {
            out.add("{\"scenario\":\"" + name + "\",\"result\":\"" + esc(applyRules(text, rules, forTitle)) + "\"}")
        }

        scenario("r1_regex_global", "广告A 正文 广告B 正文 广告C",
            listOf(rule("去广告", "广告[A-C]", "", order = 1)))

        scenario("r2_group_ref", "第12章 开始 第345章 结束",
            listOf(rule("章节号", "第(\\d+)章", "第 \$1 节", order = 1)))

        scenario("r3_literal_meta", "价格 a.b.c 和 aXbYc",
            listOf(rule("字面量", "a.b.c", "[点]", isRegex = false, order = 1)))

        scenario("r4_ordered", "aaa bbb ccc",
            listOf(rule("第二条", "X", "Y", order = 2), rule("第一条", "bbb", "X", order = 1)))

        scenario("r5_disabled", "保留 删除我 保留",
            listOf(rule("禁用", "删除我", "", order = 1, isEnabled = false)))

        scenario("r6_scope_title", "标题里的词 正文里的词",
            listOf(rule("标题专用", "词", "字", order = 1, scopeTitle = true, scopeContent = false)), forTitle = true)
        scenario("r6_scope_content", "标题里的词 正文里的词",
            listOf(rule("标题专用", "词", "字", order = 1, scopeTitle = true, scopeContent = false)), forTitle = false)

        scenario("r7_empty_pattern", "内容不变", listOf(rule("空", "", "x", order = 1)))

        scenario("r8_invalid_regex", "内容不变", listOf(rule("坏正则", "([", "x", order = 1)))

        scenario("r9_newlines", "第一行\n\n第二行   多余空格\n第三行",
            listOf(rule("多空行", "\n{2,}", "\n", order = 1), rule("多空格", " {2,}", " ", order = 2)))

        scenario("r10_cjk", "他说：“你好……”然后走了。",
            listOf(rule("中文引号", "[“”]", "\"", order = 1)))

        scenario("r11_greedy", "<p>段落一</p><p>段落二</p>",
            listOf(rule("去标签", "<p>(.*?)</p>", "\$1\n", order = 1)))

        scenario("r12_dollar", "价格100元", listOf(rule("美元符", "100", "\\\$100", order = 1)))

        scenario("r13_backreference", "abc123def456",
            listOf(rule("数字加括号", "(\\d+)", "[\$1]", order = 1)))

        scenario("r14_unicode_class", "Hello 世界 123 ＡＢＣ",
            listOf(rule("保留中文", "[^\\u4e00-\\u9fa5]+", "", order = 1)))

        println("[" + out.joinToString(",") + "]")
    }
}
