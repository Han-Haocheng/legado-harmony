package io.legado.app.help.source

import io.legado.app.constant.SourceType
import io.legado.app.data.AppDatabase
import io.legado.app.data.AppDbHolder
import io.legado.app.data.BookSourceDao
import io.legado.app.data.CacheDao
import io.legado.app.data.RssArticleDao
import io.legado.app.data.RssSourceDao
import io.legado.app.data.TxStub
import io.legado.app.data.entities.BookSource
import io.legado.app.data.entities.BookSourcePart
import io.legado.app.data.entities.RssSource
import io.legado.app.domain.gateway.OtherSettings
import io.legado.app.domain.gateway.OtherSettingsGateway
import io.legado.app.exception.NoStackTraceException
import io.legado.app.help.AppCacheManager
import io.legado.app.help.CacheManager
import io.legado.app.help.IntentData
import io.legado.app.help.config.SourceConfig
import io.legado.app.help.coroutine.Coroutine
import io.legado.app.model.AudioPlay
import io.legado.app.model.ReadBook
import org.koin.core.context.GlobalContext
import splitties.init.appCtx
import kotlin.coroutines.Continuation
import kotlin.coroutines.EmptyCoroutineContext
import kotlin.coroutines.startCoroutine

/**
 * 闭包内 harness：驱动 SourceHelp + SourceVerificationHelp（object 单例）跑确定性场景。
 * 边界替身：appDb（同步 DAO + runInTransaction）/ AppCacheManager / SourceConfig / Coroutine.async（同步）/
 * ReadBook·AudioPlay / splitties appCtx（assets、toast、startActivity 记录）/ Koin（OtherSettingsGateway）/
 * CacheManager 内存 / IntentData / LockSupport 等由 manual-extractions.json 内联注入。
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

    private fun <T> runBlockingStub(block: suspend () -> T): T {
        var holder: Result<T>? = null
        block.startCoroutine(Continuation<T>(EmptyCoroutineContext) { holder = it })
        val got = holder ?: error("harness: suspend 块未同步完成")
        return got.getOrThrow()
    }

    private fun mkBook(url: String, name: String): BookSource {
        val b = BookSource()
        b.bookSourceUrl = url
        b.bookSourceName = name
        return b
    }

    private fun mkRss(url: String, name: String): RssSource {
        val r = RssSource()
        r.sourceUrl = url
        r.sourceName = name
        return r
    }

    private fun b64(s: String): String = java.util.Base64.getEncoder().encodeToString(s.toByteArray(Charsets.UTF_8))

    private class FakeBookSourceDao : BookSourceDao {
        val deleted = mutableListOf<String>()
        val enabled = mutableListOf<String>()
        val inserted = mutableListOf<String>()
        val upOrder = mutableListOf<String>()
        var maxOrderValue = 0
        var minOrderValue = 0
        var duplicateValue = false
        var parts: List<BookSourcePart> = emptyList()
        var sources: Map<String, BookSource> = emptyMap()
        override fun getBookSource(key: String): BookSource? = sources[key]
        override fun insert(vararg bookSource: BookSource) { for (b in bookSource) inserted.add(b.bookSourceUrl) }
        override fun delete(key: String) { deleted.add(key) }
        override fun enable(bookSourceUrl: String, enable: Boolean) { enabled.add(bookSourceUrl + ":" + enable) }
        override val minOrder: Int get() = minOrderValue
        override val maxOrder: Int get() = maxOrderValue
        override val hasDuplicateOrder: Boolean get() = duplicateValue
        override val allPart: List<BookSourcePart> get() = parts
        override fun upOrder(bookSources: List<BookSourcePart>) {
            for (p in bookSources) upOrder.add(p.bookSourceUrl + ":" + p.customOrder)
        }
        fun clearLogs() { deleted.clear(); enabled.clear(); inserted.clear(); upOrder.clear() }
    }

    private class FakeRssSourceDao : RssSourceDao {
        val deleted = mutableListOf<String>()
        val enabled = mutableListOf<String>()
        val inserted = mutableListOf<String>()
        var sources: Map<String, RssSource> = emptyMap()
        override fun getByKey(key: String): RssSource? = sources[key]
        override fun insert(vararg rssSource: RssSource) { for (r in rssSource) inserted.add(r.sourceUrl) }
        override fun delete(key: String) { deleted.add(key) }
        override fun enable(sourceUrl: String, enable: Boolean) { enabled.add(sourceUrl + ":" + enable) }
        fun clearLogs() { deleted.clear(); enabled.clear(); inserted.clear() }
    }

    private class FakeRssArticleDao : RssArticleDao {
        val deleted = mutableListOf<String>()
        override fun delete(origin: String) { deleted.add(origin) }
    }

    private class FakeCacheDao : CacheDao {
        val deleted = mutableListOf<String>()
        override fun deleteSourceVariables(key: String) { deleted.add(key) }
    }

    private class FakeOtherSettingsGateway : OtherSettingsGateway {
        override var currentSettings: OtherSettings = OtherSettings()
    }

    private fun extrasSummary(extras: Map<String, Any?>?): String {
        if (extras == null) return "null"
        return listOf(
            "imageUrl=" + (extras["imageUrl"] ?: "-"),
            "sourceOrigin=" + (extras["sourceOrigin"] ?: "-"),
            "sourceName=" + (extras["sourceName"] ?: "-"),
            "sourceType=" + (extras["sourceType"] ?: "-")
        ).joinToString("|")
    }

    private fun browserExtrasSummary(extras: Map<String, Any?>?): String {
        if (extras == null) return "null"
        return listOf(
            "title=" + (extras["title"] ?: "-"),
            "url=" + (extras["url"] ?: "-"),
            "sourceOrigin=" + (extras["sourceOrigin"] ?: "-"),
            "sourceName=" + (extras["sourceName"] ?: "-"),
            "sourceType=" + (extras["sourceType"] ?: "-"),
            "saveResult=" + (extras["saveResult"] ?: "-"),
            "refetch=" + (extras["refetchAfterSuccess"] ?: "-"),
            "html=" + (extras["html"] ?: "null")
        ).joinToString("|")
    }

    @JvmStatic
    fun main(args: Array<String>) {
        val bookDao = FakeBookSourceDao()
        val rssDao = FakeRssSourceDao()
        val articleDao = FakeRssArticleDao()
        val cacheDao = FakeCacheDao()
        val db = AppDatabase()
        db.bookSourceDao = bookDao
        db.rssSourceDao = rssDao
        db.rssArticleDao = articleDao
        db.cacheDao = cacheDao
        AppDbHolder.current = db
        val settingsGateway = FakeOtherSettingsGateway()
        GlobalContext.get().register(OtherSettingsGateway::class.java, settingsGateway)

        fun reset() {
            bookDao.clearLogs()
            rssDao.clearLogs()
            articleDao.deleted.clear()
            cacheDao.deleted.clear()
            bookDao.sources = emptyMap()
            rssDao.sources = emptyMap()
            bookDao.maxOrderValue = 0
            bookDao.minOrderValue = 0
            bookDao.duplicateValue = false
            bookDao.parts = emptyList()
            AppCacheManager.clearCount = 0
            SourceConfig.removed.clear()
            Coroutine.launches = 0
            TxStub.count = 0
            ReadBook.bookSource = null
            AudioPlay.bookSource = null
            appCtx.assetsText.clear()
            appCtx.extrasLog.clear()
            appCtx.startActivityHook = null
            appCtx.toastLog.clear()
            appCtx.debugLog.clear()
            io.legado.app.constant.AppLog.debugLogs.clear()
            CacheManager.memory.clear()
            IntentData.map.clear()
            settingsGateway.currentSettings.blockSourceBrowser = false
            io.legado.app.utils.stubIsMainThread = false
        }

        // s1 getSource：ReadBook / AudioPlay 快路径 → 书源 DAO → RSS DAO；带 type 重载
        run {
            reset()
            val rb = mkBook("a", "A")
            val ap = mkBook("b", "B")
            ReadBook.bookSource = rb
            AudioPlay.bookSource = ap
            bookDao.sources = mapOf("a" to mkBook("a", "DBa"), "c" to mkBook("c", "C"))
            rssDao.sources = mapOf("d" to mkRss("d", "D"))
            val ga = runBlockingStub { SourceHelp.getSource("a") }
            val gb = runBlockingStub { SourceHelp.getSource("b") }
            val gc = runBlockingStub { SourceHelp.getSource("c") }
            val gd = runBlockingStub { SourceHelp.getSource("d") }
            val gz = runBlockingStub { SourceHelp.getSource("zz") }
            val gn = runBlockingStub { SourceHelp.getSource(null) }
            rec("s1_get_source", "aIsReadBook=" + (ga === rb))
            rec("s1_get_source", "bIsAudio=" + (gb === ap))
            rec("s1_get_source", "cIsBookDb=" + (gc is BookSource && (gc as BookSource).bookSourceUrl == "c"))
            rec("s1_get_source", "dIsRssDb=" + (gd is RssSource && (gd as RssSource).sourceUrl == "d"))
            rec("s1_get_source", "missingNull=" + (gz == null) + "|nullKeyNull=" + (gn == null))
            val tc = runBlockingStub { SourceHelp.getSource("c", SourceType.book) }
            val td = runBlockingStub { SourceHelp.getSource("d", SourceType.rss) }
            val tOther = runBlockingStub { SourceHelp.getSource("c", 99) }
            val tNull = runBlockingStub { SourceHelp.getSource(null, SourceType.book) }
            rec("s1_get_source", "typeBook=" + (tc is BookSource) + "|typeRss=" + (td is RssSource) + "|typeOtherNull=" + (tOther == null) + "|typeNullKeyNull=" + (tNull == null))
        }

        // s2 deleteSource：按类型分发（书源删书源 / RSS 删源+文章+变量）
        run {
            reset()
            runBlockingStub { SourceHelp.deleteSource("bx", SourceType.book) }
            rec("s2_delete_source", "book=" + bookDao.deleted.joinToString(",") + "|cache=" + cacheDao.deleted.joinToString(",") + "|configRemoved=" + SourceConfig.removed.contains("bx") + "|clear=" + AppCacheManager.clearCount + "|tx=" + TxStub.count)
            reset()
            runBlockingStub { SourceHelp.deleteSource("rx", SourceType.rss) }
            rec("s2_delete_source", "rss=" + rssDao.deleted.joinToString(",") + "|article=" + articleDao.deleted.joinToString(",") + "|cache=" + cacheDao.deleted.joinToString(",") + "|clear=" + AppCacheManager.clearCount + "|tx=" + TxStub.count)
            reset()
            runBlockingStub { SourceHelp.deleteSource("zz", 99) }
            rec("s2_delete_source", "other=" + bookDao.deleted.size + ":" + rssDao.deleted.size + ":" + AppCacheManager.clearCount)
        }

        // s3 deleteBookSourceParts：一个事务内逐条内部删除 + 清源变量缓存
        run {
            reset()
            runBlockingStub { SourceHelp.deleteBookSourceParts(listOf(BookSourcePart("p1"), BookSourcePart("p2"))) }
            rec("s3_delete_parts", "book=" + bookDao.deleted.joinToString(",") + "|cache=" + cacheDao.deleted.joinToString(",") + "|configRemoved=" + (SourceConfig.removed.contains("p1") && SourceConfig.removed.contains("p2")) + "|tx=" + TxStub.count + "|clear=" + AppCacheManager.clearCount)
        }

        // s4 deleteBookSources：同上（BookSource 列表）
        run {
            reset()
            runBlockingStub { SourceHelp.deleteBookSources(listOf(mkBook("b1", "B1"), mkBook("b2", "B2"))) }
            rec("s4_delete_books", "book=" + bookDao.deleted.joinToString(",") + "|configRemoved=" + (SourceConfig.removed.contains("b1") && SourceConfig.removed.contains("b2")) + "|tx=" + TxStub.count + "|clear=" + AppCacheManager.clearCount)
        }

        // s5 deleteBookSource：单条不开事务，仍清缓存与评分
        run {
            reset()
            runBlockingStub { SourceHelp.deleteBookSource("k1") }
            rec("s5_delete_book", "book=" + bookDao.deleted.joinToString(",") + "|cache=" + cacheDao.deleted.joinToString(",") + "|configRemoved=" + SourceConfig.removed.contains("k1") + "|tx=" + TxStub.count + "|clear=" + AppCacheManager.clearCount)
        }

        // s6 deleteRssSources：外层一个事务，逐条删源+文章+变量
        run {
            reset()
            runBlockingStub { SourceHelp.deleteRssSources(listOf(mkRss("r1", "R1"), mkRss("r2", "R2"))) }
            rec("s6_delete_rss_sources", "rss=" + rssDao.deleted.joinToString(",") + "|article=" + articleDao.deleted.joinToString(",") + "|cache=" + cacheDao.deleted.joinToString(",") + "|tx=" + TxStub.count + "|clear=" + AppCacheManager.clearCount)
        }

        // s7 deleteRssSource：单条
        run {
            reset()
            runBlockingStub { SourceHelp.deleteRssSource("r9") }
            rec("s7_delete_rss_source", "rss=" + rssDao.deleted.joinToString(",") + "|article=" + articleDao.deleted.joinToString(",") + "|cache=" + cacheDao.deleted.joinToString(",") + "|tx=" + TxStub.count + "|clear=" + AppCacheManager.clearCount)
        }

        // s8 enableSource：按类型分发
        run {
            reset()
            runBlockingStub { SourceHelp.enableSource("bx", SourceType.book, true) }
            runBlockingStub { SourceHelp.enableSource("rx", SourceType.rss, false) }
            runBlockingStub { SourceHelp.enableSource("zz", 99, true) }
            rec("s8_enable_source", "book=" + bookDao.enabled.joinToString(",") + "|rss=" + rssDao.enabled.joinToString(","))
        }

        // s9 insertRssSource：18+ 读取资产 base64 列表 → 命中则 toast 并禁止导入
        run {
            reset()
            appCtx.assetsText["18PlusList.txt"] = b64("18plus.com") + "\n" + b64("bad.org") + "\n"
            runBlockingStub {
                SourceHelp.insertRssSource(
                    mkRss("https://www.18plus.com/x", "R1"),
                    mkRss("https://ok.example.com/x", "R2")
                )
            }
            rec("s9_insert_rss", "inserted=" + rssDao.inserted.joinToString(","))
            rec("s9_insert_rss", "toast=" + appCtx.toastLog.joinToString(";"))
        }

        // s10 insertBookSource：18+ 拦截 + 插入 + Coroutine.async 触发 adjustSortNumber（maxOrder>99999）
        run {
            reset()
            appCtx.assetsText["18PlusList.txt"] = b64("bad.org") + "\n"
            bookDao.maxOrderValue = 100000
            bookDao.parts = listOf(
                BookSourcePart("p1").also { it.customOrder = 5 },
                BookSourcePart("p2").also { it.customOrder = 9 }
            )
            runBlockingStub {
                SourceHelp.insertBookSource(
                    mkBook("https://bad.org/x", "B1"),
                    mkBook("https://good.net/x", "B2")
                )
            }
            rec("s10_insert_book", "inserted=" + bookDao.inserted.joinToString(","))
            rec("s10_insert_book", "toast=" + appCtx.toastLog.joinToString(";"))
            rec("s10_insert_book", "upOrder=" + bookDao.upOrder.joinToString(","))
        }

        // s11 adjustSortNumber：三个触发条件（超上限 / 低于下限 / 重复排序）
        run {
            reset()
            bookDao.parts = listOf(BookSourcePart("a1").also { it.customOrder = 3 })
            bookDao.maxOrderValue = 5
            SourceHelp.adjustSortNumber()
            rec("s11_adjust_sort", "noTrigger=" + bookDao.upOrder.size)
            bookDao.duplicateValue = true
            bookDao.parts = listOf(
                BookSourcePart("d1").also { it.customOrder = 7 },
                BookSourcePart("d2").also { it.customOrder = 7 }
            )
            SourceHelp.adjustSortNumber()
            rec("s11_adjust_sort", "dup=" + bookDao.upOrder.joinToString(","))
            bookDao.upOrder.clear()
            bookDao.duplicateValue = false
            bookDao.minOrderValue = -100000
            bookDao.parts = listOf(
                BookSourcePart("m1").also { it.customOrder = -1 },
                BookSourcePart("m2").also { it.customOrder = 2 }
            )
            SourceHelp.adjustSortNumber()
            rec("s11_adjust_sort", "min=" + bookDao.upOrder.joinToString(","))
        }

        // s12 getVerificationResult（非浏览器）：启动验证码页 + 等待回填，回填由 startActivity 替身触发
        run {
            reset()
            var extras: Map<String, Any?>? = null
            appCtx.startActivityHook = { ex ->
                extras = HashMap(ex)
                SourceVerificationHelp.setResult("bookA", "CODE1", "http://img")
                SourceVerificationHelp.checkResult("bookA")
            }
            val src = mkBook("bookA", "源A")
            val ret = runBlockingStub { SourceVerificationHelp.getVerificationResult(src, "http://img", "标题", false) }
            rec("s12_no_browser", "ret=" + ret.first + "|" + ret.second)
            rec("s12_no_browser", "extras=" + extrasSummary(extras))
            rec("s12_no_browser", "resultAfter=" + SourceVerificationHelp.getResult("bookA"))
        }

        // s13 内置浏览器：getVerificationResult(useBrowser=true) 透传 saveResult=true / refetchAfterSuccess / html；
        //     startBrowser 默认 saveResult=false / refetch=true / html=null
        run {
            reset()
            var extras: Map<String, Any?>? = null
            appCtx.startActivityHook = { ex ->
                extras = HashMap(ex)
                SourceVerificationHelp.setResult("bookA", "PAGE1", "https://final")
                SourceVerificationHelp.checkResult("bookA")
            }
            val src = mkBook("bookA", "源A")
            val ret = runBlockingStub {
                SourceVerificationHelp.getVerificationResult(src, "https://login", "登录", true, false, "<html>")
            }
            rec("s13_browser", "ret=" + ret.first + "|" + ret.second)
            rec("s13_browser", "getExtras=" + browserExtrasSummary(extras))
            reset()
            var extras2: Map<String, Any?>? = null
            appCtx.startActivityHook = { ex -> extras2 = HashMap(ex) }
            SourceVerificationHelp.startBrowser(src, "https://u2", "T2")
            rec("s13_browser", "startExtras=" + browserExtrasSummary(extras2))
        }

        // s14 浏览器被禁：getVerificationResult 抛 NoStackTraceException + toast + debug 日志；
        //     startBrowser 仅 toast 不启动
        run {
            reset()
            settingsGateway.currentSettings.blockSourceBrowser = true
            val src = mkBook("bookA", "源A")
            var threw = false
            var msg = ""
            try {
                runBlockingStub { SourceVerificationHelp.getVerificationResult(src, "https://u", "T", true) }
            } catch (e: NoStackTraceException) {
                threw = true
                msg = e.message ?: ""
            }
            rec("s14_blocked", "blockedGet=" + threw + "|msg=" + msg)
            rec("s14_blocked", "extrasCount=" + appCtx.extrasLog.size + "|toast=" + appCtx.toastLog.joinToString(";") + "|debug=" + io.legado.app.constant.AppLog.debugLogs.lastOrNull())
            reset()
            settingsGateway.currentSettings.blockSourceBrowser = true
            val before = appCtx.extrasLog.size
            SourceVerificationHelp.startBrowser(src, "https://u", "T")
            rec("s14_blocked", "blockedStart=" + (appCtx.extrasLog.size == before) + "|toast=" + appCtx.toastLog.joinToString(";"))
            settingsGateway.currentSettings.blockSourceBrowser = false
        }

        // s15 参数/线程校验：null source、url 过长、主线程调用
        run {
            reset()
            val src = mkBook("bookA", "源A")
            val out = mutableListOf<String>()
            try {
                runBlockingStub { SourceVerificationHelp.getVerificationResult(null, "u", "t", false) }
            } catch (e: Exception) {
                out.add("getNull=" + e.message)
            }
            try {
                SourceVerificationHelp.startBrowser(null, "u", "t")
            } catch (e: Exception) {
                out.add("startNull=" + e.message)
            }
            val longUrl = "x".repeat(64 * 1024)
            try {
                runBlockingStub { SourceVerificationHelp.getVerificationResult(src, longUrl, "t", false) }
            } catch (e: Exception) {
                out.add("getLong=" + e.message)
            }
            try {
                SourceVerificationHelp.startBrowser(src, longUrl, "t")
            } catch (e: Exception) {
                out.add("startLong=" + e.message)
            }
            io.legado.app.utils.stubIsMainThread = true
            try {
                runBlockingStub { SourceVerificationHelp.getVerificationResult(src, "u", "t", false) }
            } catch (e: Exception) {
                out.add("mainThread=" + e.message)
            }
            io.legado.app.utils.stubIsMainThread = false
            rec("s15_errors", out.joinToString(";"))
        }

        // s16 结果暂存：setResult/getResult/clearResult/checkResult（无结果时写入空串）
        run {
            reset()
            SourceVerificationHelp.setResult("k", "v", "http://u")
            val r = SourceVerificationHelp.getResult("k")
            rec("s16_result_helpers", "get=" + (r?.first ?: "null") + "|" + (r?.second ?: "null"))
            SourceVerificationHelp.clearResult("k")
            rec("s16_result_helpers", "cleared=" + (SourceVerificationHelp.getResult("k") == null))
            SourceVerificationHelp.setResult("k2", "v2")
            val r2 = SourceVerificationHelp.getResult("k2")
            rec("s16_result_helpers", "defaultUrl='" + (r2?.first ?: "null") + "'|" + (r2?.second ?: "null"))
            SourceVerificationHelp.checkResult("k3")
            val r3 = SourceVerificationHelp.getResult("k3")
            rec("s16_result_helpers", "checkNoResult='" + (r3?.first ?: "null") + "'|'" + (r3?.second ?: "null") + "'")
        }

        // s17 验证结果为空串：checkResult 写入空串后 getVerificationResult 抛「验证结果为空」并清结果
        run {
            reset()
            appCtx.startActivityHook = { SourceVerificationHelp.checkResult("bookA") }
            val src = mkBook("bookA", "源A")
            var threw = false
            var msg = ""
            try {
                runBlockingStub { SourceVerificationHelp.getVerificationResult(src, "u", "t", false) }
            } catch (e: NoStackTraceException) {
                threw = true
                msg = e.message ?: ""
            }
            rec("s17_empty_result", "threw=" + threw + "|msg=" + msg + "|resultAfter=" + (SourceVerificationHelp.getResult("bookA") == null))
        }

        println(render())
    }
}
