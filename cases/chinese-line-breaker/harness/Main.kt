package io.legado.app.feature.reader.core.layout

/**
 * chinese-line-breaker 切片的 golden harness —— 只产证据，不含被测逻辑。
 *
 * 输入全部由本文件钉死，不读字体、不读 locale、不读系统宽度表：
 *  - cluster 一律按 Unicode code point 切分（代理对算一个 cluster、两个字符）；
 *  - 宽度按字符类别固定给出（见 [widthOf]），因此同一输入跑多少次都逐字节一致。
 *
 * 每个 scenario 的每一行是一页 {"text": ...}，形状与 verify-fidelity 默认契约一致：
 * [{scenario, pages:[{text}]}]。
 */
object Main {
    private val scenarios = LinkedHashMap<String, MutableList<String>>()

    private fun rec(scenario: String, row: String) {
        scenarios.getOrPut(scenario) { mutableListOf() }.add(row)
    }

    private fun hex4(value: Int): String {
        val digits = "0123456789abcdef"
        return "" + digits[(value shr 12) and 0xF] + digits[(value shr 8) and 0xF] +
            digits[(value shr 4) and 0xF] + digits[value and 0xF]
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
                c.code < 0x20 || c.code == 0x7F -> b.append("\\u" + hex4(c.code))
                else -> b.append(c)
            }
        }
        return b.toString()
    }

    /** 宽字符码位（CJK、CJK 标点、全角、弯引号、省略号、破折号）。 */
    private fun isWide(cp: Int): Boolean =
        (cp in 0x4E00..0x9FFF) || (cp in 0x3400..0x4DBF) || (cp in 0xF900..0xFAFF) ||
            (cp in 0x3000..0x303F) || (cp in 0xFF00..0xFFEF) ||
            (cp in 0x2018..0x201D) || cp == 0x2026 || cp == 0x2014

    /** 与字体无关的钉死宽度：词间空格 30 / 宽字符 100 / 数字 45 / 拉丁字母 50 / 其余 40。 */
    private fun widthOf(cluster: String): Float {
        if (cluster.isNotEmpty() && cluster.all { it.isWhitespace() || Character.isSpaceChar(it) }) return 30f
        val cp = cluster.codePointAt(0)
        if (isWide(cp)) return 100f
        if (Character.isDigit(cp)) return 45f
        if (cp in 0x41..0x5A || cp in 0x61..0x7A) return 50f
        return 40f
    }

    private fun clustersOf(text: String): List<String> {
        val out = ArrayList<String>()
        var offset = 0
        while (offset < text.length) {
            val cp = text.codePointAt(offset)
            val size = Character.charCount(cp)
            out.add(text.substring(offset, offset + size))
            offset += size
        }
        return out
    }

    private fun ints(values: IntArray): String = values.joinToString(",")

    private fun run(
        scenario: String,
        label: String,
        text: String,
        widthPx: Int,
        ideographWidthPx: Int = 100,
        letterSpacingPx: Int = 0,
        indentCharacters: Int = 0,
        firstLineWidthPx: Int = 0,
    ) {
        val firstWidth = if (firstLineWidthPx == 0) widthPx else firstLineWidthPx
        val clusters = clustersOf(text)
        val widthsPx = FloatArray(clusters.size) { widthOf(clusters[it]) }
        val breaker = ChineseLineBreaker(
            clusters = clusters,
            widthsPx = widthsPx,
            indentCharacters = indentCharacters,
            widthPx = widthPx,
            ideographWidthPx = ideographWidthPx.toFloat(),
            letterSpacingPx = letterSpacingPx.toFloat(),
            firstLineWidthPx = firstWidth,
        )
        val ch = breaker.lineStarts
        val cl = breaker.lineClusterStarts
        val w = breaker.lineWidthsPx
        val nonIntegral = ArrayList<Int>()
        for (i in w.indices) {
            if (w[i] != w[i].toLong().toFloat()) nonIntegral.add(i)
        }
        val widthCols = (0 until w.size).joinToString(",") { w[it].toLong().toString() }
        val forbidden = StringBuilder()
        for (i in 0 until clusters.size) {
            if (breaker.isForbiddenBreakAt(i)) {
                if (forbidden.isNotEmpty()) forbidden.append(",")
                forbidden.append(i)
            }
        }
        rec(
            scenario,
            "case=" + esc(label) + " w=" + widthPx + " fw=" + firstWidth + " ind=" + indentCharacters +
                " iw=" + ideographWidthPx + " ls=" + letterSpacingPx +
                " in=[" + esc(text) + "] n=" + breaker.lineCount +
                " ch=" + ints(ch) + " cl=" + ints(cl) + " wpx=" + widthCols +
                " nonint=" + nonIntegral.joinToString(",") + " fb=" + forbidden,
        )
        for (i in 0 until breaker.lineCount) {
            val start = cl[i]
            val end = if (i + 1 < cl.size) cl[i + 1] else clusters.size
            val inRange = start in 0..end && end <= clusters.size
            val body = if (inRange) clusters.subList(start, end).joinToString("") else ""
            val overlapped = if (inRange) "" else " OVERLAP"
            val charEnd = if (i + 1 < ch.size) ch[i + 1] else text.length
            rec(
                scenario,
                "L" + i + " cs=" + start + " ce=" + end + " ch=" + ch[i] + " che=" + charEnd +
                    " w=" + w[i].toLong() + " t=[" + esc(body) + "]" + overlapped,
            )
        }
    }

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
        // s01 空输入：clusters 为空时 breakLines 立刻返回，只留一条起始 0
        run("s01_empty", "empty", "", 300)
        // s02 单字符：恰好等于行宽 / 远小于行宽 / 拉丁 / 空格
        run("s02_single", "single_cjk_exact", "中", 100)
        run("s02_single", "single_cjk_roomy", "中", 300)
        run("s02_single", "single_latin", "a", 300)
        run("s02_single", "single_space", " ", 300)
        // s03 单字符超宽：上游先产一条零宽行，再补一行
        run("s03_overflow_single", "single_cjk_overflow", "中", 99)
        // s04 纯中文：宽度恰好落在字符边界 / 不满一行 / 每行一字余 1px
        run("s04_cjk_exact", "cjk8_w300", "中文断行测试用例", 300)
        run("s04_cjk_exact", "cjk8_w250", "中文断行测试用例", 250)
        run("s04_cjk_exact", "cjk8_w101", "中文断行测试用例", 101)
        // s05 中英混排
        run("s05_mixed", "mixed_w300", "这是一段mixed中英文text混排的例子", 300)
        run("s05_mixed", "mixed_w180", "这是一段mixed中英文text混排的例子", 180)
        // s06 标点避头尾：行首禁则（收尾标点）/ 半角标点
        run("s06_punct", "punct_w250", "你好，世界。再见！", 250)
        run("s06_punct", "punct_w300", "你好，世界。再见！", 300)
        run("s06_punct", "ascii_punct", "你好,world.再见", 250)
        // s07 开引号不留行尾
        run("s07_opening", "opening_w250", "他说“你好”然后走了", 250)
        run("s07_opening", "opening_w200", "他说“（你好）”然后走了", 200)
        // s08 超长不可断 token：整词比行宽还长时退回逐字断
        run("s08_long_token", "long_latin", "这是一个UnbreakableLongTokenHere结束", 300)
        run("s08_long_token", "long_digits", "编号12345678901234567890结束", 300)
        // s09 拉丁整词回退与开标点（#2449）
        run("s09_latin_word", "bracket_w250", "嗯[Energy]很大", 250)
        run("s09_latin_word", "bracket_at_line_start", "[Energy]", 150)
        run("s09_latin_word", "quote_word", "\"Hi,\" she said. \"Bye.\"", 150)
        // s10 撇号留在单词里
        run("s10_apostrophe", "apostrophe_w150", "don't stop, it's fine", 150)
        run("s10_apostrophe", "apostrophe_w110", "don't stop", 110)
        // s11 词间空格只能留在行尾，不许落到行首
        run("s11_space", "space_w110", "one two three four", 110)
        run("s11_space", "space_w60", "a b c", 60)
        // s12 首行缩进 + 首行独立宽度
        run("s12_indent", "indent2_w300_fw200", "中文断行测试用例", 300, indentCharacters = 2, firstLineWidthPx = 200)
        run("s12_indent", "indent0_w300_fw200", "中文断行测试用例", 300, firstLineWidthPx = 200)
        // s13 字距：widthLimit = width + letterSpacing
        run("s13_letter_spacing", "ls10_w300", "中文断行测试用例", 300, letterSpacingPx = 10)
        run("s13_letter_spacing", "ls10_w290", "中文断行测试用例", 290, letterSpacingPx = 10)
        // s14 悬挂：全角标点留在本行，行宽可超出右边界
        run("s14_hang", "hang_double_open", "中（（中", 200)
        run("s14_hang", "hang_close_pair", "中好好）好", 200)
        // s15 回退（recheck）：可压缩标点导致退到更早的合法边界
        run("s15_rewind", "rewind_quote", "中文“引”", 350)
        run("s15_rewind", "rewind_ascii", "中文\"引\"", 350)
        // s16 多段文本连续断行
        run("s16_multi_paragraph", "p1_cjk", "第一段文字。", 200)
        run("s16_multi_paragraph", "p2_latin", "Second paragraph here.", 200)
        run("s16_multi_paragraph", "p3_mixed", "混排mixed段落。", 200)
        // s17 禁断点位图（分页复用同一谓词）
        run("s17_forbidden", "fb_quotes", "“a，b”", 400)
        run("s17_forbidden", "fb_consecutive_close", "a！！！！", 400)
        // s18 代理对：超 BMP 字符算一个 cluster、两个字符
        run("s18_surrogate", "emoji_w250", "中文😀测试", 250)
        run("s18_surrogate", "emoji_w150", "中文😀测试", 150)
        // s19 极窄行宽（每行一字）
        run("s19_narrow", "narrow_w100", "中文断行", 100)
        println(render())
    }
}
