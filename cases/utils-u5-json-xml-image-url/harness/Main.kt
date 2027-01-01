package io.legado.app.utils

import com.google.gson.JsonDeserializationContext
import com.google.gson.JsonElement
import com.google.gson.JsonObject
import com.google.gson.JsonParser
import com.jayway.jsonpath.ReadContext
import io.legado.app.constant.AppLog
import io.legado.app.data.entities.Book
import io.legado.app.data.entities.BookSource
import io.legado.app.data.entities.ImageEvalProbe
import io.legado.app.data.entities.RssSource
import io.legado.app.data.entities.rule.ContentRule
import io.legado.app.domain.gateway.OtherSettings
import io.legado.app.domain.gateway.OtherSettingsGateway
import io.legado.app.help.CacheManager
import io.legado.app.model.analyzeRule.AnalyzeUrl
import org.koin.core.context.GlobalContext
import org.jsoup.nodes.CDataNode
import org.jsoup.nodes.Element
import org.jsoup.nodes.Node
import org.jsoup.nodes.TextNode
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.io.InputStream
import java.net.HttpURLConnection
import java.net.Proxy
import java.net.URL
import java.net.URLConnection
import java.net.URLStreamHandler

/**
 * utils 批 U5（JSON/XML/图片/URL 6 文件）JVM golden harness —— 只产证据，不含被测逻辑。
 * 被测闭包：GsonExtensions / JsonExtensions / InfoMap / JsoupExtensions / ImageUtils / UrlUtil
 * + 上游依赖 CustomUrl.kt（pin 2e2c63c3 真身）。与 src/scenarios.ts 逐场景逐行同构。
 */
object Main {
    private val scenarios = LinkedHashMap<String, MutableList<String>>()

    private fun rec(scenario: String, row: String) {
        scenarios.getOrPut(scenario) { mutableListOf() }.add(row)
    }

    private fun hex4(code: Int): String {
        val h = Integer.toHexString(code)
        return "0".repeat(4 - h.length) + h
    }

    private fun esc(s: String): String {
        val out = StringBuilder()
        for (i in 0 until s.length) {
            val code = s[i].code
            when {
                code == 0x5c -> { out.append('\\'); out.append('\\') }
                code == 0x22 -> { out.append('\\'); out.append('"') }
                code < 0x20 || code >= 0x7f -> { out.append('\\'); out.append('u'); out.append(hex4(code)) }
                else -> out.append(s[i])
            }
        }
        return out.toString()
    }

    private fun show(s: String?): String = if (s == null) "<null>" else "[" + esc(s) + "]"

    private fun boolStr(b: Boolean): String = if (b) "true" else "false"

    private fun label(i: Int): String = "c" + (i + 1).toString().padStart(2, '0')

    private fun hexBytes(bytes: ByteArray): String {
        val sb = StringBuilder()
        for (b in bytes) {
            val h = (b.toInt() and 0xff).toString(16)
            sb.append("0".repeat(2 - h.length)).append(h)
        }
        return sb.toString()
    }

    private fun hexToBytes(hex: String): ByteArray {
        val out = ByteArray(hex.length / 2)
        for (i in out.indices) {
            out[i] = hex.substring(i * 2, i * 2 + 2).toInt(16).toByte()
        }
        return out
    }

    private fun bytesDisp(bytes: ByteArray): String = if (bytes.isEmpty()) "<empty>" else hexBytes(bytes)

    private fun showValue(v: Any?): String {
        return try {
            GSON.toJson(v)
        } catch (e: Exception) {
            "ERR:" + e.javaClass.simpleName
        }
    }

    private fun showResult(r: Result<*>): String {
        if (r.isSuccess) {
            return "ok:" + showValue(r.getOrNull())
        }
        val msg = r.exceptionOrNull()?.message ?: ""
        val tag = when (msg) {
            "解析字符串为空" -> "empty-str"
            "解析流为空" -> "empty-stream"
            else -> "other"
        }
        return "fail:" + tag
    }

    private fun <T> recResult(scenario: String, rowLabel: String, r: Result<T>) {
        rec(scenario, rowLabel + "=" + showResult(r))
    }

    private fun floatBits(v: Float): String {
        val h = Integer.toHexString(java.lang.Float.floatToIntBits(v))
        return "00000000".substring(h.length) + h
    }

    private fun streamOf(text: String): ByteArrayInputStream {
        return ByteArrayInputStream(text.toByteArray(Charsets.UTF_8))
    }

    private fun writeOut(any: Any): String {
        val out = ByteArrayOutputStream()
        GSON.writeToOutputStream(out, any)
        return out.toString("UTF-8")
    }

    private fun readAllHex(input: InputStream): String {
        val out = ByteArrayOutputStream()
        val buf = ByteArray(4096)
        while (true) {
            val n = input.read(buf)
            if (n < 0) break
            out.write(buf, 0, n)
        }
        return hexBytes(out.toByteArray())
    }

    private fun el(tag: String, block: Boolean, vararg children: Node): Element {
        val e = Element(tag, block)
        for (c in children) e.addChild(c)
        return e
    }

    private fun tel(tag: String, block: Boolean, pw: Boolean, vararg children: Node): Element {
        val e = Element(tag, block, pw)
        for (c in children) e.addChild(c)
        return e
    }

    private fun txt(s: String): TextNode = TextNode(s)

    private fun cdata(s: String): CDataNode = CDataNode(s)

    private fun arrDisp(arr: Array<String>): String {
        return arr.size.toString() + ":" + arr.joinToString(",") { show(it) }
    }

    private fun bindingsRow(bindings: Map<String, Any?>): String {
        val keys = bindings.keys.filter { it == "book" || it == "result" || it == "src" }.sorted().joinToString(",")
        val src = bindings["src"] as? String
        val result = bindings["result"]
        val resultHex = when (result) {
            is ByteArray -> hexBytes(result)
            is InputStream -> readAllHex(result)
            else -> "none"
        }
        val book = bindings["book"]
        val bookName = if (book is Book) book.name else null
        return "keys=" + keys + " src=" + show(src) + " result=" + resultHex + " book=" + show(bookName)
    }

    private fun fnRowMaybe(url: String, headers: Map<String, String>?, recordLog: Boolean): String {
        recordLogFlag = recordLog
        MockHttp.requestProps.clear()
        AppLog.clear()
        val out = UrlUtil.getFileName(url, headers)
        return show(out) + " logs=" + AppLog.records.size + " req=" + MockHttp.requestProps.sorted().joinToString(",")
    }

    private fun suffixRow(s: String, d: String?): String {
        AppLog.clear()
        val out = UrlUtil.getSuffix(s, d)
        return show(out) + " logs=" + AppLog.records.size
    }

    var recordLogFlag: Boolean = false

    object MockHttp {
        val responses = LinkedHashMap<String, LinkedHashMap<String, String>>()
        val requestProps = mutableListOf<String>()
    }

    private class MockConnection(url: URL) : HttpURLConnection(url) {
        override fun connect() {
            connected = true
        }

        override fun disconnect() {}

        override fun usingProxy(): Boolean = false

        override fun setRequestProperty(key: String, value: String) {
            MockHttp.requestProps.add(key + "=" + value)
        }

        private fun headersOf(): Map<String, String> {
            return MockHttp.responses[url.toString()] ?: LinkedHashMap()
        }

        override fun getHeaderField(name: String): String? {
            var found: String? = null
            for ((k, v) in headersOf()) {
                if (k.equals(name, ignoreCase = true)) found = v
            }
            return found
        }

        override fun getHeaderFields(): Map<String, List<String>> {
            val out = LinkedHashMap<String, List<String>>()
            for ((k, v) in headersOf()) out[k] = listOf(v)
            return out
        }

        override fun getResponseCode(): Int = 200
    }

    private fun installMockHttp() {
        URL.setURLStreamHandlerFactory { protocol ->
            object : URLStreamHandler() {
                override fun openConnection(u: URL): URLConnection = MockConnection(u)
                override fun openConnection(u: URL, p: Proxy?): URLConnection = MockConnection(u)
            }
        }
    }

    private fun registerMock(url: String, vararg headers: Pair<String, String>) {
        val map = LinkedHashMap<String, String>()
        for ((k, v) in headers) map[k] = v
        MockHttp.responses[url] = map
    }

    private fun htmlNode(bytes: ByteArray): Element {
        return el("#root", false)
    }

    @JvmStatic
    fun main(args: Array<String>) {
        installMockHttp()
        val gateway = object : OtherSettingsGateway {
            override val currentSettings: OtherSettings get() = OtherSettings(recordLogFlag)
        }
        GlobalContext.beans.clear()
        GlobalContext.beans.add(gateway)
        // ---------------- GsonExtensions ----------------
        val fix = MapDeserializerDoubleAsIntFix()
        val fixInputs = listOf(
            "{\"a\":3.0,\"b\":3,\"c\":1.5,\"d\":-1.5,\"e\":true,\"f\":\"s\"}",
            "[1,2.5,-0.5,{\"k\":4.0}]",
            "\"hello\"",
            "3.0",
            "-1.5",
            "null"
        )
        fixInputs.forEachIndexed { i, t ->
            rec("s01_map_fix_read", label(i) + "=" + showValue(fix.read(JsonParser.parseString(t))))
        }
        val dummyCtx = object : JsonDeserializationContext {
            override fun <T> deserialize(json: JsonElement, typeOfT: java.lang.reflect.Type): T {
                throw UnsupportedOperationException("dummy context")
            }
        }
        val deserInputs = listOf("{\"a\":1.0}", "[1]", "\"x\"", "null")
        deserInputs.forEachIndexed { i, t ->
            val out = try {
                showValue(fix.deserialize(JsonParser.parseString(t), Map::class.java, dummyCtx))
            } catch (e: Exception) {
                "throws"
            }
            rec("s02_map_fix_deserialize", label(i) + "=" + out)
        }
        val sd = StringJsonDeserializer()
        val sdInputs = listOf("\"abc\"", "123", "1.5", "true", "null", "{\"k\":1}", "[1,2]")
        sdInputs.forEachIndexed { i, t ->
            rec("s03_string_deserializer", label(i) + "=" + show(sd.deserialize(JsonParser.parseString(t), String::class.java, null)))
        }
        val id = IntJsonDeserializer()
        val idInputs = listOf("5", "-7", "3.9", "-3.9", "true", "\"42\"", "null", "{\"a\":1}", "[1]")
        idInputs.forEachIndexed { i, t ->
            val out = try {
                val v = id.deserialize(JsonParser.parseString(t), Int::class.java, null)
                if (v == null) "<null>" else v.toString()
            } catch (e: Exception) {
                "throws:" + e.javaClass.simpleName
            }
            rec("s04_int_deserializer", label(i) + "=" + out)
        }
        val objTexts = listOf<String?>(
            "{\"a\":2.0,\"b\":2,\"c\":2.5,\"d\":\"x\",\"e\":true,\"g\":[1,2.0],\"h\":{\"k\":3.0}}",
            "{}",
            "{bad",
            null,
            "null"
        )
        objTexts.forEachIndexed { i, t ->
            recResult("s05_from_json_object_map", label(i), GSON.fromJsonObject<Map<String, Any?>>(t))
        }
        val arrInputs = listOf(
            "[{\"a\":\"x\"},{\"b\":\"y\"},null,{\"c\":\"z\"}]",
            "[]",
            "[\"x\",\"y\",null]",
            "[1,",
            "{\"a\":1}",
            null
        )
        arrInputs.forEachIndexed { i, t ->
            if (i == 2) {
                recResult("s06_from_json_array", label(i), GSON.fromJsonArray<String>(t))
            } else {
                recResult("s06_from_json_array", label(i), GSON.fromJsonArray<Map<String, Any?>>(t))
            }
        }
        listOf("{\"a\":1.0}", "{bad").forEachIndexed { i, t ->
            recResult("s07_stream_object", label(i), GSON.fromJsonObject<Map<String, Any?>>(streamOf(t)))
        }
        recResult("s07_stream_object", "c03", GSON.fromJsonObject<Map<String, Any?>>(null as ByteArrayInputStream?))
        recResult("s08_stream_array", "c01", GSON.fromJsonArray<Map<String, Any?>>(streamOf("[{\"a\":\"x\"},null]")))
        recResult("s08_stream_array", "c02", GSON.fromJsonArray<Map<String, Any?>>(streamOf("{\"a\":1}")))
        recResult("s08_stream_array", "c03", GSON.fromJsonArray<Map<String, Any?>>(null as ByteArrayInputStream?))
        val objs = listOf<Any>(
            listOf("a", "b"),
            listOf("a", null, "b"),
            emptyList<String>(),
            listOf(mapOf<String, Any>("k" to 1, "s" to "v"), emptyMap<String, Any>()),
            mapOf<String, Any>("a" to "x", "b" to 2, "c" to mapOf<String, Any>("d" to true, "e" to listOf(1, 2))),
            "hello",
            42
        )
        objs.forEachIndexed { i, v ->
            rec("s09_write_to_output_stream", label(i) + "=" + esc(writeOut(v)))
        }
        val strictTexts = listOf("{\"a\":1}", "{\"a\":1,}", "{'a':1}", "{a:1}", "{bad")
        strictTexts.forEachIndexed { i, t ->
            recResult("s10_strict_gson", label(i), GSON.fromJsonObject<Map<String, Any?>>(t))
            recResult("s10_strict_gson", label(i) + "s", GSONStrict.fromJsonObject<Map<String, Any?>>(t))
        }
        val iv = "{\"n\":1.0,\"d\":2.5,\"x\":\"y\"}"
        recResult("s11_initial_vs_gson", "init", INITIAL_GSON.fromJsonObject<Map<String, Any?>>(iv))
        recResult("s11_initial_vs_gson", "gson", GSON.fromJsonObject<Map<String, Any?>>(iv))

        // ---------------- JsonExtensions ----------------
        val jdoc = "{\"name\":\"阅读\",\"speed\":5,\"rate\":1.5,\"ok\":true,\"no\":false,\"nil\":null,\"arr\":[1,2,{\"k\":\"v\"}],\"nested\":{\"a\":\"b\"},\"strnum\":\"42\",\"strbad\":\"abc\",\"neg\":-3.7,\"obj\":{\"p\":1}}"
        val doc: ReadContext = jsonPath.parse(jdoc)
        listOf("$.name", "$.speed", "$.rate", "$.ok", "$.no", "$.nil", "$.missing", "$.arr[0]", "$.nested.a", "$['name']", "$.arr", "$.nested", "$.obj").forEachIndexed { i, p ->
            rec("s12_read_string", label(i) + " " + p + "=" + show(doc.readString(p)))
        }
        listOf("$.ok", "$.no", "$.nil", "$.missing").forEachIndexed { i, p ->
            rec("s13_read_bool", label(i) + " " + p + "=" + (doc.readBool(p)?.toString() ?: "<null>"))
        }
        listOf("$.speed", "$.rate", "$.neg", "$.strnum", "$.nil", "$.missing", "$['speed']").forEachIndexed { i, p ->
            rec("s14_read_int", label(i) + " " + p + "=" + (doc.readInt(p)?.toString() ?: "<null>"))
        }
        listOf("$.name", "$.ok", "$.strbad").forEachIndexed { i, p ->
            val out = try {
                doc.readInt(p)?.toString() ?: "<null>"
            } catch (e: Exception) {
                "throws"
            }
            rec("s15_read_int_bad", label(i) + " " + p + "=" + out)
        }
        listOf("$.speed", "$.rate", "$.neg", "$.strnum", "$.missing").forEachIndexed { i, p ->
            rec("s16_read_long", label(i) + " " + p + "=" + (doc.readLong(p)?.toString() ?: "<null>"))
        }
        listOf("{\"a\":1,\"b\":[2,3]}", "[1,2]", "{bad", "").forEachIndexed { i, t ->
            val out = try {
                val d = jsonPath.parse(t)
                "ok:" + esc(d.jsonString())
            } catch (e: Exception) {
                "throws"
            }
            rec("s17_parse_and_json_string", label(i) + "=" + out)
        }
        rec("s17_parse_and_json_string", "c05=" + show(doc.readString("$.a..b")))
        val joText = "{\"name\":\"n\",\"num\":5,\"rate\":1.5,\"bool\":true,\"nil\":null,\"obj\":{\"k\":1},\"strnum\":\"42\",\"str\":\"true\",\"pi\":3.14159,\"big\":16777217}"
        val jo: JsonObject = JsonParser.parseString(joText).asJsonObject
        rec("s19_jsonobject_get_string", "name=" + show(jo.getString("name")))
        rec("s19_jsonobject_get_string", "num=" + show(jo.getString("num")))
        rec("s19_jsonobject_get_string", "rate=" + show(jo.getString("rate")))
        rec("s19_jsonobject_get_string", "bool=" + show(jo.getString("bool")))
        rec("s19_jsonobject_get_string", "nil=" + show(jo.getString("nil")))
        rec("s19_jsonobject_get_string", "missing=" + show(jo.getString("missing")))
        rec("s19_jsonobject_get_string", "obj=" + show(jo.getString("obj")))
        rec("s19_jsonobject_get_string", "missingDef=" + show(jo.getString("missing", "def")))
        rec("s19_jsonobject_get_string", "boolDef=" + show(jo.getString("bool", "def")))
        rec("s19_jsonobject_get_string", "numDef=" + show(jo.getString("num", "def")))
        rec("s20_jsonobject_get_int", "num=" + jo.getInt("num"))
        rec("s20_jsonobject_get_int", "rate=" + jo.getInt("rate"))
        rec("s20_jsonobject_get_int", "num9=" + jo.getInt("num", 9))
        rec("s20_jsonobject_get_int", "strnum=" + jo.getInt("strnum"))
        rec("s20_jsonobject_get_int", "missing9=" + jo.getInt("missing", 9))
        rec("s20_jsonobject_get_int", "bool7=" + jo.getInt("bool", 7))
        rec("s20_jsonobject_get_int", "nil3=" + jo.getInt("nil", 3))
        rec("s21_jsonobject_get_float", "num=" + floatBits(jo.getFloat("num")))
        rec("s21_jsonobject_get_float", "rate=" + floatBits(jo.getFloat("rate")))
        rec("s21_jsonobject_get_float", "pi=" + floatBits(jo.getFloat("pi")))
        rec("s21_jsonobject_get_float", "big=" + floatBits(jo.getFloat("big")))
        rec("s21_jsonobject_get_float", "missing=" + floatBits(jo.getFloat("missing")))
        rec("s21_jsonobject_get_float", "missingDef=" + floatBits(jo.getFloat("missing", 2.5f)))
        rec("s21_jsonobject_get_float", "strnum=" + floatBits(jo.getFloat("strnum")))
        rec("s22_jsonobject_get_boolean", "bool=" + boolStr(jo.getBoolean("bool")))
        rec("s22_jsonobject_get_boolean", "num=" + boolStr(jo.getBoolean("num")))
        rec("s22_jsonobject_get_boolean", "missing=" + boolStr(jo.getBoolean("missing")))
        rec("s22_jsonobject_get_boolean", "missingTrue=" + boolStr(jo.getBoolean("missing", true)))
        rec("s22_jsonobject_get_boolean", "nilTrue=" + boolStr(jo.getBoolean("nil", true)))
        rec("s22_jsonobject_get_boolean", "str=" + boolStr(jo.getBoolean("str")))
        // ---------------- InfoMap ----------------
        CacheManager.reset()
        CacheManager.store["infoMap_https://a"] = "{\"k\":\"v\",\"n\":1,\"b\":true,\"o\":{\"x\":\"y\"},\"arr\":[1,2]}"
        val im1 = InfoMap("https://a")
        rec("s23_infomap_load", "a size=" + im1.size + " needSave=" + boolStr(im1.needSave) + " log=" + CacheManager.log.joinToString(","))
        im1.get().forEach { (k, v) -> rec("s23_infomap_load", "a entry " + k + "=" + (if (v == null) "<null>" else v)) }
        CacheManager.reset()
        val im2 = InfoMap("missing")
        rec("s23_infomap_load", "missing size=" + im2.size + " isEmpty=" + boolStr(im2.isEmpty()) + " log=" + CacheManager.log.joinToString(","))
        CacheManager.reset()
        CacheManager.store["infoMap_bad"] = "{bad"
        val im3 = InfoMap("bad")
        rec("s23_infomap_load", "bad size=" + im3.size + " isEmpty=" + boolStr(im3.isEmpty()))
        CacheManager.reset()
        CacheManager.store["infoMap_arr"] = "[1,2]"
        val im4 = InfoMap("arr")
        rec("s23_infomap_load", "arr size=" + im4.size + " isEmpty=" + boolStr(im4.isEmpty()))
        CacheManager.reset()
        CacheManager.store["infoMap_null"] = "null"
        val im5 = InfoMap("null")
        rec("s23_infomap_load", "null size=" + im5.size + " isEmpty=" + boolStr(im5.isEmpty()))

        CacheManager.reset()
        val im = InfoMap("https://m")
        rec("s24_infomap_mutations", "c01 isEmpty=" + boolStr(im.isEmpty()) + " size=" + im.size)
        rec("s24_infomap_mutations", "c02 putA=" + show(im.put("a", "1")))
        rec("s24_infomap_mutations", "c03 putA2=" + show(im.put("a", "2")))
        rec("s24_infomap_mutations", "c04 getA=" + show(im.get("a")) + " getZ=" + show(im.get("z")))
        rec("s24_infomap_mutations", "c05 hasA=" + boolStr(im.containsKey("a")) + " hasZ=" + boolStr(im.containsKey("z")))
        rec("s24_infomap_mutations", "c06 hasVal2=" + boolStr(im.containsValue("2")) + " hasVal9=" + boolStr(im.containsValue("9")))
        im.putAll(mapOf("x" to "1", "y" to "2"))
        rec("s24_infomap_mutations", "c07 size=" + im.size + " keys=" + im.keys.joinToString(",") + " values=" + im.values.joinToString(","))
        rec("s24_infomap_mutations", "c08 entries=" + im.entries.joinToString(",") { it.key + "=" + it.value })
        im.set(mapOf("m" to "z"))
        rec("s24_infomap_mutations", "c09 size=" + im.size + " m=" + show(im.get("m")) + " a=" + show(im.get("a")))
        val srcMap = mutableMapOf("q" to "w")
        im.set(srcMap)
        srcMap["q"] = "changed"
        rec("s24_infomap_mutations", "c10 q=" + show(im.get("q")))
        rec("s24_infomap_mutations", "c11 removeM=" + show(im.remove("m")) + " removeAgain=" + show(im.remove("m")))
        im.clear()
        rec("s24_infomap_mutations", "c12 isEmpty=" + boolStr(im.isEmpty()) + " size=" + im.size)

        CacheManager.reset()
        CacheManager.store["infoMap_https://s"] = "{\"a\":\"1\",\"b\":\"two\"}"
        val ims = InfoMap("https://s")
        ims.save(30, true)
        rec("s25_infomap_save", "c01 needSave=" + boolStr(ims.needSave))
        ims.saveNow()
        rec("s25_infomap_save", "c02 needSave=" + boolStr(ims.needSave) + " log=" + CacheManager.log.joinToString(" || "))
        CacheManager.reset()
        val ims2 = InfoMap("https://s2")
        ims2.put("k", "v")
        ims2.save()
        rec("s25_infomap_save", "c03 needSave=" + boolStr(ims2.needSave))
        ims2.saveNow()
        rec("s25_infomap_save", "c04 needSave=" + boolStr(ims2.needSave) + " log=" + CacheManager.log.joinToString(" || "))
        ims2.save(0, false)
        rec("s25_infomap_save", "c05 needSave=" + boolStr(ims2.needSave))
        ims2.saveNow()
        rec("s25_infomap_save", "c06 needSave=" + boolStr(ims2.needSave) + " log=" + CacheManager.log.joinToString(" || "))

        // ---------------- JsoupExtensions ----------------
        val span = el("span", false, txt(" c "))
        val pNode = el("p", true, txt(" e "), el("b", false, txt("f")), txt(" g "))
        val divNode = el("div", true, txt("  a   b  "), span, txt("  "), el("br", false), el("br", false), txt("d"), pNode)
        val root26 = el("#root", false, divNode, txt("h"))
        rec("s26_textarray_html", "doc=" + arrDisp(root26.textArray()))
        rec("s26_textarray_html", "div=" + arrDisp(divNode.textArray()))

        val xb = el("b", false, txt("world"))
        val xbr = el("br", false)
        val xdiv = el("div", false, txt("block"))
        val xp = el("p", false, txt("para "), el("i", false, txt("it")), txt(" end"))
        val xroot = el("root", false, txt("Hello "), xb, xbr, txt("line2"), xdiv, xp)
        rec("s27_textarray_xml", "doc=" + arrDisp(xroot.textArray()))

        val hpre = tel("pre", false, true, txt(" a  b "))
        val hta = tel("textarea", false, true, txt(" x "))
        val hti = tel("title", false, true, txt(" t "))
        val hroot = el("#root", false, hpre, hta, hti)
        rec("s28_preserve_whitespace", "html=" + arrDisp(hroot.textArray()))
        val xpre = tel("pre", false, false, txt(" a  b "))
        val xcd = cdata(" c  d ")
        val xp2 = el("p", false, txt(" e "), cdata(" f "), txt(" g"))
        val xroot2 = el("root", false, xpre, xcd, xp2)
        rec("s28_preserve_whitespace", "xml=" + arrDisp(xroot2.textArray()))

        val nsroot = el("d:multistatus", false)
        val dresp = el("d:response", false, el("d:href", false, txt("/a")))
        val xresp = el("x:response", false, txt("other"))
        val bother = el("d:other", false).attr("xmlns:y", "DAV:")
        val plain = el("response", false, txt("plain")).attr("xmlns", "DAV:")
        nsroot.addChild(dresp)
        nsroot.addChild(xresp)
        nsroot.addChild(bother)
        nsroot.addChild(plain)
        rec("s29_find_ns", "d=" + nsroot.findNS("response", hashSetOf("d")).joinToString(",") { it.tagName() })
        rec("s29_find_ns", "dx=" + nsroot.findNS("response", hashSetOf("d", "x")).joinToString(",") { it.tagName() })
        rec("s29_find_ns", "DAV=" + nsroot.findNS("response", hashSetOf("DAV")).size.toString())
        rec("s29_find_ns", "href=" + nsroot.findNS("href", hashSetOf("d")).joinToString(",") { it.tagName() })
        rec("s29_find_ns", "self=" + dresp.findNS("response", hashSetOf("d")).joinToString(",") { it.tagName() })
        rec("s29_find_ns", "none=" + nsroot.findNS("missing", hashSetOf("d")).size.toString())
        val nstree = el("d:multistatus", false).attr("xmlns:d", "DAV:").attr("xmlns:x", "urn:x")
        nstree.addChild(el("d:response", false))
        nstree.addChild(el("child", false).attr("xmlns:y", "DAV:").attr("xmlns:z", "urn:q"))
        nstree.addChild(el("root2", false).attr("xmlns", "DAV:"))
        rec("s29_find_ns_prefix", "dav=" + nstree.findNSPrefix("DAV:").sorted().joinToString(","))
        rec("s29_find_ns_prefix", "urnx=" + nstree.findNSPrefix("urn:x").sorted().joinToString(","))
        rec("s29_find_ns_prefix", "urnnone=" + nstree.findNSPrefix("urn:none").sorted().joinToString(","))
        val bugtree = el("root3", false).attr("xmlns:d", "DAV:").attr("id", "DAV:")
        val bugOut = try {
            bugtree.findNSPrefix("DAV:").sorted().joinToString(",")
        } catch (e: Exception) {
            "throws"
        }
        rec("s29_find_ns_prefix", "bug=" + bugOut)

        val listEls = listOf(el("a", false), el("b", false))
        val els = listEls.toElements()
        rec("s30_to_elements", "c01 size=" + els.size + " tags=" + els.joinToString(",") { it.tagName() } + " sameFirst=" + boolStr(els[0] === listEls[0]))

        // ---------------- ImageUtils ----------------
        ImageEvalProbe.reset()
        ImageEvalProbe.handler = { _, js, bindings ->
            when {
                js.startsWith("hex:") -> hexToBytes(js.substring(4))
                js == "echo-result" -> {
                    val r = bindings["result"]
                    if (r is ByteArray) r else throw ClassCastException("result not ByteArray")
                }
                js == "reverse-result" -> {
                    val r = bindings["result"]
                    if (r is ByteArray) r.reversedArray() else throw ClassCastException("result not ByteArray")
                }
                js == "throw" -> throw RuntimeException("boom")
                js == "return-string" -> "abc"
                else -> null
            }
        }
        val bsrc = BookSource()
        bsrc.bookSourceUrl = "https://src"
        bsrc.bookSourceName = "srcname"
        bsrc.coverDecodeJs = "hex:6869"
        bsrc.ruleContent = ContentRule(imageDecode = "hex:000102ff")
        val rss = RssSource()
        rss.sourceUrl = "https://rss"
        rss.sourceName = "rssname"
        rss.coverDecodeJs = "hex:aa"
        val bookObj = Book(name = "b1")

        fun decodeBytesRow(bytes: ByteArray, isCover: Boolean, source: io.legado.app.data.entities.BaseSource?, book: Book?, src: String): String {
            ImageEvalProbe.calls.clear()
            AppLog.clear()
            val out = ImageUtils.decode(src, bytes, isCover, source, book)
            val call = ImageEvalProbe.calls.firstOrNull()
            val bRow = if (call == null) "nobind" else bindingsRow(call.bindings)
            val outDisp = if (out == null) "<null>" else bytesDisp(out)
            return "out=" + outDisp + " calls=" + ImageEvalProbe.calls.size + " logs=" + AppLog.records.size + " " + bRow
        }
        val b1 = byteArrayOf(1, 2)
        rec("s31_decode_bytes", "c01 " + decodeBytesRow(b1, true, bsrc, bookObj, "cover.jpg"))
        rec("s31_decode_bytes", "c02 " + decodeBytesRow(b1, false, bsrc, null, "body.jpg"))
        rec("s31_decode_bytes", "c03 " + decodeBytesRow(b1, false, rss, null, "rss.jpg"))
        rec("s31_decode_bytes", "c04 " + decodeBytesRow(b1, true, rss, null, "rss-cover.jpg"))
        val bsBlank = BookSource()
        bsBlank.bookSourceUrl = "https://blank"
        bsBlank.bookSourceName = "blank"
        rec("s31_decode_bytes", "c05 " + decodeBytesRow(b1, true, bsBlank, null, "a.jpg"))
        bsrc.coverDecodeJs = ""
        rec("s31_decode_bytes", "c06 " + decodeBytesRow(b1, true, bsrc, null, "a.jpg"))
        bsrc.coverDecodeJs = "hex:6869"
        rec("s31_decode_bytes", "c07 " + decodeBytesRow(b1, true, null, null, "a.jpg"))
        bsrc.coverDecodeJs = "echo-result"
        rec("s31_decode_bytes", "c08 " + decodeBytesRow(byteArrayOf(1, 2), true, bsrc, bookObj, "e.jpg"))
        bsrc.coverDecodeJs = "reverse-result"
        rec("s31_decode_bytes", "c09 " + decodeBytesRow(byteArrayOf(1, 2, 3), true, bsrc, null, "r.jpg"))
        bsrc.coverDecodeJs = "throw"
        rec("s31_decode_bytes", "c10 " + decodeBytesRow(b1, true, bsrc, null, "t.jpg"))
        bsrc.coverDecodeJs = "return-null"
        rec("s31_decode_bytes", "c11 " + decodeBytesRow(b1, true, bsrc, null, "n.jpg"))
        bsrc.coverDecodeJs = "return-string"
        rec("s31_decode_bytes", "c12 " + decodeBytesRow(b1, true, bsrc, null, "s.jpg"))
        bsrc.coverDecodeJs = "hex:"
        rec("s31_decode_bytes", "c13 " + decodeBytesRow(b1, true, bsrc, null, "empty.jpg"))
        bsrc.coverDecodeJs = "hex:6869"

        fun streamRow(inputBytes: ByteArray, isCover: Boolean, source: io.legado.app.data.entities.BaseSource?, book: Book?, src: String): String {
            ImageEvalProbe.calls.clear()
            AppLog.clear()
            val input = ByteArrayInputStream(inputBytes)
            val out = ImageUtils.decode(src, input, isCover, source, book)
            val call = ImageEvalProbe.calls.firstOrNull()
            val bRow = if (call == null) "nobind" else bindingsRow(call.bindings)
            val outHex = if (out == null) {
                "<null>"
            } else {
                val h = readAllHex(out)
                if (h.isEmpty()) "<empty>" else h
            }
            return "out=" + outHex + " same=" + boolStr(out === input) + " calls=" + ImageEvalProbe.calls.size + " logs=" + AppLog.records.size + " " + bRow
        }
        rec("s32_decode_stream", "c01 " + streamRow(byteArrayOf(1, 2), true, bsrc, bookObj, "stream.jpg"))
        rec("s32_decode_stream", "c02 " + streamRow(byteArrayOf(1, 2), true, bsBlank, null, "s2.jpg"))
        rec("s32_decode_stream", "c03 " + streamRow(byteArrayOf(1, 2), true, null, null, "s3.jpg"))
        bsrc.coverDecodeJs = "hex:"
        rec("s32_decode_stream", "c04 " + streamRow(byteArrayOf(1, 2), true, bsrc, null, "s4.jpg"))
        bsrc.coverDecodeJs = "throw"
        rec("s32_decode_stream", "c05 " + streamRow(byteArrayOf(1, 2), true, bsrc, null, "s5.jpg"))
        bsrc.coverDecodeJs = "hex:6869"
        rec("s32_decode_stream", "c06 " + streamRow(byteArrayOf(1, 2), true, bsrc, null, "s6.jpg"))
        rec("s32_decode_stream", "c07 " + streamRow(byteArrayOf(1, 2), false, bsrc, null, "s7.jpg"))
        rec("s32_decode_stream", "c08 " + streamRow(byteArrayOf(1, 2), true, rss, null, "s8.jpg"))

        val bsSkip = BookSource()
        rec("s33_skip_decode", "c01=" + boolStr(ImageUtils.skipDecode(bsSkip, true)))
        rec("s33_skip_decode", "c02=" + boolStr(ImageUtils.skipDecode(bsSkip, false)))
        bsSkip.coverDecodeJs = ""
        rec("s33_skip_decode", "c03=" + boolStr(ImageUtils.skipDecode(bsSkip, true)))
        bsSkip.coverDecodeJs = "x"
        rec("s33_skip_decode", "c04=" + boolStr(ImageUtils.skipDecode(bsSkip, true)))
        rec("s33_skip_decode", "c05=" + boolStr(ImageUtils.skipDecode(bsSkip, false)))
        bsSkip.ruleContent = ContentRule(imageDecode = "   ")
        rec("s33_skip_decode", "c06=" + boolStr(ImageUtils.skipDecode(bsSkip, false)))
        bsSkip.ruleContent = ContentRule(imageDecode = "y")
        rec("s33_skip_decode", "c07=" + boolStr(ImageUtils.skipDecode(bsSkip, false)))
        val rsSkip = RssSource()
        rsSkip.coverDecodeJs = "z"
        rec("s33_skip_decode", "c08=" + boolStr(ImageUtils.skipDecode(rsSkip, true)))
        rsSkip.coverDecodeJs = null
        rec("s33_skip_decode", "c09=" + boolStr(ImageUtils.skipDecode(rsSkip, true)))
        rec("s33_skip_decode", "c10=" + boolStr(ImageUtils.skipDecode(null, true)))

        // ---------------- UrlUtil ----------------
        val rrcInputs = listOf("a b", "a/b?c=d&e#f", "%20+(),:;<>@\\|", "中文 名.json", "", "abcXYZ012")
        rrcInputs.forEachIndexed { i, t ->
            rec("s34_replace_reserved_char", label(i) + " in=" + show(t) + " out=" + show(UrlUtil.replaceReservedChar(t)))
        }
        val suffixInputs = listOf<Pair<String, String?>>(
            "http://a.com/file.txt" to null,
            "http://a.com/file.TXT" to null,
            "http://a.com/download.php" to null,
            "http://a.com/path/noext" to null,
            "http://a.com/path/noext" to "",
            "http://a.com/path/noext" to "bin",
            "http://a/b.txt?x=1" to null,
            "http://a/b.txt#frag" to null,
            "http://a/b.txt,{\"k\":1}" to null,
            "http://a/archive.tar.gz" to null,
            "http://a/file." to null,
            "http://a/file.a-b" to null,
            "http://a/file.pdf?x=1#y" to null,
            "no slash.txt" to null,
            "http://a/123" to null,
            "http://a/file.toolongext" to null,
            "http://a/.hidden" to null,
            "http://a/name.abcde" to null
        )
        suffixInputs.forEachIndexed { i, pair ->
            val s = pair.first
            val d = pair.second
            rec("s35_get_suffix", label(i) + " d=" + show(d) + " " + suffixRow(s, d))
        }
        val pathInputs = listOf(
            "http://a.com/file.txt",
            "http://a.com/dir/sub/file.txt",
            "http://a.com/file.TXT",
            "http://a.com/file.txt?x=1",
            "http://a.com/file.txt#f",
            "http://a.com/%E4%B8%AD.txt",
            "ftp://host/file.pdf",
            "not a url"
        )
        pathInputs.forEachIndexed { i, u ->
            rec("s36_get_filename_path", label(i) + " " + fnRowMaybe(u, null, false))
        }
        registerMock("http://u5.test/download.php", "Content-Disposition" to "attachment; filename=\"book.txt\"")
        registerMock("http://u5.test/plain.php", "Content-Disposition" to "attachment; filename=plain.epub")
        registerMock("http://u5.test/star.php", "Content-Disposition" to "attachment; filename*=UTF-8''%E4%B8%AD%E6%96%87.txt")
        registerMock("http://u5.test/both.php", "Content-Disposition" to "attachment; filename=\"fallback.epub\"; filename*=UTF-8''%E4%B8%AD.epub")
        registerMock("http://u5.test/nofn.php", "Content-Disposition" to "attachment; size=12")
        registerMock("http://u5.test/emptycd.php", "Content-Disposition" to "")
        registerMock("http://u5.test/badstar.php", "Content-Disposition" to "attachment; filename*=UTF-8'badtxt")
        registerMock("http://u5.test/spaced.php", "Content-Disposition" to "attachment; filename = \"x.txt\" ")
        registerMock("http://u5.test/loc.php", "Location" to "http://u5.test/real/file.pdf")
        registerMock("http://u5.test/locenc.php", "Location" to "http://u5.test/real/%E4%B8%AD%E6%96%87.pdf")
        registerMock("http://u5.test/locbad.php", "Location" to "http://u5.test/real/page.php")
        registerMock("http://u5.test/both2.php", "Content-Disposition" to "attachment; filename=\"raw.txt\"", "Location" to "http://u5.test/loc.php")
        registerMock("http://u5.test/noheaders.php")
        val headInputs = listOf(
            "http://u5.test/download.php",
            "http://u5.test/plain.php",
            "http://u5.test/star.php",
            "http://u5.test/both.php",
            "http://u5.test/nofn.php",
            "http://u5.test/emptycd.php",
            "http://u5.test/badstar.php",
            "http://u5.test/spaced.php",
            "http://u5.test/loc.php",
            "http://u5.test/locenc.php",
            "http://u5.test/locbad.php",
            "http://u5.test/both2.php",
            "http://u5.test/noheaders.php"
        )
        headInputs.forEachIndexed { i, u ->
            rec("s37_get_filename_head", label(i) + " " + fnRowMaybe(u, null, false))
        }
        rec("s37_get_filename_head", "hdr=" + fnRowMaybe("http://u5.test/download.php", mapOf("X-Test" to "abc", "User-Agent" to "ua"), false))
        rec("s37_get_filename_head", "logon=" + fnRowMaybe("http://u5.test/download.php", null, true))

        fun auRow(u: String, h: Map<String, String>?): String {
            AppLog.clear()
            MockHttp.requestProps.clear()
            val out = UrlUtil.getFileName(AnalyzeUrl(u, h))
            return show(out) + " logs=" + AppLog.records.size + " req=" + MockHttp.requestProps.sorted().joinToString(",")
        }
        rec("s38_get_filename_analyze_url", "c01=" + auRow("http://a.com/x.epub", mapOf("K" to "V")))
        rec("s38_get_filename_analyze_url", "c02=" + auRow("http://u5.test/download.php", mapOf("X-A" to "1")))

        print(render())
    }

    private fun render(): String {
        val sb = StringBuilder()
        sb.append("[")
        var gi = 0
        for ((k, v) in scenarios) {
            if (gi > 0) sb.append(",")
            sb.append("{\"scenario\":\"").append(k).append("\",\"pages\":[")
            for ((pi, t) in v.withIndex()) {
                if (pi > 0) sb.append(",")
                sb.append("{\"text\":\"").append(esc(t)).append("\"}")
            }
            sb.append("]}")
            gi++
        }
        sb.append("]")
        return sb.toString()
    }
}
