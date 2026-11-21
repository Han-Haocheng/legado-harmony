import com.google.gson.GsonBuilder
import com.google.gson.JsonArray
import com.google.gson.JsonObject
import com.google.gson.JsonParser
import io.legado.app.data.entities.RssArticle
import io.legado.app.data.entities.RssSource
import io.legado.app.model.analyzeRule.RuleData
import io.legado.app.model.rss.RssParserByRule
import io.legado.app.model.rss.RssParserDefault
import java.io.File

/**
 * Golden harness：只读 fixtures（真实 RSS / HTML / JSON 快照 + scenarios.json），不联网。
 * 输出 JSON: [{ scenario, pages: [ { text } ] }]（与 cli/verify-fidelity.ts 默认形状一致）。
 *
 * 页面口径（每条文章一页，page0 是汇总行）：
 *   page0:  count=N|nextUrl=<...>|error=<ClassName>（error 只在抛错时出现）
 *   page i: i=<index>|title=..|pubDate=..|desc=..|image=..|link=..|sort=..|origin=..|variable=..
 * 所有字段值按 esc() 转义（\ | \n \r \t），保证一行一页。
 */

private val gson = GsonBuilder().disableHtmlEscaping().create()

private fun esc(s: String?): String {
    if (s == null) return "null"
    val sb = StringBuilder()
    for (c in s) {
        when (c) {
            '\\' -> sb.append("\\\\")
            '|' -> sb.append("\\|")
            '\n' -> sb.append("\\n")
            '\r' -> sb.append("\\r")
            '\t' -> sb.append("\\t")
            else -> sb.append(c)
        }
    }
    return sb.toString()
}

private fun str(o: JsonObject, key: String): String? {
    val v = o.get(key)
    if (v == null || v.isJsonNull) return null
    return v.asString
}

private fun renderArticle(index: Int, a: RssArticle): String {
    return "i=" + index +
        "|title=" + esc(a.title) +
        "|pubDate=" + esc(a.pubDate) +
        "|desc=" + esc(a.description) +
        "|image=" + esc(a.image) +
        "|link=" + esc(a.link) +
        "|sort=" + esc(a.sort) +
        "|origin=" + esc(a.origin) +
        "|variable=" + esc(a.variable)
}

private fun pagesOf(list: List<RssArticle>, nextUrl: String?, error: String?): JsonArray {
    val pages = JsonArray()
    val head = JsonObject()
    val headText = "count=" + list.size +
        "|nextUrl=" + esc(nextUrl) +
        (if (error == null) "" else "|error=" + esc(error))
    head.addProperty("text", headText)
    pages.add(head)
    for ((index, article) in list.withIndex()) {
        val page = JsonObject()
        page.addProperty("text", renderArticle(index, article))
        pages.add(page)
    }
    return pages
}

fun main(args: Array<String>) {
    val fixtures = File(args[0])
    val scenarioFile = File(fixtures, "scenarios.json")
    val scenarios = JsonParser.parseString(scenarioFile.readText(Charsets.UTF_8)).asJsonArray
    val out = JsonArray()
    for (element in scenarios) {
        val o = element.asJsonObject
        val id = str(o, "id") ?: "unnamed"
        val kind = str(o, "kind") ?: "rule"
        val fileName = str(o, "file") ?: ""
        val body = File(fixtures, fileName).readText(Charsets.UTF_8)
        val source = RssSource()
        source.sourceUrl = str(o, "sourceUrl") ?: ""
        source.sourceName = str(o, "sourceName") ?: source.sourceUrl
        source.ruleArticles = str(o, "ruleArticles")
        source.ruleNextPage = str(o, "ruleNextPage")
        source.ruleTitle = str(o, "ruleTitle")
        source.rulePubDate = str(o, "rulePubDate")
        source.ruleDescription = str(o, "ruleDescription")
        source.ruleImage = str(o, "ruleImage")
        source.ruleLink = str(o, "ruleLink")
        source.sortUrl = str(o, "sortUrl")
        val sortName = str(o, "sortName") ?: "默认"
        val sortUrl = str(o, "sortUrl") ?: source.sourceUrl
        val redirectUrl = str(o, "redirectUrl") ?: sortUrl

        var list: List<RssArticle> = emptyList()
        var nextUrl: String? = null
        var error: String? = null
        try {
            if (kind == "default") {
                val pair = RssParserDefault.parseXML(sortName, body, source.sourceUrl)
                list = pair.first
                nextUrl = pair.second
            } else {
                val pair = RssParserByRule.parseXML(
                    sortName, sortUrl, redirectUrl, body, source, RuleData()
                )
                list = pair.first
                nextUrl = pair.second
            }
        } catch (e: Throwable) {
            error = e.javaClass.simpleName
        }
        val scenario = JsonObject()
        scenario.addProperty("scenario", id)
        scenario.add("pages", pagesOf(list, nextUrl, error))
        out.add(scenario)
    }
    println(gson.toJson(out))
}
