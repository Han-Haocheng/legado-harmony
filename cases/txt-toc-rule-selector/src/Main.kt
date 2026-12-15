package io.legado.app.model.localBook

import com.google.gson.Gson
import com.google.gson.GsonBuilder
import io.legado.app.data.entities.TxtTocRule
import io.legado.app.data.entities.rule.TocRule
import java.io.File
import java.security.MessageDigest
import java.util.Locale

/**
 * golden harness（必须落在 --src 内）。
 *
 * 只读 argv[0] / TXT_TOC_RULE_JSON 指向的上游资产副本，输出稳定 JSON
 * （无时间戳 / 随机数 / 绝对路径）；两次运行必须逐字节相同。
 *
 * 页文本格式与 cases/txt-toc-rule-selector/src/scenarios.ts **逐字节一致**；
 * 场景表、判据与证据边界见 cases/txt-toc-rule-selector/README.md。
 */
object Main {

    /** 上游 GsonExtensions.kt:42-51 的 GSON（注册了 TocRule.jsonDeserializer）；本 case 只用它跑 TocRule.parse。 */
    private val GSON: Gson = GsonBuilder()
        .registerTypeAdapter(TocRule::class.java, TocRule.jsonDeserializer)
        .create()

    /** 只用于把 primitive 分支的内层 JSON 文本构造成 JSON 字符串字面量（关掉 Gson 默认的 HTML 转义） */
    private val JSON_TEXT: Gson = GsonBuilder().disableHtmlEscaping().create()

    private const val RULE_CH = "^第[零一二三四五六七八九十百千万0-9]+[章节回卷集部篇].*$"
    private const val RULE_LOOSE = "^第.章.*$"
    private const val RULE_INVALID = "第["
    private const val RULE_EMPTY = ""

    private fun rule(name: String, serial: Int, pattern: String): TxtTocRule =
        TxtTocRule(
            id = serial.toLong(), name = name, chapterRule = pattern,
            serialNumber = serial, enable = true,
        )

    /** 章节样样本：n 章，每章后跟 1500 字正文（相邻命中间隔 > countChapterLikeMatches 默认 minGap=1000） */
    private fun chapterSample(n: Int): String {
        val sb = StringBuilder()
        for (i in 1..n) {
            sb.append("第").append(i).append("章 标题").append(i).append('\n')
            repeat(1500) { sb.append('正') }
            sb.append('\n')
        }
        return sb.toString()
    }

    /** s03 的边界样本：单字符模式 'X'，两次命中起点之间隔 k 个字符 */
    private fun gapSample(k: Int): String = "X" + "a".repeat(k) + "X"

    private fun esc(s: String?): String {
        if (s == null) return "null"
        val sb = StringBuilder("\"")
        for (c in s) {
            when (c) {
                '\\' -> sb.append("\\\\")
                '"' -> sb.append("\\\"")
                '\n' -> sb.append("\\n")
                '\r' -> sb.append("\\r")
                '\t' -> sb.append("\\t")
                else -> if (c < ' ') sb.append("\\u%04x".format(c.code)) else sb.append(c)
            }
        }
        return sb.append("\"").toString()
    }

    private fun sha256(s: String): String {
        val d = MessageDigest.getInstance("SHA-256").digest(s.toByteArray(Charsets.UTF_8))
        val sb = StringBuilder()
        for (b in d) sb.append("%02x".format(b.toInt() and 0xFF))
        return sb.toString()
    }

    private fun selPage(best: TxtTocRule?, invalid: List<String>): String =
        "sel|best=" + (best?.name ?: "null") + "|serial=" + (best?.serialNumber ?: -1) +
            "|invalid=" + invalid.joinToString(",")

    private fun parsePage(rule: TocRule?): String {
        if (rule == null) return "parse|null"
        val values = listOf(
            rule.preUpdateJs, rule.chapterList, rule.chapterName, rule.chapterUrl, rule.formatJs,
            rule.isVolume, rule.isVip, rule.isPay, rule.updateTime, rule.nextTocUrl,
        )
        var nonNull = 0
        for (v in values) if (v != null) nonNull++
        return "parse|nonNull=" + nonNull +
            "|preUpdateJs=" + esc(rule.preUpdateJs) +
            "|chapterList=" + esc(rule.chapterList) +
            "|chapterName=" + esc(rule.chapterName) +
            "|chapterUrl=" + esc(rule.chapterUrl) +
            "|formatJs=" + esc(rule.formatJs) +
            "|isVolume=" + esc(rule.isVolume) +
            "|isVip=" + esc(rule.isVip) +
            "|isPay=" + esc(rule.isPay) +
            "|updateTime=" + esc(rule.updateTime) +
            "|nextTocUrl=" + esc(rule.nextTocUrl)
    }

    /** 上游 GSON.fromJsonObject<TocRule>(json).getOrNull()（GsonExtensions.kt:61-68；json==null 抛 JsonSyntaxException） */
    private fun parseToc(text: String?): TocRule? = try {
        if (text == null) throw IllegalArgumentException("解析字符串为空")
        GSON.fromJson(text, TocRule::class.java) as TocRule?
    } catch (e: Exception) {
        null
    }

    @JvmStatic
    fun main(args: Array<String>) {
        Locale.setDefault(Locale.ROOT)
        val out = StringBuilder("[")
        var first = true

        fun emit(name: String, pages: List<String>) {
            if (!first) out.append(',')
            first = false
            out.append("{\"scenario\":").append(esc(name)).append(",\"pages\":[")
            pages.forEachIndexed { i, p ->
                if (i > 0) out.append(',')
                out.append("{\"text\":").append(esc(p)).append('}')
            }
            out.append("]}")
        }

        val ch1 = rule("ch1", 1, RULE_CH)
        val ch2 = rule("ch2", 2, RULE_CH)
        val loose1 = rule("loose1", 1, RULE_LOOSE)
        val loose2 = rule("loose2", 2, RULE_LOOSE)
        val invalid1 = rule("invalid1", 1, RULE_INVALID)
        val invalid2 = rule("invalid2", 2, RULE_INVALID)
        val empty1 = rule("empty1", 1, RULE_EMPTY)

        val sample3 = chapterSample(3)

        // s01 同分低序号胜：命中数相同 → 序号小者胜（与 pattern 宽窄无关，两种排列都验）
        val bestA = selectTxtTocRule(listOf(ch1, loose2), sample3)
        val bestB = selectTxtTocRule(listOf(loose1, ch2), sample3)
        emit(
            "s01_same_score_low_serial_wins",
            listOf(selPage(bestA, emptyList()), selPage(bestB, emptyList()))
        )

        // s02 无效正则跳过：onInvalidPattern 记账；全非法则无规则
        val invalidSeen = mutableListOf<String>()
        val bestC = selectTxtTocRule(listOf(invalid1, ch2), sample3) { r, _ -> invalidSeen.add(r.name) }
        val invalidOnly = mutableListOf<String>()
        val bestD = selectTxtTocRule(listOf(invalid1, invalid2), sample3) { r, _ -> invalidOnly.add(r.name) }
        emit(
            "s02_invalid_pattern_skipped",
            listOf(selPage(bestC, invalidSeen), selPage(bestD, invalidOnly))
        )

        // s03 minGap 边界：间隔严格大于 minGap 才计数（k 为两次命中起点间距）
        val patternX = Regex("X", RegexOption.MULTILINE)
        emit(
            "s03_min_gap_boundary",
            listOf(
                "gap|k=5|minGap=5|num=" + countChapterLikeMatches(patternX, gapSample(5), 5),
                "gap|k=6|minGap=5|num=" + countChapterLikeMatches(patternX, gapSample(6), 5),
                "gap|k=5|minGap=4|num=" + countChapterLikeMatches(patternX, gapSample(5), 4)
            )
        )

        // s04 空正则：空匹配不构成章节（m.value.isEmpty() 跳过），单条空规则 → 无规则
        val patternEmpty = Regex(RULE_EMPTY, RegexOption.MULTILINE)
        val numEmpty = countChapterLikeMatches(patternEmpty, sample3)
        val bestOnly = selectTxtTocRule(listOf(empty1), sample3)
        val bestPair = selectTxtTocRule(listOf(empty1, ch2), sample3)
        emit(
            "s04_empty_pattern",
            listOf(
                "empty|num=" + numEmpty + "|best=" + (bestOnly?.name ?: "null") +
                    "|serial=" + (bestOnly?.serialNumber ?: -1),
                "empty|num=" + numEmpty + "|best=" + (bestPair?.name ?: "null") +
                    "|serial=" + (bestPair?.serialNumber ?: -1)
            )
        )

        // s05 内置 27 条：上游 assets/defaultData/txtTocRule.json 经 Gson 逐条解析（含 @SerializedName(alternate=["rule"])）
        val jsonPath = args.getOrNull(0) ?: System.getenv("TXT_TOC_RULE_JSON")
        require(!jsonPath.isNullOrEmpty()) { "需要 txtTocRule.json 路径：argv[0] 或 TXT_TOC_RULE_JSON" }
        val rules: List<TxtTocRule> =
            Gson().fromJson(File(jsonPath).readText(Charsets.UTF_8), Array<TxtTocRule>::class.java).toList()
        val rulePages = mutableListOf<String>()
        rules.forEachIndexed { i, r ->
            rulePages.add(
                "toc|i=" + i + "|id=" + r.id + "|name=" + esc(r.name) +
                    "|chSha=" + sha256(r.chapterRule) + "|serial=" + r.serialNumber + "|enable=" + r.enable
            )
        }
        rulePages.add(
            "toc|count=" + rules.size +
                "|namesSha=" + sha256(rules.joinToString("\n") { it.name }) +
                "|chsSha=" + sha256(rules.joinToString("\n") { it.chapterRule })
        )
        emit("s05_default_toc_rules_27", rulePages)

        // s06 object 景：JsonObject → GSON.fromJson(json, TocRule)
        emit(
            "s06_parse_object",
            listOf(parsePage(parseToc("{\"chapterName\":\"c1\",\"chapterUrl\":\"u1\",\"nextTocUrl\":\"n1\"}")))
        )

        // s07 primitive 景：JsonPrimitive(String) → INITIAL_GSON.fromJson(json.asString, TocRule)（内容本身是 JSON）
        emit(
            "s07_parse_primitive",
            listOf(parsePage(parseToc(JSON_TEXT.toJson("{\"chapterName\":\"c2\",\"isVip\":\"vip\"}"))))
        )

        // s08 null 景：json == null 与 JsonNull 都走 else → null
        emit(
            "s08_parse_null",
            listOf(parsePage(parseToc(null)), parsePage(parseToc("null")))
        )

        out.append(']')
        print(out.toString())
    }
}
