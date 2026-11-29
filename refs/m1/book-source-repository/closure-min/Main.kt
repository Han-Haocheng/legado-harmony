/*
 * book-source-repository 的 golden 产出端：直接调闭包里的**上游真身** BookSourceRepository（216 行逐字节）
 * + BookSourceDao（419 行逐字节，其 13 个默认方法带函数体）。
 *
 * 所有 expected 都是手算常量（笔算过程写在每条 expect 的注释里），不是从实现里抄的；手算错了 check 会抛，
 * gen-golden 直接红——这样 golden 才是「上游行为」，而不是「TS 转写行为」的自证。
 */
package io.legado.app.stub.booksource

import io.legado.app.data.entities.BookSource
import io.legado.app.data.entities.BookSourcePart
import io.legado.app.data.repository.BookSourceRepository
import io.legado.app.help.source.SourceHelp
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.first
import kotlin.coroutines.Continuation
import kotlin.coroutines.EmptyCoroutineContext
import kotlin.coroutines.startCoroutine

object Main {

    private val scenarios: LinkedHashMap<String, MutableList<String>> = LinkedHashMap()

    private val Q: Char = 0x22.toChar()
    private val BQ: Char = 0x5C.toChar()

    private const val URL_A = "https://a.example"
    private const val URL_B = "https://b.example"
    private const val URL_C = "https://c.example"

    private fun rec(scenario: String, line: String) {
        scenarios.getOrPut(scenario) { mutableListOf() }.add(line)
    }

    private fun vis(value: Char): String =
        if (value.code < 0x20) "\\u" + value.code.toString(16).padStart(4, '0') else value.toString()

    private fun esc(value: String): String {
        val builder = StringBuilder()
        for (ch in value) {
            when {
                ch == Q -> builder.append(BQ).append(Q)
                ch == BQ -> builder.append(BQ).append(BQ)
                else -> builder.append(vis(ch))
            }
        }
        return builder.toString()
    }

    private fun quote(value: String): String = Q + esc(value) + Q

    private fun render(): String {
        val out = StringBuilder()
        out.append('[')
        var firstScenario = true
        for ((scenario, lines) in scenarios) {
            if (!firstScenario) out.append(',')
            firstScenario = false
            out.append('{').append(quote("scenario")).append(':').append(quote(scenario))
            out.append(',').append(quote("pages")).append(':').append('[')
            var firstPage = true
            for (line in lines) {
                if (!firstPage) out.append(',')
                firstPage = false
                out.append('{').append(quote("text")).append(':').append(quote(line)).append('}')
            }
            out.append(']').append('}')
        }
        out.append(']')
        return out.toString()
    }

    /** 桩调度器是同步的：startCoroutine 返回时挂起体已跑完，没跑完就说明桩有问题。 */
    private fun <T> runBlocking(block: suspend () -> T): T {
        var done = false
        var value: Any? = null
        var failure: Throwable? = null
        val completion = Continuation<T>(EmptyCoroutineContext) { result ->
            done = true
            result.onSuccess { value = it }.onFailure { failure = it }
        }
        block.startCoroutine(completion)
        if (!done) throw IllegalStateException("suspended unexpectedly")
        failure?.let { throw it }
        @Suppress("UNCHECKED_CAST")
        return value as T
    }

    private suspend fun <T> Flow<T>.one(): T = this.first()

    private fun expect(scenario: String, label: String, actual: Any?, expected: Any?): Any? {
        check(actual == expected) {
            scenario + " " + label + " 手算=" + expected + " 实际=" + actual
        }
        return actual
    }

    private fun source(
        url: String,
        name: String,
        group: String?,
        customOrder: Int,
        enabled: Boolean = true,
        enabledExplore: Boolean = true,
        type: Int = 0,
        pattern: String? = null,
        loginUrl: String? = null,
        exploreUrl: String? = null,
        homepageModules: String? = null,
        lastUpdateTime: Long = 0L,
        respondTime: Long = 180000L,
        weight: Int = 0,
    ): BookSource = BookSource(
        bookSourceUrl = url,
        bookSourceName = name,
        bookSourceGroup = group,
        bookSourceType = type,
        bookUrlPattern = pattern,
        customOrder = customOrder,
        enabled = enabled,
        enabledExplore = enabledExplore,
        loginUrl = loginUrl,
        exploreUrl = exploreUrl,
        homepageModules = homepageModules,
        lastUpdateTime = lastUpdateTime,
        respondTime = respondTime,
        weight = weight,
    )

    private fun part(url: String, name: String, group: String?, customOrder: Int): BookSourcePart =
        BookSourcePart(
            bookSourceUrl = url,
            bookSourceName = name,
            bookSourceGroup = group,
            customOrder = customOrder,
        )

    private fun fmtSource(it: BookSource): String =
        listOf(
            it.bookSourceUrl,
            it.bookSourceName,
            it.bookSourceGroup ?: "",
            it.customOrder.toString(),
            it.enabled.toString(),
            it.enabledExplore.toString(),
        ).joinToString("|")

    private fun fmtPart(it: BookSourcePart): String =
        listOf(
            it.bookSourceUrl,
            it.customOrder.toString(),
            it.enabled.toString(),
            it.hasLoginUrl.toString(),
            it.hasExploreUrl.toString(),
        ).joinToString("|")

    private fun routes(rows: List<BookSource>): String = rows.joinToString(";") { it.bookSourceUrl }

    private class Fixture {
        val dao = BookSourceDaoStub()
        val repository = BookSourceRepository(dao)
    }

    /**
     * 三书源 fixture（全 ASCII 分组名：cnCompare 对纯 ASCII 小写串与码点序一致，
     * 汉字分组的拼音序不在本 case 证据范围）：
     *  A group=comic,novel order=10 enabled=true  explore=true  type=0 pattern=/book/\d+ login=a  explore=a  home=mod-a
     *  B group=novel       order=20 enabled=false explore=false type=0 pattern=null     login=null explore="  " home=null
     *  C group=null        order=30 enabled=true  explore=true  type=1 pattern=NONE     login="  " explore=c  home=mod-c
     */
    private fun fixture(): Fixture {
        val f = Fixture()
        f.dao.seed(
            source(
                URL_A, "书源甲", "comic,novel", 10, true, true, 0,
                "pattern-a", "https://a.example/login", "https://a.example/explore", "mod-a",
            ),
            source(
                URL_B, "书源乙", "novel", 20, false, false, 0,
                null, null, "  ", null,
            ),
            source(
                URL_C, "书源丙", null, 30, true, true, 1,
                "NONE", "  ", "https://c.example/e", "mod-c",
            ),
        )
        SourceHelp.reset()
        return f
    }

    @JvmStatic
    fun main(args: Array<String>) {
        run {
            val s = "01 Flow 转发面：6 个 flow* 直接返回 DAO 的 Flow"
            val f = fixture()
            runBlocking {
                val all = f.repository.flowAll().one()
                rec(s, "flowAll.count=" + expect(s, "flowAll.count", all.size, 3))
                rec(s, "flowAll.rows=" + expect(s, "flowAll.rows", all.joinToString(";") { fmtPart(it) },
                    "https://a.example|10|true|true|true;https://b.example|20|false|false|false;https://c.example|30|true|false|true"))
                rec(s, "flowEnabled.count=" + expect(s, "flowEnabled.count", f.repository.flowEnabled().one().size, 2))
                // dealGroups: 未处理分组 ["comic,novel","novel"] → 按 [,;，；] 切成 {comic,novel} → cnCompare 纯 ASCII 小写码点序
                rec(s, "flowGroups.rows=" + expect(s, "flowGroups.rows",
                    f.repository.flowGroups().one().joinToString(","), "comic,novel"))
                // homepageModules 非空且 enabled&&enabledExplore → 只有 C
                rec(s, "flowHomepageModules.rows=" + expect(s, "flowHomepageModules.rows",
                    routes(f.repository.flowHomepageModules().one()), URL_A + ";" + URL_C))
                rec(s, "flowExploreSources.count=" + expect(s, "flowExploreSources.count",
                    f.repository.flowExploreSources().one().size, 2))
                rec(s, "flowExploreSourceParts.count=" + expect(s, "flowExploreSourceParts.count",
                    f.repository.flowExploreSourceParts().one().size, 2))
            }
        }

        run {
            val s = "02 单点读取：getBookSource / Part / Sync / has / getBookSourceAddBook 的 withContext 转发"
            val f = fixture()
            runBlocking {
                rec(s, "get.hit=" + expect(s, "get.hit", f.repository.getBookSource(URL_A)?.bookSourceName, "书源甲"))
                rec(s, "get.miss=" + expect(s, "get.miss", f.repository.getBookSource("https://nope"), null))
                // B 的 exploreUrl = "  " → trim 后为空 → hasExploreUrl=false；loginUrl=null → hasLoginUrl=false
                rec(s, "part.rows=" + expect(s, "part.rows",
                    f.repository.getBookSourcePart(URL_B)?.let { fmtPart(it) }, "https://b.example|20|false|false|false"))
                rec(s, "sync.type=" + expect(s, "sync.type", f.repository.getBookSourceSync(URL_C)?.bookSourceType, 1))
                rec(s, "has=" + expect(s, "has", f.repository.has(URL_B), true))
                rec(s, "has.miss=" + expect(s, "has.miss", f.repository.has("https://nope"), false))
                // 加书只认 enabled=1：B 已禁用 → null
                rec(s, "addBook.disabled=" + expect(s, "addBook.disabled", f.repository.getBookSourceAddBook(URL_B), null))
                rec(s, "addBook.hit=" + expect(s, "addBook.hit", f.repository.getBookSourceAddBook(URL_A)?.bookSourceUrl, URL_A))
            }
        }

        run {
            val s = "03 列表投影：hasBookUrlPattern / allEnabledPart / allPart / allTextEnabledPart"
            val f = fixture()
            runBlocking {
                // 只有 A：enabled 且 bookUrlPattern 非空且 != 'NONE'
                rec(s, "pattern.rows=" + expect(s, "pattern.rows",
                    f.repository.getHasBookUrlPattern().joinToString(";") { it.bookSourceUrl }, URL_A))
                rec(s, "enabledPart.count=" + expect(s, "enabledPart.count", f.repository.getAllEnabledPart().size, 2))
                rec(s, "part.count=" + expect(s, "part.count", f.repository.getAllPart().size, 3))
                // enabled 且 bookSourceType = 0 → 只有 A（C 是 type=1）
                rec(s, "textPart.rows=" + expect(s, "textPart.rows",
                    f.repository.getAllTextEnabledPart().joinToString(";") { it.bookSourceUrl }, URL_A))
            }
        }

        run {
            val s = "04 moveToEdge 置顶：按 customOrder 排序后从 minOrder-size 起连续编号"
            val f = fixture()
            runBlocking {
                // 入参乱序 [(B,20),(A,10)] → 排序 [A,B]；minOrder=10，start=10-2=8 → A=8,B=9
                f.repository.moveToEdge(listOf(part(URL_B, "书源乙", "novel", 20), part(URL_A, "书源甲", "comic,novel", 10)), true)
                rec(s, "table=" + expect(s, "table", f.dao.dump(),
                    "https://a.example|8|true|true|comic,novel;https://b.example|9|false|false|novel;https://c.example|30|true|true|"))
                rec(s, "a.order=" + expect(s, "a.order", f.repository.getBookSource(URL_A)?.customOrder, 8))
                rec(s, "b.order=" + expect(s, "b.order", f.repository.getBookSource(URL_B)?.customOrder, 9))
            }
        }

        run {
            val s = "05 moveToEdge 置底：从 maxOrder+1 起连续编号，表顺序随之重排"
            val f = fixture()
            runBlocking {
                // 排序 [A,B]；maxOrder=30，start=31 → A=31,B=32
                f.repository.moveToEdge(listOf(part(URL_A, "书源甲", "comic,novel", 10), part(URL_B, "书源乙", "novel", 20)), false)
                rec(s, "table=" + expect(s, "table", f.dao.dump(),
                    "https://c.example|30|true|true|;https://a.example|31|true|true|comic,novel;https://b.example|32|false|false|novel"))
                rec(s, "c.order=" + expect(s, "c.order", f.repository.getBookSource(URL_C)?.customOrder, 30))
            }
        }

        run {
            val s = "06 topSources：minOrder-1 递减，入参先按 customOrder 排序"
            val f = fixture()
            runBlocking {
                // minOrder=10 → 起点 9；排序 [A(10),C(30)] → A=9-0=9，C=9-1=8
                f.repository.topSources(listOf(part(URL_C, "书源丙", null, 30), part(URL_A, "书源甲", "comic,novel", 10)))
                rec(s, "table=" + expect(s, "table", f.dao.dump(),
                    "https://c.example|8|true|true|;https://a.example|9|true|true|comic,novel;https://b.example|20|false|false|novel"))
            }
        }

        run {
            val s = "07 bottomSources：maxOrder+1 递增，入参先按 customOrder 排序"
            val f = fixture()
            runBlocking {
                // maxOrder=30 → 起点 31；排序 [A(10),B(20),C(30)] → A=31,B=32,C=33
                f.repository.bottomSources(listOf(part(URL_C, "书源丙", null, 30), part(URL_A, "书源甲", "comic,novel", 10), part(URL_B, "书源乙", "novel", 20)))
                rec(s, "table=" + expect(s, "table", f.dao.dump(),
                    "https://a.example|31|true|true|comic,novel;https://b.example|32|false|false|novel;https://c.example|33|true|true|"))
            }
        }

        run {
            val s = "08 删除转发：deleteSourceParts / deleteSource 只转发给 SourceHelp，仓储层不动表"
            val f = fixture()
            runBlocking {
                f.repository.deleteSourceParts(listOf(part(URL_A, "书源甲", "comic,novel", 10), part(URL_B, "书源乙", "novel", 20)))
                f.repository.deleteSource(URL_C)
                rec(s, "parts.calls=" + expect(s, "parts.calls", SourceHelp.deletePartsCalls.joinToString(";") { it.joinToString(",") },
                    "https://a.example,https://b.example"))
                rec(s, "source.calls=" + expect(s, "source.calls", SourceHelp.deleteSourceCalls.joinToString(","), URL_C))
                rec(s, "table.count=" + expect(s, "table.count", f.dao.allCount(), 3))
                rec(s, "dao.deleteKeys=" + expect(s, "dao.deleteKeys", f.dao.deleteByKeyCalls.size, 0))
            }
        }

        run {
            val s = "09 disableSource：命中则置 enabled=false 并 update，未命中无副作用"
            val f = fixture()
            runBlocking {
                f.repository.disableSource(URL_A)
                rec(s, "a.enabled=" + expect(s, "a.enabled", f.repository.getBookSource(URL_A)?.enabled, false))
                rec(s, "enabled.count=" + expect(s, "enabled.count", f.repository.getAllEnabledPart().size, 1))
                f.repository.disableSource("https://nope")
                rec(s, "table.count=" + expect(s, "table.count", f.dao.allCount(), 3))
            }
        }

        run {
            val s = "10 moveSourceToTop / Bottom：走 DAO 默认方法，返回新 customOrder 或 null"
            val f = fixture()
            runBlocking {
                // moveToTop(B)：minOrder=10 → B=9，返回 9
                rec(s, "top.b=" + expect(s, "top.b", f.repository.moveSourceToTop(URL_B), 9))
                // moveToBottom(C)：此时 maxOrder=30（C 自己）→ C=31，返回 31
                rec(s, "bottom.c=" + expect(s, "bottom.c", f.repository.moveSourceToBottom(URL_C), 31))
                rec(s, "top.miss=" + expect(s, "top.miss", f.repository.moveSourceToTop("https://nope"), null))
                rec(s, "table=" + expect(s, "table", f.dao.dump(),
                    "https://b.example|9|false|false|novel;https://a.example|10|true|true|comic,novel;https://c.example|31|true|true|"))
            }
        }

        run {
            val s = "11 单条写面：updateSources(vararg) / setEnabled(url) / updateGroups"
            val f = fixture()
            runBlocking {
                f.repository.updateSources(f.repository.getBookSource(URL_A)!!.copy(bookSourceName = "书源甲改"))
                rec(s, "a.name=" + expect(s, "a.name", f.repository.getBookSource(URL_A)?.bookSourceName, "书源甲改"))
                f.repository.setEnabled(URL_A, false)
                rec(s, "a.enabled=" + expect(s, "a.enabled", f.repository.getBookSource(URL_A)?.enabled, false))
                // upGroup(List)：逐项 bs.bookSourceGroup?.let { upGroup(url, it) } → C 的分组为 null 被跳过
                f.repository.updateGroups(listOf(part(URL_A, "书源甲", "comic", 10), part(URL_C, "书源丙", null, 30)))
                rec(s, "a.group=" + expect(s, "a.group", f.repository.getBookSource(URL_A)?.bookSourceGroup, "comic"))
                rec(s, "c.group=" + expect(s, "c.group", f.repository.getBookSource(URL_C)?.bookSourceGroup, null))
            }
        }

        run {
            val s = "12 批量写面：setEnabled(Boolean,List) / setExploreEnabled(Boolean,List) 逐项转发"
            val f = fixture()
            runBlocking {
                f.repository.setEnabled(false, listOf(part(URL_A, "书源甲", "comic,novel", 10), part(URL_B, "书源乙", "novel", 20)))
                rec(s, "enabled.a=" + expect(s, "enabled.a", f.repository.getBookSource(URL_A)?.enabled, false))
                rec(s, "enabled.b=" + expect(s, "enabled.b", f.repository.getBookSource(URL_B)?.enabled, false))
                f.repository.setExploreEnabled(false, listOf(part(URL_A, "书源甲", "comic,novel", 10), part(URL_C, "书源丙", null, 30)))
                rec(s, "explore.a=" + expect(s, "explore.a", f.repository.getBookSource(URL_A)?.enabledExplore, false))
                rec(s, "explore.c=" + expect(s, "explore.c", f.repository.getBookSource(URL_C)?.enabledExplore, false))
                rec(s, "explore.b=" + expect(s, "explore.b", f.repository.getBookSource(URL_B)?.enabledExplore, false))
            }
        }

        run {
            val s = "13 全表查询族：getAll / Enabled / Disabled / Login / NoGroup / Explore 两档"
            val f = fixture()
            runBlocking {
                rec(s, "all.count=" + expect(s, "all.count", f.repository.getAll().size, 3))
                rec(s, "enabled.count=" + expect(s, "enabled.count", f.repository.getAllEnabled().size, 2))
                rec(s, "disabled.count=" + expect(s, "disabled.count", f.repository.getAllDisabled().size, 1))
                // allLogin 的 SQL 是 loginUrl is not null and loginUrl != ''（无 trim）：A 有，C 是 "  " 也算
                rec(s, "login.rows=" + expect(s, "login.rows", routes(f.repository.getAllLogin()), "$URL_A;$URL_C"))
                // allNoGroup: group is null or = '' or like '%未分组%' → 只有 C
                rec(s, "noGroup.rows=" + expect(s, "noGroup.rows", routes(f.repository.getAllNoGroup()), URL_C))
                rec(s, "exploreEnabled.count=" + expect(s, "exploreEnabled.count", f.repository.getAllExploreEnabled().size, 2))
                rec(s, "exploreDisabled.count=" + expect(s, "exploreDisabled.count", f.repository.getAllExploreDisabled().size, 1))
                rec(s, "byGroup.rows=" + expect(s, "byGroup.rows", routes(f.repository.getByGroup("comic")), URL_A))
                rec(s, "searchByGroup.rows=" + expect(s, "searchByGroup.rows", routes(f.repository.searchByGroup("novel")), "$URL_A;$URL_B"))
            }
        }

        run {
            val s = "14 检索三口径：getByGroup 子串 / searchByGroup 逗号边界 / search 四字段"
            val f = fixture()
            runBlocking {
                // getByGroup: bookSourceGroup like '%nov%' → A、B 都命中（子串口径）
                rec(s, "byGroup.sub=" + expect(s, "byGroup.sub", routes(f.repository.getByGroup("nov")), "$URL_A;$URL_B"))
                // searchByGroup: 逗号边界口径，'novel' 命中 A("comic,novel") 与 B("novel")
                rec(s, "searchByGroup.boundary=" + expect(s, "searchByGroup.boundary", routes(f.repository.searchByGroup("comi")), ""))
                rec(s, "search.name=" + expect(s, "search.name", routes(f.repository.search("乙")), URL_B))
                rec(s, "search.url=" + expect(s, "search.url", routes(f.repository.search("https://c")), URL_C))
                // getNoGroup 走 noGroup（group is null or ''）
                rec(s, "noGroup.rows=" + expect(s, "noGroup.rows", routes(f.repository.getNoGroup()), URL_C))
            }
        }

        run {
            val s = "15 insert / delete：单条入库、按主键删、按列表走 DAO 默认方法逐项删"
            val f = fixture()
            runBlocking {
                f.repository.insert(source("https://d.example", "书源丁", "comic", 40, true, false, 0, "p", null, null, null))
                rec(s, "insert.count=" + expect(s, "insert.count", f.dao.allCount(), 4))
                f.repository.delete(source("https://d.example", "书源丁", "comic", 40, true, false, 0, "p", null, null, null))
                rec(s, "delete.count=" + expect(s, "delete.count", f.dao.allCount(), 3))
                f.repository.deleteSourceParts(emptyList())
                f.dao.delete(listOf(part(URL_A, "书源甲", "comic,novel", 10), part(URL_B, "书源乙", "novel", 20)))
                rec(s, "defaultDelete.keys=" + expect(s, "defaultDelete.keys", f.dao.deleteByKeyCalls.joinToString(","), "$URL_A,$URL_B"))
                rec(s, "table=" + expect(s, "table", f.dao.dump(), "https://c.example|30|true|true|"))
            }
        }

        run {
            val s = "16 分组字符串纯函数：addGroup/removeGroup 走 splitNotBlank + HashSet + TextUtils.join"
            val f = fixture()
            runBlocking {
                val blank = part("https://x.example", "书源戊", null, 0)
                blank.addGroup("comic")
                rec(s, "add.null.start=" + expect(s, "add.null.start", blank.bookSourceGroup, "comic"))
                // HashSet("comic","novel")：hash 低 4 位桶 12 与 14 → 迭代序 comic,novel
                blank.addGroup("novel")
                rec(s, "add.second=" + expect(s, "add.second", blank.bookSourceGroup, "comic,novel"))
                blank.addGroup("novel")
                rec(s, "add.again=" + expect(s, "add.again", blank.bookSourceGroup, "comic,novel"))
                blank.removeGroup("comic")
                rec(s, "remove=" + expect(s, "remove", blank.bookSourceGroup, "novel"))
                val grouped = source("https://y.example", "书源己", "comic,novel", 1)
                rec(s, "hasGroup.hit=" + expect(s, "hasGroup.hit", grouped.hasGroup("novel"), true))
                rec(s, "hasGroup.miss=" + expect(s, "hasGroup.miss", grouped.hasGroup("comi"), false))
                rec(s, "display.name=" + expect(s, "display.name", source("https://y.example", "书源己", null, 1).getDisPlayNameGroup(), "书源己"))
                rec(s, "display.group=" + expect(s, "display.group", grouped.getDisPlayNameGroup(), "书源己 (comic,novel)"))
                rec(s, "invalid=" + expect(s, "invalid", source("https://y.example", "书源己", "comic,失效", 1).getInvalidGroupNames(), "失效"))
            }
        }

        print(render())
    }
}
