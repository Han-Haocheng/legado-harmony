package io.legado.app.help.source

import io.legado.app.data.entities.BookSource
import io.legado.app.data.entities.BookSourcePart
import io.legado.app.data.entities.EvalJsStub
import io.legado.app.data.entities.rule.ExploreKind
import io.legado.app.utils.ACache
import io.legado.app.utils.MD5Utils
import io.legado.app.utils.InfoMap
import kotlin.coroutines.Continuation
import kotlin.coroutines.EmptyCoroutineContext
import kotlin.coroutines.startCoroutine

/**
 * 闭包内 harness：驱动 BookSourceExtensions（top-level 扩展函数）跑确定性场景。
 * 边界替身：ACache（内存 map）/ GSON.fromJsonArray（仅 ExploreKind 的 title/url）/ InfoMap（sourceUrl + actualMap）/
 * BookSource·BookSourcePart / kotlinx.coroutines withContext·Mutex；JS 求值走 BookSource.evalJS 替身（EvalJsStub）。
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

    private fun source(url: String, exploreUrl: String?): BookSource {
        val s = BookSource()
        s.bookSourceUrl = url
        s.exploreUrl = exploreUrl
        return s
    }

    private fun fmtKinds(kinds: List<ExploreKind>): String =
        kinds.joinToString(";") { k ->
            if (k.title.startsWith("ERROR:")) k.title + "=<stack>" else k.title + "=" + (k.url ?: "null")
        }

    private fun keyOf(src: BookSource): String =
        MD5Utils.md5Encode(src.bookSourceUrl + src.exploreUrl)

    private fun infoMapJson(im: InfoMap?): String {
        if (im == null) return "null"
        return im.actualMap.entries.joinToString(",", "{", "}") { "\"" + it.key + "\":\"" + it.value + "\"" }
    }

    @JvmStatic
    fun main(args: Array<String>) {
        // s1 文本规则：A::u1 && B::u2 + 换行 C；第二次命中内存缓存（同一实例）
        run {
            ACache.reset()
            val src = source("s1", "A::u1&&B::u2\nC")
            val k1 = runBlockingStub { src.exploreKinds() }
            val k2 = runBlockingStub { src.exploreKinds() }
            rec("s1_text_kinds", "kinds=" + fmtKinds(k1))
            rec("s1_text_kinds", "count=" + k1.size)
            rec("s1_text_kinds", "cachedSame=" + (k1 === k2))
        }

        // s2 JSON 规则：GSON 反序列化 ExploreKind 列表；第二次命中内存缓存
        run {
            ACache.reset()
            val src = source("s2", "[{\"title\":\"T1\",\"url\":\"u1\"},{\"title\":\"T2\",\"url\":\"u2\"}]")
            val k1 = runBlockingStub { src.exploreKinds() }
            val k2 = runBlockingStub { src.exploreKinds() }
            rec("s2_json_kinds", "kinds=" + fmtKinds(k1))
            rec("s2_json_kinds", "cachedSame=" + (k1 === k2))
        }

        // s3 exploreUrl 为 null / 空串 / 纯空白 → 空列表
        run {
            ACache.reset()
            for (u in listOf<String?>(null, "", "   ")) {
                val src = source("s3", u)
                val k = runBlockingStub { src.exploreKinds() }
                rec("s3_empty_explore", "n=" + k.size)
            }
        }

        // s4 文本分支边界：尾随分隔符空段、无 url、前置冒号、多个冒号
        run {
            ACache.reset()
            for ((name, u) in listOf("trailing" to "A::B&&", "noUrl" to "A", "prefix" to "::b", "three" to "A::B::C")) {
                val src = source("s4-" + name, u)
                val k = runBlockingStub { src.exploreKinds() }
                rec("s4_text_edges", name + "=" + fmtKinds(k))
            }
        }

        // s5 @js: 分支：求值返回 JSON 数组；jsStr 去前缀；infoMap 绑定（内容 + 同一实例）；ACache 落 ruleStr
        run {
            ACache.reset()
            EvalJsStub.reset()
            val src = source("s5", "@js:getKinds()")
            val im = getExploreInfoMap("s5")
            im.put("k", "v")
            EvalJsStub.result = "[{\"title\":\"J1\",\"url\":\"j1\"},{\"title\":\"J2\",\"url\":\"j2\"}]"
            val k = runBlockingStub { src.exploreKinds() }
            rec("s5_js_branch", "kinds=" + fmtKinds(k))
            rec("s5_js_branch", "evalCalls=" + EvalJsStub.calls.size)
            val call = EvalJsStub.calls.first()
            rec("s5_js_branch", "jsStr=" + call.first)
            rec("s5_js_branch", "infoMapJson=" + infoMapJson(call.second))
            rec("s5_js_branch", "cachedRule=" + ACache.get("explore").getAsString(keyOf(src)))
        }

        // s6 JS 求值抛错：落 ERROR 项、不写 ACache、结果进内存缓存（重试不再求值）
        run {
            ACache.reset()
            EvalJsStub.reset()
            val src = source("s6", "@js:boom()")
            EvalJsStub.failure = RuntimeException("boom")
            val k1 = runBlockingStub { src.exploreKinds() }
            val calls1 = EvalJsStub.calls.size
            val k2 = runBlockingStub { src.exploreKinds() }
            rec("s6_js_error", "kinds=" + fmtKinds(k1))
            rec("s6_js_error", "evalCalls=" + calls1)
            rec("s6_js_error", "retryCalls=" + EvalJsStub.calls.size)
            rec("s6_js_error", "cachedRule=" + (ACache.get("explore").getAsString(keyOf(src)) ?: "null"))
            rec("s6_js_error", "sameAfterError=" + (k1 === k2))
        }

        // s7 exploreKindsJson + clearExploreKindsCache：清后重新求值；JSON 规则直接返回 exploreUrl
        run {
            ACache.reset()
            EvalJsStub.reset()
            val jsSrc = source("s7js", "@js:getKinds()")
            EvalJsStub.result = "[{\"title\":\"K\",\"url\":\"ku\"}]"
            runBlockingStub { jsSrc.exploreKinds() }
            rec("s7_clear_json", "jsonAfterEval=" + jsSrc.exploreKindsJson())
            runBlockingStub { jsSrc.clearExploreKindsCache() }
            rec("s7_clear_json", "jsonAfterClear=" + jsSrc.exploreKindsJson())
            val again = runBlockingStub { jsSrc.exploreKinds() }
            rec("s7_clear_json", "evalCallsAfterClear=" + EvalJsStub.calls.size)
            rec("s7_clear_json", "kindsAfterClear=" + fmtKinds(again))
            val jsonSrc = source("s7json", "[{\"title\":\"T\",\"url\":\"u\"}]")
            rec("s7_clear_json", "jsonRuleExplore=" + jsonSrc.exploreKindsJson())
        }

        // s8 getBookType：0 文本 / 1 音频 / 2 图片 / 3 文件 / 4 视频 / 99 其它
        run {
            for (t in listOf(0, 1, 2, 3, 4, 99)) {
                val src = source("bt" + t, null)
                src.bookSourceType = t
                rec("s8_book_type", "type" + t + "=" + src.getBookType())
            }
        }

        // s9 BookSourcePart 版本（getBookSource()!! 语义：缺源抛错）
        run {
            ACache.reset()
            EvalJsStub.reset()
            val src = source("s9", "P::p")
            val part = BookSourcePart()
            part.bookSourceUrl = "s9"
            part.source = src
            val k = runBlockingStub { part.exploreKinds() }
            rec("s9_part", "kinds=" + fmtKinds(k))
            runBlockingStub { part.clearExploreKindsCache() }
            val k2 = runBlockingStub { part.exploreKinds() }
            rec("s9_part", "afterClear=" + fmtKinds(k2))
            val missing = BookSourcePart()
            missing.bookSourceUrl = "missing"
            var threw = false
            try {
                runBlockingStub { missing.exploreKinds() }
            } catch (e: Throwable) {
                threw = true
            }
            rec("s9_part", "missingThrows=" + threw)
        }

        // s10 getExploreInfoMap：同 sourceUrl 同一实例；LruCache(99) 访问刷新 + 最旧淘汰
        run {
            ACache.reset()
            val a1 = getExploreInfoMap("a")
            val a2 = getExploreInfoMap("a")
            rec("s10_info_map", "same=" + (a1 === a2) + "|sourceUrl=" + a2.sourceUrl)
            val firsts = HashMap<String, InfoMap>()
            for (i in 0 until 99) firsts["u" + i] = getExploreInfoMap("u" + i)
            getExploreInfoMap("u0")
            getExploreInfoMap("u99")
            val keptU0 = getExploreInfoMap("u0") === firsts["u0"]
            val keptU2 = getExploreInfoMap("u2") === firsts["u2"]
            val evictedU1 = getExploreInfoMap("u1") !== firsts["u1"]
            rec("s10_info_map", "keptU0=" + keptU0 + "|keptU2=" + keptU2 + "|evictedU1=" + evictedU1)
        }

        // s11 <js>…</js> 形态：jsStr 取 4..lastIndexOf("<")；文本结果分支
        run {
            ACache.reset()
            EvalJsStub.reset()
            val src = source("s11", "<js>bar()</js>")
            EvalJsStub.result = "TA::ua&&TB::ub"
            val k = runBlockingStub { src.exploreKinds() }
            rec("s11_js_tag", "kinds=" + fmtKinds(k))
            rec("s11_js_tag", "jsStr=" + EvalJsStub.calls.first().first)
        }

        println(render())
    }
}
