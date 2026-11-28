package io.legado.app.utils

object Main {
    private val scenarios = LinkedHashMap<String, MutableList<String>>()

    private fun rec(scenario: String, text: String) {
        scenarios.getOrPut(scenario) { mutableListOf() }.add(text)
    }

    private fun esc(s: String): String {
        val b = StringBuilder()
        for (c in s) {
            when {
                c == '"' -> b.append("\\\"")
                c == '\\' -> b.append("\\\\")
                c == '\n' -> b.append("\\n")
                c == '\r' -> b.append("\\r")
                c == '\t' -> b.append("\\t")
                c.code < 0x20 -> b.append(String.format("\\u%04x", c.code))
                else -> b.append(c)
            }
        }
        return b.toString()
    }

    private fun show(s: String?): String = if (s == null) "<null>" else "[" + s + "]"

    private fun render(): String {
        val sb = StringBuilder("[")
        var first = true
        for ((name, rows) in scenarios) {
            if (!first) sb.append(',')
            first = false
            sb.append("{\"scenario\":\"").append(esc(name)).append("\",\"pages\":[")
            var i = 0
            for (row in rows) {
                if (i > 0) sb.append(',')
                i++
                sb.append("{\"text\":\"").append(esc(row)).append("\"}")
            }
            sb.append("]}")
        }
        sb.append(']')
        return sb.toString()
    }

    @JvmStatic
    fun main(args: Array<String>) {
        // s01 半角转全角
        for (input in listOf("abc 123", "", "中文", "~!@", "　")) {
            rec("s01_half_to_full", "in=" + show(input) + " out=" + show(StringUtils.halfToFull(input)))
        }
        // s02 全角转半角
        for (input in listOf("ＡＢＣ　１２３", "中文", "", "ａｂｃ！")) {
            rec("s02_full_to_half", "in=" + show(input) + " out=" + show(StringUtils.fullToHalf(input)))
        }
        // s03 首字母大写
        for (input in listOf("hello", "Hello world", "1abc", "中文abc")) {
            rec("s03_to_first_capital", "in=" + show(input) + " out=" + show(StringUtils.toFirstCapital(input)))
        }
        // s04 中文数字转 Int
        for (input in listOf("一零二五", "一千零二十五", "一千二", "十二", "一百二十三", "五万", "三亿", "abc")) {
            rec("s04_chinese_num_to_int", "in=" + show(input) + " out=" + StringUtils.chineseNumToInt(input))
        }
        // s05 字符串转 Int（含 null）
        val s05 = listOf("123", " 12 3 ", "１２３", "一百二十三", "-42", "abc", "")
        for (input in s05) {
            rec("s05_string_to_int", "in=" + show(input) + " out=" + StringUtils.stringToInt(input))
        }
        rec("s05_string_to_int", "in=<null> out=" + StringUtils.stringToInt(null))
        // s06 是否包含数字
        for (input in listOf("abc123", "abc", "", "１２３")) {
            rec("s06_contain_number", "in=" + show(input) + " out=" + StringUtils.isContainNumber(input))
        }
        // s07 是否数字
        for (input in listOf("123", "-123", "+123", "12a", "", "１２３")) {
            rec("s07_numeric", "in=" + show(input) + " out=" + StringUtils.isNumeric(input))
        }
        // s08 字数格式化（Int 重载）
        for (words in listOf(0, -5, 500, 10000, 10001, 15000, 20000, 12345, 16777217)) {
            rec("s08_word_count_int", "in=" + words + " out=" + show(StringUtils.wordCountFormat(words)))
        }
        // s09 字数格式化（String? 重载）
        for (input in listOf("123", "15000", "abc", "", "１２３", "10000")) {
            rec("s09_word_count_str", "in=" + show(input) + " out=" + show(StringUtils.wordCountFormat(input)))
        }
        rec("s09_word_count_str", "in=<null> out=" + show(StringUtils.wordCountFormat(null)))
        // s10 trim
        for (input in listOf(" a b ", "　全角　", "", "   ", "\tabc\n")) {
            rec("s10_trim", "in=" + show(input) + " out=" + show(StringUtils.trim(input)))
        }
        // s11 repeat
        for (pair in listOf("ab" to 3, "" to 5, "x" to 1, "y" to 0)) {
            rec("s11_repeat", "in=" + show(pair.first) + "x" + pair.second + " out=" + show(StringUtils.repeat(pair.first, pair.second)))
        }
        // s12 移除 \\uXXXX
        for (input in listOf("\\u4e2d\\u6587", "no-escape", "\\u0041", "\\uZZZZ")) {
            rec("s12_remove_utf", "in=" + show(input) + " out=" + show(StringUtils.removeUTFCharacters(input)))
        }
        rec("s12_remove_utf", "in=<null> out=" + show(StringUtils.removeUTFCharacters(null)))
        // s13 gzip + base64 往返（上游 compress 未 finish gzip，故往返必失败：只记开关与 base64 长度）
        for (input in listOf("hello", "中文字符串 abc", StringUtils.repeat("repeat-", 32))) {
            val compressed = StringUtils.compress(input)
            val compressedOk = compressed.isSuccess
            val b64len = compressed.map { it.length }.getOrDefault(-1)
            val roundtrip = compressed.fold(
                onSuccess = { c -> if (StringUtils.unCompress(c).isSuccess) "success" else "failure" },
                onFailure = { "skip" }
            )
            rec(
                "s13_gzip_roundtrip",
                "in=" + show(input) + " compressed=" + (if (compressedOk) "success" else "failure") +
                    " b64len=" + b64len + " b64=" + show(compressed.getOrDefault("")) + " roundtrip=" + roundtrip
            )
        }
        // s14 dateConvert（只走「解析出的时间 12 小时制为 0 点」这条与当前时刻无关的分支）
        for (pair in listOf("2020-01-01 00:00" to "yyyy-MM-dd HH:mm", "1999-12-31 00:00" to "yyyy-MM-dd HH:mm", "not-a-date" to "yyyy-MM-dd HH:mm")) {
            rec("s14_date_convert", "in=" + show(pair.first) + " pattern=" + pair.second + " out=" + show(StringUtils.dateConvert(pair.first, pair.second)))
        }
        // s15 formatFriendlyDate（远日期只走 else 分支，与「今天」无关）
        for (pair in listOf("2020-01-01" to "yyyy-MM-dd", "2025-06-15" to "yyyy-MM-dd")) {
            rec("s15_format_friendly_date", "in=" + show(pair.first) + " pattern=" + pair.second + " out=" + show(StringUtils.formatFriendlyDate(pair.first, pair.second)))
        }
        println(render())
    }
}
