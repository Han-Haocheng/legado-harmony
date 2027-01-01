import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import io.legado.app.data.entities.BaseSource
import io.legado.app.data.entities.BookContentProcess
import io.legado.app.data.entities.BookSource
import io.legado.app.data.entities.ReplaceRule
import io.legado.app.data.entities.RssSource
import io.legado.app.exception.NoStackTraceException
import io.legado.app.help.IntentData
import io.legado.app.help.ReplaceAnalyzer
import io.legado.app.help.book.BookContent
import io.legado.app.help.book.isChapterImageCacheComplete
import io.legado.app.help.config.TagColorGenerator
import io.legado.app.help.coroutine.ActivelyCancelException
import io.legado.app.help.source.getShareScope
import io.legado.app.help.source.getSourceType
import io.legado.app.help.update.AppUpdateEndpoint
import io.legado.app.help.update.UPDATE_MIRROR_PREFIX
import io.legado.app.help.update.githubManifestUrl
import io.legado.app.help.update.mirrorUrl
import io.legado.app.model.SharedJsScope
import kotlin.coroutines.EmptyCoroutineContext

/**
 * help 批 H1（8 文件）JVM golden harness —— 只产证据，不含被测逻辑。
 * 被测闭包：BookContent / ChapterImageCache / TagColorGenerator / ActivelyCancelException /
 * IntentData / ReplaceAnalyzer / BaseSourceExtensions / AppUpdateEndpoint（pin 2e2c63c 真身）。
 * 与 cases/help-h1-basics/src/scenarios.ts 逐场景逐行同构。
 */
private val scenarios = LinkedHashMap<String, MutableList<String>>()

private fun rec(scenario: String, row: String) {
    scenarios.getOrPut(scenario) { mutableListOf() }.add(row)
}

private fun esc(s: String): String {
    val out = StringBuilder()
    for (i in 0 until s.length) {
        val c = s[i]
        when {
            c == '\\' -> out.append("\\\\")
            c == '"' -> out.append("\\\"")
            c.code < 0x20 -> out.append(String.format("\\u%04x", c.code))
            else -> out.append(c)
        }
    }
    return out.toString()
}

private fun show(v: Any?): String = if (v == null) "null" else v.toString()

private fun hex8(value: Int): String = String.format("%08x", value)

private fun label(i: Int): String = "c" + (i + 1).toString().padStart(2, '0')

private fun summary(rule: ReplaceRule, includeId: Boolean): String {
    val parts = mutableListOf<String>()
    if (includeId) parts.add("id=" + rule.id)
    parts.add("name=[" + rule.name + "]")
    parts.add("group=" + (rule.group ?: "<null>"))
    parts.add("pattern=[" + rule.pattern + "]")
    parts.add("replacement=[" + rule.replacement + "]")
    parts.add("scope=" + (rule.scope ?: "<null>"))
    parts.add("scopeTitle=" + rule.scopeTitle)
    parts.add("scopeContent=" + rule.scopeContent)
    parts.add("excludeScope=" + (rule.excludeScope ?: "<null>"))
    parts.add("isEnabled=" + rule.isEnabled)
    parts.add("isRegex=" + rule.isRegex)
    parts.add("timeout=" + rule.timeoutMillisecond)
    parts.add("order=" + rule.order)
    return parts.joinToString(";")
}

private fun ruleOutcome(json: String, includeId: Boolean): String {
    return try {
        summary(ReplaceAnalyzer.jsonToReplaceRule(json).getOrThrow(), includeId)
    } catch (e: NoStackTraceException) {
        if (e.message == "格式不对") "FAIL_FORMAT" else "FAIL_OTHER"
    } catch (e: Throwable) {
        "FAIL_OTHER"
    }
}

private fun rulesOutcome(json: String, includeIds: Boolean): String {
    return try {
        val rules = ReplaceAnalyzer.jsonToReplaceRules(json).getOrThrow()
        if (rules.isEmpty()) {
            "count=0"
        } else {
            val parts = rules.mapIndexed { index, rule -> "r" + (index + 1) + ":" + summary(rule, includeIds) }
            "count=" + rules.size + ";" + parts.joinToString("|")
        }
    } catch (e: NoStackTraceException) {
        if (e.message == "格式不对") "FAIL_FORMAT" else "FAIL_OTHER"
    } catch (e: Throwable) {
        "FAIL_OTHER"
    }
}

fun main() {
    // ---------------- BookContent ----------------
    run {
        val a = BookContent(true, listOf("a", "b"), null)
        rec("bookContent", "c01 sameTitleRemoved=" + a.sameTitleRemoved + ";textList=" + a.textList.joinToString("|")
            + ";rules=" + (a.effectiveReplaceRules?.size ?: "null")
            + ";processes=" + a.effectiveContentProcesses.size
            + ";presentationNull=" + (a.presentation == null)
            + ";toString=" + a.toString().replace("\n", "\\n"))
        val b = BookContent(false, listOf("x"), listOf(ReplaceRule(), ReplaceRule()),
            listOf(BookContentProcess()), null)
        rec("bookContent", "c02 sameTitleRemoved=" + b.sameTitleRemoved + ";textList=" + b.textList.joinToString("|")
            + ";rules=" + (b.effectiveReplaceRules?.size ?: "null")
            + ";processes=" + b.effectiveContentProcesses.size
            + ";presentationNull=" + (b.presentation == null)
            + ";toString=" + b.toString().replace("\n", "\\n"))
        val c = BookContent(false, emptyList(), emptyList(), emptyList(), null)
        rec("bookContent", "c03 sameTitleRemoved=" + c.sameTitleRemoved + ";textList=" + c.textList.joinToString("|")
            + ";rules=" + (c.effectiveReplaceRules?.size ?: "null")
            + ";processes=" + c.effectiveContentProcesses.size
            + ";presentationNull=" + (c.presentation == null)
            + ";toString=" + c.toString().replace("\n", "\\n"))
        val d = BookContent(true, listOf("a", "", "b"), null)
        rec("bookContent", "c04 sameTitleRemoved=" + d.sameTitleRemoved + ";textList=" + d.textList.joinToString("|")
            + ";rules=" + (d.effectiveReplaceRules?.size ?: "null")
            + ";processes=" + d.effectiveContentProcesses.size
            + ";presentationNull=" + (d.presentation == null)
            + ";toString=" + d.toString().replace("\n", "\\n"))
    }

    // ---------------- ChapterImageCache ----------------
    run {
        val cases = listOf(0 to true, 0 to false, 1 to true, 1 to false, -1 to true, 2 to false)
        for ((index, pair) in cases.withIndex()) {
            val (failures, filesCached) = pair
            rec("chapterImageCache", label(index) + " " + failures + "," + filesCached + "="
                + isChapterImageCacheComplete(failures, filesCached))
        }
    }

    // ---------------- TagColorGenerator ----------------
    run {
        val bases = listOf("ffff5252", "ff6750a4", "ff000000", "ffffffff", "ff808080",
            "ff00ff00", "ff0000ff", "80123456", "ff123456")
        for ((index, hex) in bases.withIndex()) {
            val argb = hex.toLong(16).toInt()
            val color = Color(argb)
            val pairs = TagColorGenerator.generateTagColors(color)
            val parts = pairs.map { hex8(it.textColor) + "/" + hex8(it.bgColor) }
            rec("tagColor", label(index) + " base=" + hex + ";toArgb=" + hex8(color.toArgb())
                + ";pairs=" + parts.joinToString(","))
        }
    }

    // ---------------- ActivelyCancelException ----------------
    run {
        val e = ActivelyCancelException()
        val same = e.fillInStackTrace() === e
        rec("activelyCancel", "c01 name=" + e::class.simpleName + ";stackEmpty=" + e.stackTrace.isEmpty()
            + ";fillReturnsSelf=" + same + ";stackEmptyAfter=" + e.stackTrace.isEmpty())
        try {
            throw ActivelyCancelException()
        } catch (ex: ActivelyCancelException) {
            rec("activelyCancel", "c02 name=" + ex::class.simpleName + ";stackEmpty=" + ex.stackTrace.isEmpty())
        }
    }

    // ---------------- IntentData ----------------
    run {
        run {
            val p = IntentData.put("k1", "v1")
            val g1 = IntentData.get<String>("k1")
            val g2 = IntentData.get<String>("k1")
            rec("intentData", "c01 put=" + p + ";g1=" + show(g1) + ";g2=" + show(g2))
        }
        run {
            val p = IntentData.put("k2", null)
            val g = IntentData.get<String>("k2")
            rec("intentData", "c02 put=" + p + ";get=" + show(g))
        }
        run {
            IntentData.put("k3", 1)
            val p = IntentData.put("k3", 2)
            val g = IntentData.get<Int>("k3")
            rec("intentData", "c03 put=" + p + ";get=" + show(g))
        }
        rec("intentData", "c04 get=" + show(IntentData.get<String>(null)))
        run {
            val k = IntentData.put("auto")
            val numeric = k.isNotEmpty() && k.all { it.isDigit() }
            val g1 = IntentData.get<String>(k)
            val g2 = IntentData.get<String>(k)
            rec("intentData", "c05 numeric=" + numeric + ";g1=" + show(g1) + ";g2=" + show(g2))
        }
        run {
            val k = IntentData.put(null as Any?)
            val numeric = k.isNotEmpty() && k.all { it.isDigit() }
            val g = IntentData.get<String>(k)
            rec("intentData", "c06 numeric=" + numeric + ";get=" + show(g))
        }
        run {
            IntentData.put("b", true)
            IntentData.put("n", 42)
            val b = IntentData.get<Boolean>("b")
            val n = IntentData.get<Int>("n")
            rec("intentData", "c07 b=" + show(b) + ";n=" + show(n))
        }
    }

    // ---------------- ReplaceAnalyzer ----------------
    run {
        rec("jsonToReplaceRule", "c01 " + ruleOutcome(
            """{"id":7,"name":"n1","group":"g1","pattern":"abc","replacement":"xyz","scope":"title","scopeTitle":true,"scopeContent":false,"excludeScope":"ex","isEnabled":false,"isRegex":false,"timeoutMillisecond":1500,"order":3}""",
            true))
        rec("jsonToReplaceRule", "c02 " + ruleOutcome("""{"pattern":"abc"}""", false))
        rec("jsonToReplaceRule", "c03 " + ruleOutcome("""{"id":9,"pattern":""}""", true))
        rec("jsonToReplaceRule", "c04 " + ruleOutcome(
            """{"id":5,"regex":"\\d+","replaceSummary":"num","replacement":"#","isRegex":true,"useTo":"content","enable":true,"serialNumber":2}""",
            true))
        rec("jsonToReplaceRule", "c05 " + ruleOutcome(
            """{"regex":"abc","replaceSummary":"n","replacement":"r"}""", false))
        rec("jsonToReplaceRule", "c06 " + ruleOutcome("""{"id":5,"replaceSummary":"n"}""", true))
        rec("jsonToReplaceRule", "c07 " + ruleOutcome("{not json", true))
        rec("jsonToReplaceRule", "c08 " + ruleOutcome("", true))
        rec("jsonToReplaceRule", "c09 " + ruleOutcome("null", true))
        rec("jsonToReplaceRule", "c10 " + ruleOutcome("""[{"pattern":"a"}]""", true))

        rec("jsonToReplaceRules", "c01 " + rulesOutcome(
            """[{"id":1,"pattern":"a","isRegex":false,"name":"n1"},{"id":2,"pattern":"b","replacement":"B"}]""",
            true))
        rec("jsonToReplaceRules", "c02 " + rulesOutcome(
            """[{"id":1,"pattern":"a"},{"id":2,"pattern":"(unclosed"},{"id":3,"pattern":"x|"}]""", true))
        rec("jsonToReplaceRules", "c03 " + rulesOutcome("[]", true))
        rec("jsonToReplaceRules", "c04 " + rulesOutcome("""{"pattern":"a"}""", true))
        rec("jsonToReplaceRules", "c05 " + rulesOutcome(
            """[{"id":1,"regex":"a","isRegex":true,"enable":true}]""", true))
        rec("jsonToReplaceRules", "c06 " + rulesOutcome("""[{"id":1,"pattern":""}]""", true))
    }

    // ---------------- BaseSourceExtensions ----------------
    run {
        fun scopeCase(id: String, src: BaseSource, withLast: Boolean): String {
            val res = src.getShareScope(EmptyCoroutineContext)
            val last = SharedJsScope.calls.lastOrNull()
            val base = id + ":res=" + (if (res == null) "null" else "non-null")
            return if (withLast) base + ";last=[" + (last ?: "<null>") + "]" else base
        }
        rec("baseSourceExtensions", "c01 " + scopeCase("send(null)", BookSource(null), false))
        rec("baseSourceExtensions", "c02 " + scopeCase("send(empty)", BookSource(""), false))
        rec("baseSourceExtensions", "c03 " + scopeCase("send(blank)", BookSource("   "), false))
        rec("baseSourceExtensions", "c04 " + scopeCase("send(js1)", BookSource("var a=1"), true))
        rec("baseSourceExtensions", "c05 " + scopeCase("sendRss(js2)", RssSource("var b=2"), true))
        rec("baseSourceExtensions", "c06 getSourceType(book)=" + BookSource(null).getSourceType())
        rec("baseSourceExtensions", "c07 getSourceType(rss)=" + RssSource(null).getSourceType())
        val unknown = object : BaseSource {
            override val jsLib: String? = null
        }
        val typeText = try {
            unknown.getSourceType().toString()
        } catch (e: Throwable) {
            "ERROR"
        }
        rec("baseSourceExtensions", "c08 getSourceType(unknown)=" + typeText)
    }

    // ---------------- AppUpdateEndpoint ----------------
    run {
        rec("appUpdateEndpoint", "c01 auto=" + AppUpdateEndpoint.AUTO.manifestUrls("owner/repo", "stable").joinToString("|"))
        rec("appUpdateEndpoint", "c02 github=" + AppUpdateEndpoint.GITHUB.manifestUrls("owner/repo", "beta").joinToString("|"))
        rec("appUpdateEndpoint", "c03 mirror=" + AppUpdateEndpoint.MIRROR.manifestUrls("owner/repo", "stable").joinToString("|"))
        rec("appUpdateEndpoint", "c04 api=" + AppUpdateEndpoint.AUTO.usesGitHubApi + "," + AppUpdateEndpoint.GITHUB.usesGitHubApi
            + "," + AppUpdateEndpoint.MIRROR.usesGitHubApi)
        rec("appUpdateEndpoint", "c05 of=" + listOf(null, "auto", "github", "mirror", "bogus", "").joinToString(",") { AppUpdateEndpoint.of(it).value })
        val gh = githubManifestUrl("a/b", "beta")
        rec("appUpdateEndpoint", "c06 githubUrl=" + gh + ";mirror=" + mirrorUrl(gh) + ";idem=" + (mirrorUrl(mirrorUrl(gh)) == mirrorUrl(gh))
            + ";prefix=" + UPDATE_MIRROR_PREFIX)
        rec("appUpdateEndpoint", "c07 values=" + AppUpdateEndpoint.AUTO.value + "," + AppUpdateEndpoint.GITHUB.value + "," + AppUpdateEndpoint.MIRROR.value)
    }

    val out = StringBuilder("[")
    var firstScenario = true
    for ((name, rows) in scenarios) {
        if (!firstScenario) out.append(",")
        firstScenario = false
        out.append("{\"scenario\":\"").append(name).append("\",\"pages\":[")
        for ((index, row) in rows.withIndex()) {
            if (index > 0) out.append(",")
            out.append("{\"text\":\"").append(esc(row)).append("\"}")
        }
        out.append("]}")
    }
    out.append("]")
    println(out.toString())
}
