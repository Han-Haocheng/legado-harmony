package io.legado.app.help.config

import android.content.InMemorySharedPreferences
import io.legado.app.R
import splitties.init.appCtx

/**
 * 闭包内 harness：驱动 CustomTipPlaceholder（12 个占位符 + 解析/校验）与 SourceConfig（书源评分/前缀删除）
 * 跑确定性场景。SharedPreferences 为内存替身，不碰真实存储。
 */
object Main {
    private val scenarios = LinkedHashMap<String, MutableList<String>>()

    private fun rec(scenario: String, s: String) {
        scenarios.getOrPut(scenario) { mutableListOf() }.add(s)
    }

    private fun esc(s: String): String {
        val b = StringBuilder()
        for (c in s) {
            when (c) {
                '"' -> b.append("\\\"")
                '\\' -> b.append("\\\\")
                '\n' -> b.append("\\n")
                else -> if (c.code < 0x20) b.append("\\u%04x".format(c.code)) else b.append(c)
            }
        }
        return b.toString()
    }

    private fun render(): String {
        val sb = StringBuilder("[")
        var first = true
        for ((name, rows) in scenarios) {
            if (!first) sb.append(',')
            first = false
            sb.append("{\"scenario\":\"").append(esc(name)).append("\",\"pages\":[")
            rows.forEachIndexed { i, row ->
                if (i > 0) sb.append(',')
                sb.append("{\"text\":\"").append(esc(row)).append("\"}")
            }
            sb.append("]}")
        }
        sb.append(']')
        return sb.toString()
    }

    private val labelNames: Map<Int, String> = mapOf(
        R.string.placeholder_book_name to "placeholder_book_name",
        R.string.placeholder_chapter_title to "placeholder_chapter_title",
        R.string.placeholder_time to "placeholder_time",
        R.string.placeholder_battery_percent to "placeholder_battery_percent",
        R.string.placeholder_chapter_index to "placeholder_chapter_index",
        R.string.placeholder_chapter_size to "placeholder_chapter_size",
        R.string.placeholder_page_index to "placeholder_page_index",
        R.string.placeholder_page_size to "placeholder_page_size",
        R.string.placeholder_page_remaining to "placeholder_page_remaining",
        R.string.placeholder_read_progress to "placeholder_read_progress",
        R.string.placeholder_full_page_index to "placeholder_full_page_index",
        R.string.placeholder_full_page_size to "placeholder_full_page_size"
    )

    @JvmStatic
    fun main(args: Array<String>) {
        // s1: 12 个占位符 token/key/label（声明顺序）
        for (p in CustomTipPlaceholder.values()) {
            rec(
                "s1_tokens_keys_labels",
                p.token + "|" + p.key + "|" + (labelNames[p.labelRes] ?: "?" )
            )
        }

        // s2: 基础提取
        rec("s2_extract_basic", "a=" + CustomTipPlaceholder.extractPlaceholders("A{BookName}B{Time}C"))
        rec("s2_extract_basic", "empty=" + CustomTipPlaceholder.extractPlaceholders(""))
        rec("s2_extract_basic", "none=" + CustomTipPlaceholder.extractPlaceholders("plain text"))

        // s3: 边界：嵌套/未闭合/空花括号/相邻/重复
        rec("s3_extract_edges", "nested=" + CustomTipPlaceholder.extractPlaceholders("A{B{C}}D"))
        rec("s3_extract_edges", "unclosed=" + CustomTipPlaceholder.extractPlaceholders("x{BookName"))
        rec("s3_extract_edges", "unclosed_mid=" + CustomTipPlaceholder.extractPlaceholders("{A}{B{c}"))
        rec("s3_extract_edges", "empty_braces=" + CustomTipPlaceholder.extractPlaceholders("{}x{X}"))
        rec("s3_extract_edges", "adjacent=" + CustomTipPlaceholder.extractPlaceholders("{A}{B}"))
        rec("s3_extract_edges", "dup=" + CustomTipPlaceholder.extractPlaceholders("{A}{A}"))
        rec("s3_extract_edges", "open_after_close=" + CustomTipPlaceholder.extractPlaceholders("}{A}"))

        // s4: isValid
        rec("s4_is_valid", "empty=" + CustomTipPlaceholder.isValid(""))
        rec("s4_is_valid", "plain=" + CustomTipPlaceholder.isValid("plain"))
        rec("s4_is_valid", "one=" + CustomTipPlaceholder.isValid("{BookName}"))
        rec("s4_is_valid", "many=" + CustomTipPlaceholder.isValid("{BookName}-{Time}-{PageIndex}"))
        rec("s4_is_valid", "unknown=" + CustomTipPlaceholder.isValid("{Oops}"))
        rec("s4_is_valid", "mixed=" + CustomTipPlaceholder.isValid("{BookName}{Oops}"))
        rec("s4_is_valid", "unclosed=" + CustomTipPlaceholder.isValid("x{BookName"))
        rec("s4_is_valid", "lowercase=" + CustomTipPlaceholder.isValid("{bookname}"))
        rec("s4_is_valid", "space=" + CustomTipPlaceholder.isValid("{ BookName}"))

        // 清理 SourceConfig SP（单对象在进程内只初始化一次）
        val sp = appCtx.getSharedPreferences("SourceConfig", 0) as InMemorySharedPreferences
        sp.data.clear()

        // s5: 正常评分与差量更新
        SourceConfig.setBookScore("o1", "n1", "a1", 5)
        rec("s5_score_flow", "book=" + SourceConfig.getBookScore("o1", "n1", "a1"))
        rec("s5_score_flow", "source=" + SourceConfig.getSourceScore("o1"))
        SourceConfig.setBookScore("o1", "n1", "a1", 3)
        rec("s5_score_flow", "book2=" + SourceConfig.getBookScore("o1", "n1", "a1"))
        rec("s5_score_flow", "source2=" + SourceConfig.getSourceScore("o1"))
        SourceConfig.setBookScore("o1", "n2", "a2", 2)
        rec("s5_score_flow", "source3=" + SourceConfig.getSourceScore("o1"))
        rec("s5_score_flow", "book3=" + SourceConfig.getBookScore("o1", "n2", "a2"))

        // s6: 0 / 负分差量
        SourceConfig.setBookScore("o2", "n", "a", 0)
        rec("s6_zero_negative", "zeroBook=" + SourceConfig.getBookScore("o2", "n", "a"))
        rec("s6_zero_negative", "zeroSource=" + SourceConfig.getSourceScore("o2"))
        SourceConfig.setBookScore("o2", "n", "a", -4)
        rec("s6_zero_negative", "negBook=" + SourceConfig.getBookScore("o2", "n", "a"))
        rec("s6_zero_negative", "negSource=" + SourceConfig.getSourceScore("o2"))
        SourceConfig.setBookScore("o2", "n", "a", 2)
        rec("s6_zero_negative", "upBook=" + SourceConfig.getBookScore("o2", "n", "a"))
        rec("s6_zero_negative", "upSource=" + SourceConfig.getSourceScore("o2"))

        // s7: 缺失分支
        rec("s7_missing", "book=" + SourceConfig.getBookScore("none", "n", "a"))
        rec("s7_missing", "source=" + SourceConfig.getSourceScore("none"))

        // s8: removeSource 前缀删除（o3 同时命中 o30）
        SourceConfig.setBookScore("o3", "n", "a", 1)
        SourceConfig.setBookScore("o30", "n", "a", 2)
        SourceConfig.setBookScore("o4", "n", "a", 3)
        SourceConfig.removeSource("o3")
        rec("s8_remove_prefix", "s3=" + SourceConfig.getSourceScore("o3"))
        rec("s8_remove_prefix", "s30=" + SourceConfig.getSourceScore("o30"))
        rec("s8_remove_prefix", "s4=" + SourceConfig.getSourceScore("o4"))
        rec("s8_remove_prefix", "b3=" + SourceConfig.getBookScore("o3", "n", "a"))
        rec("s8_remove_prefix", "b30=" + SourceConfig.getBookScore("o30", "n", "a"))
        rec("s8_remove_prefix", "b4=" + SourceConfig.getBookScore("o4", "n", "a"))

        // s9: 空 origin：只清空 SourceConfig 自己的 SP，其它 SP 不受影响
        val other = appCtx.getSharedPreferences("Other", 0) as InMemorySharedPreferences
        other.data["keep"] = 1
        SourceConfig.setBookScore("", "n", "", 7)
        rec("s9_empty_origin", "source=" + SourceConfig.getSourceScore(""))
        rec("s9_empty_origin", "book=" + SourceConfig.getBookScore("", "n", ""))
        SourceConfig.removeSource("")
        rec("s9_empty_origin", "afterSource=" + SourceConfig.getSourceScore(""))
        rec("s9_empty_origin", "afterBook=" + SourceConfig.getBookScore("", "n", ""))
        rec("s9_empty_origin", "otherKept=" + (other.data["keep"] == 1))

        print(render())
    }
}