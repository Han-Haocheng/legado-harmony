package io.legado.app.utils

/**
 * cnCompare golden harness —— 只产证据，不含被测逻辑。
 *
 * 被测物 = 真实上游 StringExtensions.kt 的 fun String.cnCompare（utils/StringExtensions.kt:97-104），
 * golden 由 JVM 执行该文件在 pin 2e2c63c3 的真实字节产出；android.icu 边界由 prepare 落的替身提供，
 * 替身语义 = java.text.Collator.getInstance(Locale.CHINA)（JVM CLDR zh 拼音序 tailoring，与
 * android.icu Collator zh 拼音序同源）。
 *
 * 样本设计对照 issue #544 四类边界：
 *   多音字（重庆/重量、长安/长期、音乐/快乐、行长/银行）；全半角（Ａ/＠/１ vs A/@/1）；
 *   繁简（傳/國/麵/復/於/醜/後/裡 与简体一一对照）；拼音核 + 声调 + 中英混排 + 章节号 + 标点/空格。
 *
 * 每个 scenario 输出一行 {"text": ...}，形状 [{scenario, pages:[{text}]}]（verify-fidelity 默认契约）。
 */
object Main {
    private val scenarios = LinkedHashMap<String, MutableList<String>>()

    private fun rec(scenario: String, row: String) {
        scenarios.getOrPut(scenario) { mutableListOf() }.add(row)
    }

    private fun signOf(x: Int): String = if (x < 0) "-1" else if (x > 0) "1" else "0"

    /** 输出转义：非 ASCII 码点 → \\uXXXX，行文本纯 ASCII，golden 与 locale/JVM 默认编码无关。 */
    private fun esc(s: String): String {
        val b = StringBuilder()
        var i = 0
        while (i < s.length) {
            val cp = s.codePointAt(i)
            if (cp < 0x80) b.appendCodePoint(cp) else b.append(String.format("\\u%04x", cp))
            i += Character.charCount(cp)
        }
        return b.toString()
    }

    /** 被测物唯一入口：真实上游 String.cnCompare（闭包内逐字节 pin 源码）。 */
    private fun cnCompareJvm(left: String, right: String): Int = left.cnCompare(right)

    private fun pair(scenario: String, left: String, right: String) {
        val c = cnCompareJvm(left, right)
        rec(scenario, esc("cmp|[" + left + "]vs[" + right + "]|" + signOf(c)))
    }

    private fun sortedList(scenario: String, items: List<String>) {
        val sorted = items.sortedWith { a, b -> cnCompareJvm(a, b) }
        rec(scenario, esc("sorted|" + sorted.joinToString(">")))
    }

    @JvmStatic
    fun main(args: Array<String>) {
        pair("s01_empty", "", "")
        pair("s02_empty_vs_char", "", "阿")
        pair("s04_polyphone_ca", "长安", "长期")
        pair("s05_polyphone_yl", "音乐", "快乐")
        pair("s06_polyphone_hang", "行长", "银行")
        pair("s07_fw_latin_A", "Ａ", "A")
        pair("s08_fw_latin_a", "ａ", "a")
        pair("s09_fw_digit", "１", "1")
        pair("s10_fw_at", "＠", "@")
        pair("s11_digit_vs_han", "1", "一")
        pair("s12_ts_chuan", "传", "傳")
        pair("s13_ts_guo", "国", "國")
        pair("s14_ts_mian", "面", "麵")
        pair("s15_ts_fu", "复", "復")
        pair("s16_ts_yu", "于", "於")
        pair("s17_ts_chou", "丑", "醜")
        pair("s18_ts_hou", "后", "後")
        pair("s19_ts_li", "里", "裡")
        pair("s23_tone_ma1", "妈", "麻")
        pair("s24_tone_ma2", "麻", "马")
        pair("s25_tone_ma3", "马", "骂")
        pair("s27_mid_dot", "书·名", "书名")
        pair("s28_guillemet", "《书名》", "书名")
        pair("s29_case", "abc", "ABC")
        pair("s30_ch_num", "第1章", "第10章")
        pair("s31_ch_num2", "第10章", "第2章")
        pair("s32_pinyin_bj_cd", "北京", "成都")
        pair("s33_polyphone_cd_cq", "成都", "重庆")
        pair("s35_initial_z", "张三", "赵四")
        pair("s36_initial_z2", "赵四", "周五")
        pair("s37_initial_z3", "周五", "郑六")
        pair("s38_full_punct", "：", ":")
        pair("s39_polyphone_du", "成都", "全都")
        pair("s40_polyphone_shi", "什么", "什锦")
        pair("s41_polyphone_chu", "处理", "到处")
        sortedList("L2_z_initial", listOf("张三", "赵四", "周五", "郑六"))
        sortedList("L3_tone_seq", listOf("妈", "麻", "马", "骂"))
        println(render())
    }

    /** JSON 字符串转义：行文本里的字面反斜杠（\\uXXXX）必须加倍，解码后 == 行文本本身。 */
    private fun jsonEsc(s: String): String {
        val b = StringBuilder()
        for (c in s) {
            when {
                c == '\\' -> b.append("\\\\")
                c == '"' -> b.append("\\" + "\"")
                c.code < 0x20 -> b.append(String.format("\\u%04x", c.code))
                else -> b.append(c)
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
            sb.append('{').append("\"scenario\"").append(':').append("\"").append(name).append("\"")
            sb.append(',').append("\"pages\"").append(':').append('[')
            rows.forEachIndexed { i, row ->
                if (i > 0) sb.append(',')
                sb.append('{').append("\"text\"").append(':').append("\"").append(jsonEsc(row)).append("\"").append('}')
            }
            sb.append(']').append('}')
        }
        sb.append(']')
        return sb.toString()
    }
}
