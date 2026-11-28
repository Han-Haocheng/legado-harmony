package io.legado.app.feature.reader.core.cast

/**
 * cast-markers 的 JVM 侧 harness（s-tier 步 5 / PIPELINE 步 5）。
 *
 * 被测主体是本切片闭包里的 2 个文件：CastMarkers.kt（267 行，object CastMarkers）
 * 与 CastSyntax.kt（108 行，class CastSyntax + object CastSyntaxHolder）。
 * 输出形状固定为 [{scenario,pages:[{text}]}]，每行一条断言字符串；
 * 不依赖时间戳、随机数、绝对路径或文件系统，双跑逐字节一致。
 *
 * 覆盖要求（派单）：空文本、纯标点、长段无法一次读完（分块 + base 偏移）、
 * offset 跨全角/半角与 emoji（代理对）、连续标记合并、边界恰好落在标记内。
 */
object Main {

    private val EMOJI: String = "\uD83D\uDE00"

    private val scenarios: LinkedHashMap<String, MutableList<String>> = LinkedHashMap()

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

    private fun rangeStr(ranges: List<Pair<Int, Int>>): String {
        val sb = StringBuilder("[")
        var first = true
        for (range in ranges) {
            if (!first) sb.append(",")
            first = false
            sb.append(range.first).append("-").append(range.second)
        }
        return sb.append("]").toString()
    }

    private fun matchStr(list: List<CastMarkers.Match>): String {
        val sb = StringBuilder("[")
        var first = true
        for (item in list) {
            if (!first) sb.append(",")
            first = false
            sb.append(item.start).append("-").append(item.end)
                .append(":").append(item.name).append("/").append(item.voicePoolLabel)
        }
        return sb.append("]").toString()
    }

    private fun spanStr(span: CastMarkers.ClosedSpan?): String =
        if (span == null) "<null>" else span.ordinal.toString() + ":" + span.start + "-" + span.endExclusive

    /** 一行的核心断言：blank / strip / spoken / ranges / findMarkers 五个面同时给出。 */
    private fun core(text: String): String {
        val blank: String = CastMarkers.blank(text)
        val stripped: String = CastMarkers.strip(text)
        val spoken: CastMarkers.Spoken = CastMarkers.stripKeepingOffsets(text)
        return "in=" + show(text) +
            " len=" + text.length +
            " blank=" + show(blank) + "/" + blank.length +
            " strip=" + show(stripped) + "/" + stripped.length +
            " spoken=" + show(spoken.text) + "/" + spoken.text.length +
            " ranges=" + rangeStr(CastMarkers.markerRanges(text)) +
            " matches=" + matchStr(CastMarkers.findMarkers(text))
    }

    /** 逐字符喂一个 tracker，记录每次 feed 的返回值、ordinal 与闭合区间。 */
    private fun trackerRows(text: String, out: MutableList<String>) {
        val tracker = CastMarkers.CastQuoteTracker()
        for ((index, ch) in text.withIndex()) {
            val hit: Boolean = tracker.feed(ch)
            out.add(
                "i=" + index + " ch=" + ch + " hit=" + hit +
                    " ord=" + tracker.lastCastOrdinal +
                    " span=" + spanStr(tracker.lastClosedSpan),
            )
        }
        out.add("fed=" + tracker.fedCharacters + " lastOrd=" + tracker.lastCastOrdinal)
    }

    private fun longParagraph(): String {
        val sb = StringBuilder()
        val unit = "他抬头看了看天，“要下雨了”，然后说：“走吧。”她没有回答，只是把伞递过去。"
        for (i in 0 until 10) {
            sb.append("第").append(i + 1).append("段：")
            sb.append(unit)
        }
        sb.append("<<旁白（叙述）>>最后一句。")
        return sb.toString()
    }

    private fun stampRows(text: String, base: Int, out: MutableList<String>) {
        val spoken: CastMarkers.Spoken = CastMarkers.stripKeepingOffsets(text, base)
        out.add(
            "base=" + base + " len=" + text.length + " spokenLen=" + spoken.text.length +
                " spoken=" + show(spoken.text),
        )
        val low = -2
        val high = spoken.text.length + 2
        for (index in low..high) {
            out.add("base=" + base + " i=" + index + " -> " + spoken.storedOf(index))
        }
    }

    @JvmStatic
    fun main(args: Array<String>) {
        // s01 空文本：五个面都不许抛，且 injectParagraph 的空段/空分配两条短路分支行为一致
        run {
            rec("s01_empty_text", core(""))
            rec("s01_empty_text", "parse([])=" + show(CastMarkers.parse("")?.let { it.name + "/" + it.voicePoolLabel }))
            rec("s01_empty_text", "validName([])=" + CastMarkers.isValidName(""))
            rec("s01_empty_text", "markerText([],[])=" + show(CastMarkers.markerText("", "")))
            rec("s01_empty_text", "labelOf([],[])=" + show(CastMarkers.labelOf("", "")))
            val trackerA = CastMarkers.CastQuoteTracker()
            val injectedA: String = CastMarkers.injectParagraph("", trackerA, mapOf(0 to "<<甲>>"))
            rec("s01_empty_text", "inject(empty,labels=1)=" + show(injectedA) + " fed=" + trackerA.fedCharacters)
            val trackerB = CastMarkers.CastQuoteTracker()
            val injectedB: String = CastMarkers.injectParagraph("", trackerB, mapOf())
            rec("s01_empty_text", "inject(empty,labels=0)=" + show(injectedB) + " fed=" + trackerB.fedCharacters)
            rec("s01_empty_text", "quotePairs=" + CastMarkers.QuotePairs.size +
                " closeOnly=" + CastMarkers.CloseOnlyQuotes.size +
                " singleOpens=" + CastMarkers.SingleQuoteOpens.size)
        }

        // s02 纯标点：无引号、无标记，全部过滤器空转
        run {
            for (text in listOf("，。！？…；：", "……", "!!!???", "　", "　　", "—…—", "（）【】〈〉")) {
                rec("s02_pure_punctuation", core(text))
            }
        }

        // s03 长段无法一次读完：整段 offset + 按 40 字符分块（TTS 分句）后的 base 偏移连续
        run {
            val para: String = longParagraph()
            val whole: CastMarkers.Spoken = CastMarkers.stripKeepingOffsets(para)
            rec(
                "s03_long_paragraph",
                "para len=" + para.length + " spokenLen=" + whole.text.length +
                    " ranges=" + rangeStr(CastMarkers.markerRanges(para)) +
                    " matches=" + CastMarkers.findMarkers(para).size,
            )
            rec(
                "s03_long_paragraph",
                "whole storedOf(0)=" + whole.storedOf(0) +
                    " storedOf(mid)=" + whole.storedOf(whole.text.length / 2) +
                    " storedOf(len)=" + whole.storedOf(whole.text.length) +
                    " storedOf(len+5)=" + whole.storedOf(whole.text.length + 5),
            )
            val chunkSize = 40
            val tracker = CastMarkers.CastQuoteTracker()
            var base = 0
            while (base < para.length) {
                val until = if (base + chunkSize > para.length) para.length else base + chunkSize
                val chunk: String = para.substring(base, until)
                val spoken: CastMarkers.Spoken = CastMarkers.stripKeepingOffsets(chunk, base)
                for (ch in chunk) tracker.feed(ch)
                rec(
                    "s03_long_paragraph",
                    "chunkBase=" + base + " chunkLen=" + chunk.length +
                        " spokenLen=" + spoken.text.length +
                        " first=" + spoken.storedOf(0) +
                        " last=" + spoken.storedOf(spoken.text.length) +
                        " fed=" + tracker.fedCharacters +
                        " lastOrd=" + tracker.lastCastOrdinal,
                )
                base = until
            }
            // 分块还原表必须单调不减，且落在 [base, base+chunkLen]
            val probeBase = 80
            val probeChunk: String = para.substring(probeBase, probeBase + chunkSize)
            val probe: CastMarkers.Spoken = CastMarkers.stripKeepingOffsets(probeChunk, probeBase)
            val sb = StringBuilder()
            var prev = -1
            var monotonic = true
            var inRange = true
            for (index in 0..probe.text.length) {
                val mapped: Int = probe.storedOf(index)
                if (mapped < prev) monotonic = false
                if (mapped < probeBase || mapped > probeBase + probeChunk.length) inRange = false
                prev = mapped
                if (index % 8 == 0 || index == probe.text.length) {
                    sb.append(index).append("->").append(mapped).append(" ")
                }
            }
            rec(
                "s03_long_paragraph",
                "probeBase=" + probeBase + " monotonic=" + monotonic + " inRange=" + inRange +
                    " map=" + show(sb.toString().trim()),
            )
        }

        // s04 全角/半角混排：offset 单位是 UTF-16 code unit，全角与半角各占 1
        run {
            val inputs = listOf(
                "他说：abc 123，ＡＢＣ！１２３。",
                "<<李雷（男声）>> abc <<韩梅梅>> １２３",
                "「引号」『双层』“弯引号”'直引号'",
                "　全角空格　段首<<甲>>尾巴",
            )
            for (text in inputs) {
                rec("s04_width_mix", core(text))
            }
            rec("s04_width_mix", "fullwidthLen=" + "Ａ".length + " asciiLen=" + "A".length + " cjkLen=" + "中".length)
        }

        // s05 emoji（代理对）：长度按 2 个 code unit 计，标记下标随之平移
        run {
            val inputs = listOf(
                EMOJI + "<<甲>>",
                "a" + EMOJI + "<<乙（池）>>" + EMOJI,
                EMOJI + EMOJI + EMOJI,
                "<<甲>>" + EMOJI + "<<乙>>",
                "脸" + EMOJI + "字" + EMOJI + "尾",
            )
            for (text in inputs) {
                rec("s05_emoji_surrogate", core(text) + " units=" + text.length)
            }
            val text = EMOJI + "<<甲>>" + EMOJI
            val spoken: CastMarkers.Spoken = CastMarkers.stripKeepingOffsets(text)
            val sb = StringBuilder()
            for (index in 0..spoken.text.length + 1) {
                if (index % 1 == 0) sb.append(index).append("->").append(spoken.storedOf(index)).append(" ")
            }
            rec(
                "s05_emoji_surrogate",
                "in=" + show(text) + " len=" + text.length +
                    " spoken=" + show(spoken.text) + "/" + spoken.text.length +
                    " map=" + show(sb.toString().trim()),
            )
        }

        // s06 连续标记合并：相邻标记抹成连续空格；strip 后两段一起消失
        run {
            val inputs = listOf(
                "<<甲>><<乙>>",
                "前<<甲>><<乙>>后",
                "<<甲（池1）>><<乙（池2）>><<丙>>",
                "<<甲>> <<乙>>",
                "<<甲>><<甲>>",
                "<<甲>><<乙>><<丙>><<丁>>",
            )
            for (text in inputs) {
                rec("s06_adjacent_markers", core(text))
            }
            rec(
                "s06_adjacent_markers",
                "adjacentBlankSame=" + (CastMarkers.blank("<<甲>><<乙>>") == " ".repeat(12)) +
                    " adjacentStripEmpty=" + (CastMarkers.strip("<<甲>><<乙>>") == ""),
            )
        }

        // s07 边界恰好落在标记内：storedOf 在标记内部、标记端点上、越界时的取值
        run {
            val text = "开头<<甲（男声）>>中间<<乙>>结尾"
            val rows = mutableListOf<String>()
            stampRows(text, 0, rows)
            for (row in rows) rec("s07_boundary_inside_marker", row)
            val rowsBase = mutableListOf<String>()
            stampRows(text, 1000, rowsBase)
            for (row in rowsBase) rec("s07_boundary_inside_marker", row)
        }

        // s08 markerRanges / findMarkers：括号形式、单字符分隔、名字与池的上下界、非法输入
        run {
            val inputs = listOf(
                "<<甲>>",
                "<<甲（池）>>",
                "<<甲.池>>",
                "<<甲,池>>",
                "<<甲、池>>",
                "<<甲乙丙_丁>>",
                "<<甲（池>>",
                "<<（池）>>",
                "<<>>",
                "<< >>",
                "abc<<甲>>def",
                "<<甲>><<乙>>",
                "<<" + "名".repeat(24) + ">>",
                "<<" + "名".repeat(25) + ">>",
            )
            for (text in inputs) {
                rec(
                    "s08_marker_ranges",
                    "in=" + show(text) + " len=" + text.length +
                        " ranges=" + rangeStr(CastMarkers.markerRanges(text)) +
                        " matches=" + matchStr(CastMarkers.findMarkers(text)),
                )
            }
        }

        // s09 名字合法性 / 标记生成 / 胶囊标签 / 解析（含 trim 与截断）
        run {
            val names = listOf(
                "甲", " 乙 ", "丙".repeat(24), "丁".repeat(25), "戊（池）", "己&", "", " ",
                "庚.池", "辛|壬", "癸，子", "丑’寅",
                // NO-BREAK 空白三种：纯空白名、前导、尾随（Kotlin Char.isWhitespace 全口径必须裁掉它们）
                " ", " ", " ",
                " 甲", " 乙", " 丙",
                "甲 ", "乙 ", "丙 ",
            )
            for (name in names) {
                rec(
                    "s09_name_and_parse",
                    "name=" + show(name) +
                        " valid=" + CastMarkers.isValidName(name) +
                        " markerText=" + show(CastMarkers.markerText(name, "男声")) +
                        " labelOf=" + show(CastMarkers.labelOf(name, "男声")),
                )
            }
            for (pool in listOf(
                "", " ", "女声", "池".repeat(12), "池".repeat(13),
                " ", " ", " ", " 女声", "女声 ",
            )) {
                rec(
                    "s09_name_and_parse",
                    "name=[甲] pool=" + show(pool) +
                        " markerText=" + show(CastMarkers.markerText("甲", pool)) +
                        " labelOf=" + show(CastMarkers.labelOf("甲", pool)),
                )
            }
            for (text in listOf("<<甲>>", "<<甲（池）>>", "<<甲.池>>", "<<甲,池>>", "  <<甲>>  ", "abc<<甲>>def", "<<甲", "无标记", "<<>>")) {
                val parsed: CastMarkers.Parsed? = CastMarkers.parse(text)
                rec(
                    "s09_name_and_parse",
                    "parse in=" + show(text) + " out=" +
                        (if (parsed == null) "<null>" else show(parsed.name + "/" + parsed.voicePoolLabel)),
                )
            }
            // Kotlin Char.isWhitespace 全口径（28 码点 = Character.isWhitespace || Character.isSpaceChar）：
            // U+00A0 / U+2007 / U+202F 这三个 NO-BREAK 空格只被 isSpaceChar 认，是本切片被复核判
            // 「不等价」的根因之一（旧 golden 里这三个码点出现 0 次），必须逐码点取证。
            for (cp in listOf(" ", " ", " ")) {
                val code = String.format("U+%04X", cp[0].code)
                val parsedCp: CastMarkers.Parsed? = CastMarkers.parse("<<" + cp + ">>")
                rec(
                    "s09_name_and_parse",
                    "ws " + code +
                        " validName=" + CastMarkers.isValidName(cp) +
                        " parse=[<<" + cp + ">>] -> " +
                        (if (parsedCp == null) "<null>" else show(parsedCp.name + "/" + parsedCp.voicePoolLabel)) +
                        " find=[<<" + cp + "甲>>] -> " + matchStr(CastMarkers.findMarkers("<<" + cp + "甲>>")) +
                        " find=[<<甲" + cp + ">>] -> " + matchStr(CastMarkers.findMarkers("<<甲" + cp + ">>")) +
                        " labelOf=[甲," + code + "] " + show(CastMarkers.labelOf("甲", cp)) +
                        " markerText=[甲," + code + "] " + show(CastMarkers.markerText("甲", cp)),
                )
            }
        }

        // s10 blank 与 strip 的偏移差：blank 等长（偏移不变），strip 删字符（偏移前移）
        run {
            for (text in listOf("<<甲>>台词", "台词<<甲>>", "a<<甲>>b<<乙>>c", "<<甲>><<乙>>")) {
                val blank: String = CastMarkers.blank(text)
                val stripped: String = CastMarkers.strip(text)
                rec(
                    "s10_blank_vs_strip",
                    "in=" + show(text) + " len=" + text.length +
                        " blankLen=" + blank.length + " blankSameLen=" + (blank.length == text.length) +
                        " stripLen=" + stripped.length +
                        " removed=" + (text.length - stripped.length) +
                        " blank=" + show(blank) + " strip=" + show(stripped),
                )
            }
        }

        // s11 引号跟踪器：锚点编号、嵌套不编号、闭合区间
        run {
            for (text in listOf("“甲”", "“甲”‘乙’", "「外『内』外」", "\"a\" 'b'", "无引号，。", "“甲“乙””")) {
                val out = mutableListOf<String>()
                trackerRows(text, out)
                for (row in out) rec("s11_quote_tracker", "in=" + show(text) + " " + row)
            }
        }

        // s12 漏半边引号 / 闭符号跨层：CloseOnlyQuotes 弹栈分支
        run {
            for (text in listOf("“漏半边’后”", "「外『内』", "“a‘b”", "‘甲’“乙”", "“甲””", "「甲『乙』」")) {
                val out = mutableListOf<String>()
                trackerRows(text, out)
                for (row in out) rec("s12_quote_tracker_mismatch", "in=" + show(text) + " " + row)
            }
        }

        // s13 注入：有分配 / 空分配 两条分支的 tracker 推进必须一致
        run {
            val para = "“甲好。”他说。“乙来。”（旁白）“丙也来。”"
            val labels = mapOf(0 to "<<甲（男声）>>", 2 to "<<乙（女声）>>")
            val trackerA = CastMarkers.CastQuoteTracker()
            val inserted = mutableListOf<Pair<Int, Int>>()
            val outA: String = CastMarkers.injectParagraph(para, trackerA, labels) { index, length ->
                inserted.add(index to length)
            }
            rec(
                "s13_inject_paragraph",
                "in=" + show(para) + " out=" + show(outA) + " len=" + outA.length +
                    " fed=" + trackerA.fedCharacters +
                    " insert=" + show(inserted.joinToString(",") { it.first.toString() + "+" + it.second }),
            )
            val trackerB = CastMarkers.CastQuoteTracker()
            val outB: String = CastMarkers.injectParagraph(para, trackerB, mapOf())
            rec(
                "s13_inject_paragraph",
                "emptyLabels out=" + show(outB) + " fed=" + trackerB.fedCharacters +
                    " sameFed=" + (trackerA.fedCharacters == trackerB.fedCharacters),
            )
            val trackerC = CastMarkers.CastQuoteTracker()
            val outC: String = CastMarkers.injectParagraph("没有引号也没有标记。", trackerC, labels)
            rec("s13_inject_paragraph", "noQuotes out=" + show(outC) + " fed=" + trackerC.fedCharacters)
            val trackerD = CastMarkers.CastQuoteTracker()
            val outD: String = CastMarkers.injectParagraph("“仅第一句”", trackerD, mapOf(5 to "<<缺号>>"))
            rec("s13_inject_paragraph", "ordinalMiss out=" + show(outD) + " fed=" + trackerD.fedCharacters)
            val trackerE = CastMarkers.CastQuoteTracker()
            val outE: String = CastMarkers.injectParagraph(para, trackerE, mapOf(0 to CastMarkers.markerText("甲", "男声")!!))
            rec("s13_inject_paragraph", "markerTextLabel out=" + show(outE))
        }

        // s14 自定义符号：CastSyntax 构造 + 转发（含进字符类的正则元字符）
        run {
            val syntaxes = listOf(
                "parens" to CastSyntax("((", "))", "<", ">"),
                "brackets" to CastSyntax("[", "]", "{", "}"),
                "carets" to CastSyntax("^", "-", "<", ">"),
            )
            for (pair in syntaxes) {
                val syntax: CastSyntax = pair.second
                rec(
                    "s14_custom_syntax",
                    "kind=" + pair.first +
                        " ranges=" + rangeStr(syntax.markerRegex.findAll(syntax.markerText("甲", "池") ?: "").map { it.range.first to (it.range.last + 1) }.toList()) +
                        " markerText=" + show(syntax.markerText("甲", "池")) +
                        " labelOf=" + show(syntax.labelOf("甲", "池")) +
                        " validBracket=" + syntax.isValidName("(") +
                        " validPlain=" + syntax.isValidName("甲"),
                )
                rec(
                    "s14_custom_syntax",
                    "kind=" + pair.first +
                        " parse=[" + syntax.markerText("乙", "女声") + "] -> " +
                        show(syntax.parse(syntax.markerText("乙", "女声")!!)?.let { it.first + "/" + it.second }),
                )
            }
            val saved: CastSyntax = CastSyntaxHolder.current
            CastSyntaxHolder.current = CastSyntax("((", "))", "<", ">")
            rec(
                "s14_custom_syntax",
                "holderForward markerText=" + show(CastMarkers.markerText("甲", "池")) +
                    " labelOf=" + show(CastMarkers.labelOf("甲", "池")) +
                    " blank=" + show(CastMarkers.blank("a(甲<池>)b")) +
                    " strip=" + show(CastMarkers.strip("a(甲<池>)b")) +
                    " ranges=" + rangeStr(CastMarkers.markerRanges("a(甲<池>)b")),
            )
            CastSyntaxHolder.current = saved
            rec("s14_custom_syntax", "holderRestored=" + show(CastMarkers.blank("a<<甲>>b")))
        }

        // s15 Spoken.passThrough：不删标记，索引原样平移，越界夹紧
        run {
            val base0: CastMarkers.Spoken = CastMarkers.Spoken.passThrough("abc")
            val base5: CastMarkers.Spoken = CastMarkers.Spoken.passThrough("abc", 5)
            val sb = StringBuilder()
            for (index in -3..10) {
                sb.append(index).append("->").append(base0.storedOf(index)).append("/").append(base5.storedOf(index)).append(" ")
            }
            rec(
                "s15_passthrough",
                "text=" + show(base5.text) + " map(-3..10)=" + show(sb.toString().trim()),
            )
        }

        // s16 无标记文本：markers 为空的短路分支，storedOf 是「原样 + base」
        run {
            val text = "没有标记的普通段落。"
            for (base in listOf(0, 7)) {
                val spoken: CastMarkers.Spoken = CastMarkers.stripKeepingOffsets(text, base)
                val sb = StringBuilder()
                for (index in -3..text.length + 3) {
                    sb.append(index).append("->").append(spoken.storedOf(index)).append(" ")
                }
                rec(
                    "s16_no_marker",
                    "base=" + base + " text=" + show(spoken.text) +
                        " noMarkerSame=" + (spoken.text == text) +
                        " map=" + show(sb.toString().trim()),
                )
            }
        }

        // s17 emoji 名字（星面计数）：Java 正则量词按**码点**计，JS 无 u 标志时按 code unit 计。
        // 13 个 emoji = 26 code unit 但只有 13 码点，故 {1,24} 必须匹配（本切片第二处「不等价」根因）。
        run {
            val candidates = listOf(
                "e12" to EMOJI.repeat(12),
                "e13" to EMOJI.repeat(13),
                "e24" to EMOJI.repeat(24),
                "e25" to EMOJI.repeat(25),
            )
            for (pair in candidates) {
                val name: String = pair.second
                val found: List<CastMarkers.Match> = CastMarkers.findMarkers("<<" + name + ">>")
                val parsedEmoji: CastMarkers.Parsed? = CastMarkers.parse("<<" + name + ">>")
                rec(
                    "s17_emoji_name",
                    "kind=" + pair.first +
                        " units=" + name.length +
                        " codepoints=" + name.codePointCount(0, name.length) +
                        " find=[<<" + name + ">>] -> " + matchStr(found) +
                        " matchNameLen=" + (if (found.isEmpty()) -1 else found[0].name.length) +
                        " parse=" + (if (parsedEmoji == null) "<null>" else parsedEmoji.name.length.toString() + "/" + parsedEmoji.voicePoolLabel) +
                        " validName=" + CastMarkers.isValidName(name) +
                        " markerText=" + show(CastMarkers.markerText(name, "池")),
                )
            }
        }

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
        println(sb.toString())
    }
}
