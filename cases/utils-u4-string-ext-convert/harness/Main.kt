package io.legado.app.utils

import android.content.res.Configuration
import java.io.ByteArrayInputStream
import java.io.File
import kotlinx.coroutines.delay
import kotlinx.coroutines.runBlocking
import splitties.init.appCtx

/**
 * utils 批 U4 的 JVM golden harness —— 只产证据，不含被测逻辑。
 * 被测 5 文件（上游 pin 2e2c63c3 真身）：StringExtensions / ConvertExtensions /
 * ConfigurationExtensions / TTSCacheUtils / CoroutineExtensions。与 src/scenarios.ts 逐场景逐行同构。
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

    private fun label(i: Int): String = "c" + (i + 1).toString().padStart(2, '0')

    private fun arrShow(items: Array<String>): String = items.size.toString() + ":" + items.joinToString(",") { show(it) }

    private fun boolStr(b: Boolean): String = if (b) "true" else "false"

    private fun hexBytes(bytes: ByteArray): String {
        val sb = StringBuilder()
        for (b in bytes) {
            val h = (b.toInt() and 0xff).toString(16)
            sb.append("0".repeat(2 - h.length)).append(h)
        }
        return sb.toString()
    }

    private fun floatBits(v: Float): String = Integer.toHexString(java.lang.Float.floatToIntBits(v))

    private fun splitLiteralRow(text: String, delims: List<String>, limit: Int): String {
        return try {
            arrShow(text.splitNotBlank(*delims.toTypedArray(), limit = limit))
        } catch (e: Exception) {
            "throws"
        }
    }

    private fun splitRegexRow(text: String, pattern: String, limit: Int): String {
        return try {
            arrShow(text.splitNotBlank(Regex(pattern), limit = limit))
        } catch (e: Exception) {
            "throws"
        }
    }

    private fun ipRow(text: String): String {
        val list = text.parseIpsFromString()
        return if (list == null) "<null>" else list.joinToString(",") { it.hostAddress }
    }

    @JvmStatic
    fun main(args: Array<String>) {
        val trims = listOf<String?>(null, "", "   ", "\t\n", "  abc  ", "\u00a0abc\u3000", "null", "a b")
        for ((i, s) in trims.withIndex()) {
            rec("s01_safe_trim", label(i) + " in=" + show(s) + " out=" + show(s.safeTrim()))
        }
        val kinds = listOf<String?>(
            null, "", "content://x", "CONTENT://x", "file:///a", "FILE://a", "http://a", "HTTPS://a",
            "http://", "data:text/plain;base64,AAAA", "data:image/png;base64,QQ==", "data:text/plain,abc",
            "data:;base64,", " data:x;base64,AA==", "data:x;base64,", "https://evil"
        )
        for ((i, s) in kinds.withIndex()) {
            rec("s02_kind_predicates", label(i) + " in=" + show(s) + " content=" + boolStr(s.isContentScheme()) +
                " uri=" + boolStr(s.isUri()) + " abs=" + boolStr(s.isAbsUrl()) + " data=" + boolStr(s.isDataUrl()))
        }
        val jsons = listOf<String?>(
            null, "", "{}", "[]", "{a}", "[1]", "  {}  ", "\u00a0[1]\u3000", "<a>", " <a> ", "<>", "<a",
            "a<b>", "{}x", "[1][2]", "{\"a\":1}", "null", "\n{}\n", "\t{\n}\n", " { } ", "]", "{", "<>"
        )
        for ((i, s) in jsons.withIndex()) {
            rec("s03_json_predicates", label(i) + " in=" + show(s) + " json=" + boolStr(s.isJson()) +
                " obj=" + boolStr(s.isJsonObject()) + " arr=" + boolStr(s.isJsonArray()) + " xml=" + boolStr(s.isXml()))
        }
        val trues = listOf<String?>(
            null, "", "   ", "null", " null ", "false", "FALSE", "False", "no", "No", "not", "NOT",
            "0", "0.0", "0.00", "0a0", "0 0", "1", "true", "yes", "abc", "  false  ", "f", "n", "no\n"
        )
        for ((i, s) in trues.withIndex()) {
            rec("s04_is_true", label(i) + " in=" + show(s) + " f=" + boolStr(s.isTrue(false)) + " t=" + boolStr(s.isTrue(true)))
        }
        val hexes = listOf("", "0", "09afAF", "g", "12 3", "0x10", "\u00c4", "ABCDEF", "abcDEF0123")
        for ((i, s) in hexes.withIndex()) {
            rec("s05_is_hex", label(i) + " in=" + show(s) + " out=" + boolStr(s.isHex()))
        }
        run {
            val cases = listOf(
                Triple("a,,b,", listOf(","), listOf(0, 1, 2, 3)),
                Triple(" a , b ", listOf(","), listOf(0, 2)),
                Triple("a\nb\n\nc", listOf("\n"), listOf(0, 2)),
                Triple("a,b;c", listOf(",", ";"), listOf(0, 2)),
                Triple("a||b||", listOf("||"), listOf(0, 2)),
                Triple("", listOf(","), listOf(0)),
                Triple(",,,", listOf(","), listOf(0)),
                Triple("  x  ", listOf(","), listOf(0, -1))
            )
            var idx = 0
            for ((text, delims, limits) in cases) {
                for (limit in limits) {
                    rec("s06_split_literal", label(idx) + " in=" + show(text) + " delims=" +
                        delims.joinToString("|") { esc(it) } + " limit=" + limit + " => " +
                        splitLiteralRow(text, delims, limit))
                    idx++
                }
            }
        }
        run {
            val cases = listOf(
                Triple("a,,b,", ",", listOf(0, 1, 2)),
                Triple(" a , b ", "[,;]", listOf(0, 2)),
                Triple("a,b;c", "[,;]", listOf(0)),
                Triple(" a\u00a0,\u3000b ", ",", listOf(0)),
                Triple("abc", ",", listOf(0, 1)),
                Triple("a---b--c", "-+", listOf(0, 2)),
                Triple("", ",", listOf(0))
            )
            var idx = 0
            for ((text, pat, limits) in cases) {
                for (limit in limits) {
                    rec("s07_split_regex", label(idx) + " in=" + show(text) + " re=" + show(pat) +
                        " limit=" + limit + " => " + splitRegexRow(text, pat, limit))
                    idx++
                }
            }
        }
        val mems = listOf<String?>(null, "", "abc", "中文", "a\uD83D\uDE00b")
        for ((i, s) in mems.withIndex()) {
            rec("s08_memory_size", label(i) + " in=" + show(s) + " out=" + s.memorySize())
        }
        val chs = listOf("abc", "中文", "abc中", "，", "", "一", "\u4e00", "\u9fa5", "\u9fa6")
        for ((i, s) in chs.withIndex()) {
            rec("s09_is_chinese", label(i) + " in=" + show(s) + " out=" + boolStr(s.isChinese()))
        }
        val arrs = listOf("abc", "中文", "a\uD83D\uDE00b", "\uD83D\uDE00", "", "ab\uD83D", "\uDE00x")
        for ((i, s) in arrs.withIndex()) {
            rec("s10_to_string_array", label(i) + " in=" + show(s) + " out=" + arrShow(s.toStringArray()))
        }
        val escs = listOf("", "abc", "a.b*c+d?e^f\$g|h\\i", "[](){}", "中文.+")
        for ((i, s) in escs.withIndex()) {
            rec("s11_escape_regex", label(i) + " in=" + show(s) + " out=" + show(s.escapeRegex()))
        }
        val encs = listOf("", "abcXYZ09_.-~", "a b", "中文", "\uD83D\uDE00", "%", "#", "?",
            "!\$&'()*+,;=:@/?", "\n", "a#b?c d", "\u00e9")
        for ((i, s) in encs.withIndex()) {
            rec("s12_encode_uri", label(i) + " in=" + show(s) + " out=" + show(s.encodeURI()))
        }
        val fns = listOf("", "abc", "a\\b/c:d*e?f\"g<h>i|j", "书籍:第1章?.txt", "nochange")
        for ((i, s) in fns.withIndex()) {
            rec("s13_normalize_file_name", label(i) + " in=" + show(s) + " out=" + show(s.normalizeFileName()))
        }
        val esjs = listOf("", "abc", "a\\b", "\"quote\"", "'single'", "line1\nline2\r\nend",
            "tab\there", "u\u2028v\u2029w", "\\n literal")
        for ((i, s) in esjs.withIndex()) {
            rec("s14_escape_for_js", label(i) + " in=" + show(s) + " out=" + show(s.escapeForJs()))
        }
        val qrjs = listOf("", "abc", "\\", "a\\b", "\\\\", "a\nb")
        for ((i, s) in qrjs.withIndex()) {
            rec("s15_quote_replacement_js", label(i) + " in=" + show(s) + " out=" + show(s.quoteReplacementJs()))
        }
        val ips = listOf("127.0.0.1", " 127.0.0.1 , 10.0.0.2 ", "127.0.0.1, bad host, 10.0.0.3",
            " , ", "", "bad host", "127.0.0.1, bad host", "0.0.0.0,255.255.255.255")
        for ((i, s) in ips.withIndex()) {
            rec("s16_parse_ips", label(i) + " in=" + show(s) + " out=" + ipRow(s))
        }

        val intObjs = listOf<Any>("123", "-45", "+7", " 12", "12 ", "12.5", "abc", "", "2147483647",
            "-2147483648", "2147483648", "0x10", "0012", "-0", "1e3", "NaN", 123, -5, 0, 12.5, true, false)
        for ((i, o) in intObjs.withIndex()) {
            rec("s20_to_int_obj", label(i) + " in=" + show(o.toString()) + " out=" + ConvertUtils.toInt(o))
        }
        val byteCases = listOf(
            intArrayOf(), intArrayOf(0), intArrayOf(1), intArrayOf(0x7f), intArrayOf(0x80), intArrayOf(0xff),
            intArrayOf(1, 2), intArrayOf(1, 2, 3, 4), intArrayOf(0xff, 0xff, 0xff, 0xff),
            intArrayOf(0x00, 0x01, 0x02, 0x03), intArrayOf(1, 2, 3, 4, 5),
            intArrayOf(0x80, 0, 0, 0), intArrayOf(0xff, 0xff, 0xff, 0x7f)
        )
        for ((i, a) in byteCases.withIndex()) {
            val bytes = ByteArray(a.size) { a[it].toByte() }
            rec("s21_to_int_bytes", label(i) + " in=" + hexBytes(bytes) + " out=" + ConvertUtils.toInt(bytes))
        }
        val floatObjs = listOf<Any>("1.5", "-2", " 3.25f ", "abc", "NaN", "Infinity", "-Infinity", "+Infinity",
            "1e3", "0.1", "3.4028235e38", "1e39", "1.4e-45", "", "0x1.0p0", "0x1.8p1", "-0.0", 2.5, 1)
        for ((i, o) in floatObjs.withIndex()) {
            rec("s22_to_float_obj", label(i) + " in=" + show(o.toString()) + " bits=" + floatBits(ConvertUtils.toFloat(o)))
        }
        run {
            val a1: Array<Any> = arrayOf("a", "b")
            val a2: Array<Any> = arrayOf()
            val a3: Array<Any> = arrayOf(1, 2.5, true)
            val a4: Array<Any> = arrayOf("x")
            val a5: Array<Any> = arrayOf("中", 3)
            rec("s23_to_string_objects", "c01=" + show(ConvertUtils.toString(a1, ",")))
            rec("s23_to_string_objects", "c02=" + show(ConvertUtils.toString(a2, ",")))
            rec("s23_to_string_objects", "c03=" + show(ConvertUtils.toString(a3, "|")))
            rec("s23_to_string_objects", "c04=" + show(ConvertUtils.toString(a4, "")))
            rec("s23_to_string_objects", "c05=" + show(ConvertUtils.toString(a5, "=>")))
        }
        val sizes = listOf(0L, -1L, -1024L, 1L, 999L, 1023L, 1024L, 1025L, 1536L, 2048L, 1048575L,
            1048576L, 1572864L, 1073741824L, 10737418240L, 1099511627775L, 1099511627776L)
        for ((i, n) in sizes.withIndex()) {
            rec("s24_format_file_size", label(i) + " in=" + n + " out=" + show(ConvertUtils.formatFileSize(n)))
        }
        run {
            val cases = listOf(
                Triple("a\nb\nc", "utf-8", "utf-8"),
                Triple("a\n\n", "utf-8", "utf-8"),
                Triple("", "utf-8", "utf-8"),
                Triple("a", "utf-8", "utf-8"),
                Triple("a\r\nb\rc\n", "utf-8", "utf-8"),
                Triple("中文\n行", "utf-8", "utf-8")
            )
            for ((i, c) in cases.withIndex()) {
                val bytes = c.first.toByteArray(Charsets.UTF_8)
                val stream = ByteArrayInputStream(bytes)
                rec("s25_stream_to_string", label(i) + " in=" + hexBytes(bytes) + " cs=" + c.second + " out=" +
                    show(ConvertUtils.toString(stream, c.third)))
            }
        }
        val hexInts = listOf(0, 15, 16, 255, 256, 4096, -1, -2147483648, 2147483647, -559038737)
        for ((i, n) in hexInts.withIndex()) {
            rec("s26_hex_string", label(i) + " in=" + n + " out=" + n.hexString)
        }

        val modes = listOf(0x00, 0x01, 0x10, 0x20, 0x30, 0x11, 0x21, 0x2f, 0x31, 0xff)
        for ((i, m) in modes.withIndex()) {
            rec("s30_is_night_mode", label(i) + " uiMode=" + m + " out=" + boolStr(Configuration(m).isNightMode))
        }
        appCtx.resources.configuration = Configuration(0x21)
        val sc1 = sysConfiguration
        rec("s31_sys_configuration", "c01=uiMode=" + sc1.uiMode + " night=" + boolStr(sc1.isNightMode))
        appCtx.resources.configuration = Configuration(0x10)
        val sc2 = sysConfiguration
        rec("s31_sys_configuration", "c02=uiMode=" + sc2.uiMode + " night=" + boolStr(sc2.isNightMode))

        FileUtils.calls.clear()
        appCtx.externalCacheDir = File("/cache-ext")
        appCtx.cacheDir = File("/cache-int")
        TTSCacheUtils.clearTtsCache()
        rec("s40_clear_tts_cache", "c01=external=>" + FileUtils.calls.joinToString(";"))
        FileUtils.calls.clear()
        appCtx.externalCacheDir = null
        TTSCacheUtils.clearTtsCache()
        rec("s40_clear_tts_cache", "c02=fallback=>" + FileUtils.calls.joinToString(";"))

        runBlocking {
            val v1 = withTimeoutAsync(5000L) { delay(5L); "ok" }
            rec("s50_with_timeout_async", "c01=success=>" + show(v1))
            val v2 = withTimeoutAsync(5000L) { "instant" }
            rec("s50_with_timeout_async", "c02=instant=>" + show(v2))
            val v3 = try {
                withTimeoutAsync(30L) { delay(400L); "late" }
                "no-timeout"
            } catch (e: TimeoutCancellationException) {
                "timeout=>" + esc(e.message ?: "")
            }
            rec("s50_with_timeout_async", "c03=" + v3)
        }
        runBlocking {
            val v4 = withTimeoutOrNullAsync(5000L) { delay(5L); "v" }
            rec("s51_with_timeout_or_null", "c01=" + show(v4))
            val v5 = withTimeoutOrNullAsync(30L) { delay(400L); "late" }
            rec("s51_with_timeout_or_null", "c02=" + show(v5))
        }
        val te = TimeoutCancellationException("Timed out waiting for 30 ms")
        rec("s52_timeout_exception", "cls=" + te::class.simpleName + " msg=" + show(te.message))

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
