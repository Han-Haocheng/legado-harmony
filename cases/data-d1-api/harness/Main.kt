package io.legado.app.api

import io.legado.app.api.controller.BookSourceController
import io.legado.app.api.controller.ReplaceRuleController
import io.legado.app.api.controller.RssSourceController
import io.legado.app.data.appDb
import io.legado.app.data.entities.BookSource
import io.legado.app.data.entities.ReplaceRule
import io.legado.app.data.entities.RssSource
import io.legado.app.feature.reader.core.source.*
import io.legado.app.utils.GSON
import io.legado.app.utils.fromJsonArray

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

    private fun base(rd: ReturnData): String = "success=" + rd.isSuccess + "|error=" + rd.errorMsg

    private fun dataStr(rd: ReturnData): String = if (rd.data == null) "null" else rd.data.toString()

    private fun ruleBrief(r: ReplaceRule): String =
        "id=" + r.id + "|name=" + r.name + "|group=" + r.group + "|pattern=" + r.pattern +
            "|replacement=" + r.replacement + "|scope=" + r.scope + "|scopeTitle=" + r.scopeTitle +
            "|scopeContent=" + r.scopeContent + "|excludeScope=" + r.excludeScope +
            "|isEnabled=" + r.isEnabled + "|isRegex=" + r.isRegex +
            "|timeout=" + r.timeoutMillisecond + "|order=" + r.order

    private fun bookSourceBrief(s: BookSource): String =
        "url=" + s.bookSourceUrl + "|name=" + s.bookSourceName + "|order=" + s.customOrder

    private fun rssSourceBrief(s: RssSource): String =
        "url=" + s.sourceUrl + "|name=" + s.sourceName + "|order=" + s.customOrder

    private fun rowsBrief(): String = appDb.replaceRuleDao.rows.sortedBy { it.order }
        .joinToString(";") { ruleBrief(it) }

    private fun bookSourceRowsBrief(): String = appDb.bookSourceDao.rows.sortedBy { it.customOrder }
        .joinToString(";") { bookSourceBrief(it) }

    private fun rssSourceRowsBrief(): String = appDb.rssSourceDao.rows.sortedBy { it.customOrder }
        .joinToString(";") { rssSourceBrief(it) }

    @JvmStatic
    fun main(args: Array<String>) {
        // s01 ReturnData 默认值与链式 setter
        val d0 = ReturnData()
        rec("s01_return_data", "default|" + base(d0) + "|dataIsNull=" + (d0.data == null))
        val d1 = ReturnData()
        val d1Ret = d1.setErrorMsg("boom")
        rec("s01_return_data", "error|same=" + (d1Ret === d1) + "|" + base(d1) + "|dataIsNull=" + (d1.data == null))
        val d2 = ReturnData()
        val d2Ret = d2.setData("hello")
        rec("s01_return_data", "data|same=" + (d2Ret === d2) + "|" + base(d2) + "|data=" + dataStr(d2))
        val d3 = ReturnData()
        d3.setErrorMsg("bad")
        d3.setData(7L)
        rec("s01_return_data", "clearError|" + base(d3) + "|data=" + dataStr(d3))

        // s02 ReaderWebChapter.fromSource
        val blocks = listOf(
            ReaderChapterSourceBlock.Text("书名", 0, isTitle = true),
            ReaderChapterSourceBlock.Paragraph(listOf(
                ReaderChapterInlineSource.Text("你好 & <世界>"),
                ReaderChapterInlineSource.Image("https://x/a.png?a=1&b=2"),
            ), 0),
            ReaderChapterSourceBlock.Html("<b>粗</b>", 10),
            ReaderChapterSourceBlock.Text("普通", 20, isTitle = false),
            ReaderChapterSourceBlock.Paragraph(listOf(ReaderChapterInlineSource.Text("第二段  空格")), 30),
            ReaderChapterSourceBlock.Html("<i>x</i>", 36),
            ReaderChapterSourceBlock.Paragraph(listOf(
                ReaderChapterInlineSource.Text("  multiple   spaces & <tag>\nline"),
                ReaderChapterInlineSource.Image("q\"uote&<x>"),
            ), 40),
        )
        val paragraphs = listOf(
            ReaderSourceParagraph(0, 0, 10),
            ReaderSourceParagraph(1, 10, 20),
            ReaderSourceParagraph(2, 30, 35),
            ReaderSourceParagraph(3, 40, 40),
            ReaderSourceParagraph(4, 45, 50),
        )
        val source = ReaderChapterSource(3, "章节标题", blocks, 123, "", paragraphs, emptyMap())
        val web = ReaderWebChapter.fromSource(source)
        rec("s02_reader_web_chapter", "meta|title=" + web.title + "|count=" + web.characterCount + "|n=" + web.paragraphs.size)
        web.paragraphs.forEachIndexed { i, p ->
            rec("s02_reader_web_chapter", "p" + i + "|start=" + p.start + "|end=" + p.endExclusive + "|html=" + p.html)
        }

        // s03 ReplaceRuleController
        appDb.resetAll()
        appDb.replaceRuleDao.rows.add(ReplaceRule(id = 1, name = "r1", pattern = "a", replacement = "b", order = 5))
        appDb.replaceRuleDao.rows.add(ReplaceRule(id = 2, name = "r2", pattern = "c", replacement = "d", order = 7))
        val all = ReplaceRuleController.allRules
        val parsedRules = GSON.fromJsonArray<ReplaceRule>(all.data as String).getOrThrow()
        rec("s03_replace_rule", "allRules|" + base(all) + "|rules=" + parsedRules.joinToString(";") { ruleBrief(it) })
        val saveNull = ReplaceRuleController.saveRule(null)
        rec("s03_replace_rule", "saveNull|" + base(saveNull) + "|dataIsNull=" + (saveNull.data == null))
        val saveBad = ReplaceRuleController.saveRule("not-json")
        rec("s03_replace_rule", "saveBadJson|" + base(saveBad))
        val saveArray = ReplaceRuleController.saveRule("[]")
        rec("s03_replace_rule", "saveArray|" + base(saveArray))
        val saveAuto = ReplaceRuleController.saveRule("{\"id\":10,\"name\":\"auto\",\"pattern\":\"p\",\"replacement\":\"r\",\"isRegex\":false}")
        rec("s03_replace_rule", "saveAutoOrder|" + base(saveAuto) + "|rule=" + ruleBrief(saveAuto.data as ReplaceRule) + "|rows=" + rowsBrief())
        val saveExplicit = ReplaceRuleController.saveRule("{\"id\":11,\"name\":\"explicit\",\"pattern\":\"p2\",\"replacement\":\"r2\",\"order\":3}")
        rec("s03_replace_rule", "saveExplicitOrder|" + base(saveExplicit) + "|rule=" + ruleBrief(saveExplicit.data as ReplaceRule) + "|rows=" + rowsBrief())
        val delNull = ReplaceRuleController.delete(null)
        rec("s03_replace_rule", "deleteNull|" + base(delNull))
        val delOne = ReplaceRuleController.delete("{\"id\":1}")
        rec("s03_replace_rule", "deleteOne|" + base(delOne) + "|rule=" + ruleBrief(delOne.data as ReplaceRule) + "|rows=" + rowsBrief())
        val testNull = ReplaceRuleController.testRule(null)
        rec("s03_replace_rule", "testNull|" + base(testNull))
        val testBad = ReplaceRuleController.testRule("oops")
        rec("s03_replace_rule", "testBadJson|" + base(testBad))
        val testNoRule = ReplaceRuleController.testRule("{\"text\":\"abc\"}")
        rec("s03_replace_rule", "testNoRule|" + base(testNoRule))
        val testLiteral = ReplaceRuleController.testRule("{\"rule\":{\"pattern\":\"abc\",\"replacement\":\"X\",\"isRegex\":false},\"text\":\"abcabc-abc\"}")
        rec("s03_replace_rule", "testLiteral|" + base(testLiteral) + "|data=" + dataStr(testLiteral))
        val testRegex = ReplaceRuleController.testRule("{\"rule\":{\"pattern\":\"(a)(b)\",\"replacement\":\"\$2\$1\",\"isRegex\":true},\"text\":\"ab ab\"}")
        rec("s03_replace_rule", "testRegex|" + base(testRegex) + "|data=" + dataStr(testRegex))
        val testRuleString = ReplaceRuleController.testRule("{\"rule\":\"{\\\"pattern\\\":\\\"x\\\",\\\"replacement\\\":\\\"Y\\\",\\\"isRegex\\\":false}\",\"text\":\"xx\"}")
        rec("s03_replace_rule", "testRuleString|" + base(testRuleString) + "|data=" + dataStr(testRuleString))
        val testInvalid = ReplaceRuleController.testRule("{\"rule\":{\"pattern\":\"(\",\"replacement\":\"R\",\"isRegex\":true},\"text\":\"abc\"}")
        val invalidData = testInvalid.data as String
        rec("s03_replace_rule", "testInvalidRegex|" + base(testInvalid) + "|dataIsString=" + (testInvalid.data is String) + "|dataNonEmpty=" + invalidData.isNotEmpty())

        // s04 BookSourceController
        appDb.resetAll()
        val bsEmpty = BookSourceController.sources
        rec("s04_book_source", "sourcesEmpty|" + base(bsEmpty) + "|dataIsNull=" + (bsEmpty.data == null))
        appDb.bookSourceDao.rows.add(BookSource(bookSourceUrl = "u1", bookSourceName = "源一", customOrder = 2))
        appDb.bookSourceDao.rows.add(BookSource(bookSourceUrl = "u2", bookSourceName = "源二", customOrder = 1))
        val bsList = BookSourceController.sources
        val bsListData = bsList.data as List<*>
        rec("s04_book_source", "sources|" + base(bsList) + "|n=" + bsListData.size + "|items=" + bsListData.joinToString(";") { bookSourceBrief(it as BookSource) })
        val bsSaveNull = BookSourceController.saveSource(null)
        rec("s04_book_source", "saveNull|" + base(bsSaveNull))
        val bsSaveBad = BookSourceController.saveSource("{")
        rec("s04_book_source", "saveBadJson|" + base(bsSaveBad))
        val bsSaveArray = BookSourceController.saveSource("[]")
        rec("s04_book_source", "saveArray|" + base(bsSaveArray))
        val bsSaveMissing = BookSourceController.saveSource("{\"bookSourceUrl\":\"u3\"}")
        rec("s04_book_source", "saveMissingName|" + base(bsSaveMissing))
        val bsSaveOk = BookSourceController.saveSource("{\"bookSourceUrl\":\"u3\",\"bookSourceName\":\"源三\",\"customOrder\":3}")
        rec("s04_book_source", "saveOk|" + base(bsSaveOk) + "|dataIsString=" + (bsSaveOk.data is String) + "|data=" + dataStr(bsSaveOk) + "|rows=" + bookSourceRowsBrief())
        val bsSaveSourcesNull = BookSourceController.saveSources(null)
        rec("s04_book_source", "saveSourcesNull|" + base(bsSaveSourcesNull))
        val bsSaveSourcesBad = BookSourceController.saveSources("nope")
        rec("s04_book_source", "saveSourcesBadJson|" + base(bsSaveSourcesBad))
        val bsSaveSourcesEmpty = BookSourceController.saveSources("[]")
        rec("s04_book_source", "saveSourcesEmpty|" + base(bsSaveSourcesEmpty))
        val bsSaveSourcesMixed = BookSourceController.saveSources("[{\"bookSourceUrl\":\"u4\",\"bookSourceName\":\"源四\",\"customOrder\":4},{\"bookSourceUrl\":\"u5\",\"bookSourceName\":\"  \",\"customOrder\":5},{\"bookSourceUrl\":\"\",\"bookSourceName\":\"源六\"},null]")
        val bsMixedData = bsSaveSourcesMixed.data as List<*>
        rec("s04_book_source", "saveSourcesMixed|" + base(bsSaveSourcesMixed) + "|ok=" + bsMixedData.joinToString(";") { bookSourceBrief(it as BookSource) } + "|rows=" + bookSourceRowsBrief())
        val bsGetEmpty = BookSourceController.getSource(emptyMap())
        rec("s04_book_source", "getSourceEmptyUrl|" + base(bsGetEmpty))
        val bsGetMissing = BookSourceController.getSource(mapOf("url" to listOf("missing")))
        rec("s04_book_source", "getSourceMissing|" + base(bsGetMissing))
        val bsGetFound = BookSourceController.getSource(mapOf("url" to listOf("u1")))
        rec("s04_book_source", "getSourceFound|" + base(bsGetFound) + "|data=" + bookSourceBrief(bsGetFound.data as BookSource))
        val bsDeleteNull = BookSourceController.deleteSources(null)
        rec("s04_book_source", "deleteNull|" + base(bsDeleteNull) + "|dataIsNull=" + (bsDeleteNull.data == null))
        val bsDeleteBad = BookSourceController.deleteSources("not-json")
        rec("s04_book_source", "deleteBadJson|success=" + bsDeleteBad.isSuccess + "|hasError=" + bsDeleteBad.errorMsg.isNotEmpty())
        val bsDeleteOk = BookSourceController.deleteSources("[{\"bookSourceUrl\":\"u1\"},{\"bookSourceUrl\":\"u2\"}]")
        rec("s04_book_source", "deleteOk|" + base(bsDeleteOk) + "|data=" + dataStr(bsDeleteOk) + "|rows=" + bookSourceRowsBrief() + "|cacheDeleted=" + appDb.cacheDao.deletedKeys.joinToString(",") + "|clearCount=" + appDb.cacheDao.clearCount)

        // s05 RssSourceController
        appDb.resetAll()
        val rssEmpty = RssSourceController.sources
        rec("s05_rss_source", "sourcesEmpty|" + base(rssEmpty) + "|dataIsNull=" + (rssEmpty.data == null))
        appDb.rssSourceDao.rows.add(RssSource(sourceUrl = "r1", sourceName = "RSS一", customOrder = 2))
        appDb.rssSourceDao.rows.add(RssSource(sourceUrl = "r2", sourceName = "RSS二", customOrder = 1))
        val rssList = RssSourceController.sources
        val rssListData = rssList.data as List<*>
        rec("s05_rss_source", "sources|" + base(rssList) + "|n=" + rssListData.size + "|items=" + rssListData.joinToString(";") { rssSourceBrief(it as RssSource) })
        val rssSaveNull = RssSourceController.saveSource(null)
        rec("s05_rss_source", "saveNull|" + base(rssSaveNull))
        val rssSaveBad = RssSourceController.saveSource("not-json")
        rec("s05_rss_source", "saveBadJson|success=" + rssSaveBad.isSuccess + "|prefix=" + rssSaveBad.errorMsg.startsWith("转换源失败"))
        val rssSaveArray = RssSourceController.saveSource("[]")
        rec("s05_rss_source", "saveArray|success=" + rssSaveArray.isSuccess + "|prefix=" + rssSaveArray.errorMsg.startsWith("转换源失败"))
        val rssSaveMissing = RssSourceController.saveSource("{\"sourceUrl\":\"r3\"}")
        rec("s05_rss_source", "saveMissingName|" + base(rssSaveMissing))
        val rssSaveOk = RssSourceController.saveSource("{\"sourceUrl\":\"r3\",\"sourceName\":\"RSS三\",\"customOrder\":3}")
        rec("s05_rss_source", "saveOk|" + base(rssSaveOk) + "|dataIsString=" + (rssSaveOk.data is String) + "|data=" + dataStr(rssSaveOk) + "|rows=" + rssSourceRowsBrief())
        val rssSaveSourcesNull = RssSourceController.saveSources(null)
        rec("s05_rss_source", "saveSourcesNull|" + base(rssSaveSourcesNull))
        val rssSaveSourcesBad = RssSourceController.saveSources("x")
        rec("s05_rss_source", "saveSourcesBadJson|" + base(rssSaveSourcesBad))
        val rssSaveSourcesEmpty = RssSourceController.saveSources("[]")
        rec("s05_rss_source", "saveSourcesEmpty|" + base(rssSaveSourcesEmpty))
        val rssSaveSourcesObject = RssSourceController.saveSources("{}")
        rec("s05_rss_source", "saveSourcesObject|" + base(rssSaveSourcesObject))
        val rssSaveSourcesMixed = RssSourceController.saveSources("[{\"sourceUrl\":\"r4\",\"sourceName\":\"RSS四\",\"customOrder\":4},{\"sourceUrl\":\"r5\",\"sourceName\":\"  \",\"customOrder\":5},null,{\"sourceUrl\":\"r6\",\"sourceName\":\"RSS六\",\"customOrder\":0}]")
        val rssMixedData = rssSaveSourcesMixed.data as List<*>
        rec("s05_rss_source", "saveSourcesMixed|" + base(rssSaveSourcesMixed) + "|ok=" + rssMixedData.joinToString(";") { rssSourceBrief(it as RssSource) } + "|rows=" + rssSourceRowsBrief())
        val rssGetEmpty = RssSourceController.getSource(emptyMap())
        rec("s05_rss_source", "getSourceEmptyUrl|" + base(rssGetEmpty))
        val rssGetMissing = RssSourceController.getSource(mapOf("url" to listOf("missing")))
        rec("s05_rss_source", "getSourceMissing|" + base(rssGetMissing))
        val rssGetFound = RssSourceController.getSource(mapOf("url" to listOf("r1")))
        rec("s05_rss_source", "getSourceFound|" + base(rssGetFound) + "|data=" + rssSourceBrief(rssGetFound.data as RssSource))
        val rssDeleteNull = RssSourceController.deleteSources(null)
        rec("s05_rss_source", "deleteNull|" + base(rssDeleteNull) + "|dataIsNull=" + (rssDeleteNull.data == null))
        val rssDeleteBad = RssSourceController.deleteSources("nope")
        rec("s05_rss_source", "deleteBadJson|" + base(rssDeleteBad))
        val rssDeleteOk = RssSourceController.deleteSources("[{\"sourceUrl\":\"r1\"},{\"sourceUrl\":\"r2\"}]")
        rec("s05_rss_source", "deleteOk|" + base(rssDeleteOk) + "|data=" + dataStr(rssDeleteOk) + "|rows=" + rssSourceRowsBrief() + "|cacheDeleted=" + appDb.cacheDao.deletedKeys.joinToString(",") + "|clearCount=" + appDb.cacheDao.clearCount)

        print(render())
    }
}
