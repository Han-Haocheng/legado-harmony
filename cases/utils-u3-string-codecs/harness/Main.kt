package io.legado.app.utils

import android.graphics.Color
import android.net.Uri
import android.util.Base64
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.InputStream
import java.util.Base64 as JBase64
import java.util.zip.GZIPOutputStream

/**
 * utils 批 U3 的 JVM golden harness —— 只产证据，不含被测逻辑。
 * 被测 6 文件（上游 pin 2e2c63c3 真身）：StringUtils / EncoderUtils / InputStreamExtensions /
 * JsURL / IntentType / RandomColor。与 src/scenarios.ts 逐场景逐行同构。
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

    private fun hex(bytes: ByteArray): String {
        val sb = StringBuilder()
        for (b in bytes) {
            val h = (b.toInt() and 0xff).toString(16)
            sb.append("0".repeat(2 - h.length)).append(h)
        }
        return sb.toString()
    }

    private fun bytes(s: String): ByteArray = s.toByteArray(Charsets.UTF_8)

    private fun label(i: Int): String = "c" + (i + 1).toString().padStart(2, '0')

    private fun gzipBase64(text: String): String {
        val bos = ByteArrayOutputStream()
        GZIPOutputStream(bos).use { it.write(bytes(text)) }
        return Base64.encodeToString(bos.toByteArray(), Base64.NO_WRAP)
    }

    private fun resultShow(r: Result<String>): String =
        r.fold(onSuccess = { "success=" + show(it) }, onFailure = { "failure" })

    private fun urlFields(u: JsURL): String {
        val params = u.searchParams
        val p = if (params == null) "<null>" else params.entries.sortedBy { it.key }
            .joinToString("&") { esc(it.key) + "=" + esc(it.value) }
        return "host=" + show(u.host) + "|origin=" + show(u.origin) + "|path=" + show(u.pathname) + "|params=" + show(if (params == null) null else p)
    }

    private fun urlRow(url: String): String {
        return try {
            "out=" + urlFields(JsURL(url))
        } catch (e: Exception) {
            "throws"
        }
    }

    private fun urlBaseRow(url: String, base: String): String {
        return try {
            "out=" + urlFields(JsURL(url, base))
        } catch (e: Exception) {
            "throws"
        }
    }

    private fun render(): String {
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
        return sb.toString()
    }

    @JvmStatic
    fun main(args: Array<String>) {
        // s01 halfToFull
        for ((i, input) in listOf("abc 123", "", "中文", "~!@", "　", "AZ~").withIndex()) {
            rec("s01_half_to_full", label(i) + "=in=" + show(input) + " out=" + show(StringUtils.halfToFull(input)))
        }
        // s02 fullToHalf
        for ((i, input) in listOf("ＡＢＣ　１２３", "中文", "", "ａｂｃ！").withIndex()) {
            rec("s02_full_to_half", label(i) + "=in=" + show(input) + " out=" + show(StringUtils.fullToHalf(input)))
        }
        // s03 toFirstCapital
        for ((i, input) in listOf("hello", "Hello world", "1abc", "中文abc", "é").withIndex()) {
            rec("s03_to_first_capital", label(i) + "=in=" + show(input) + " out=" + show(StringUtils.toFirstCapital(input)))
        }
        // s04 chineseNumToInt
        for ((i, input) in listOf("一零二五", "一千零二十五", "一千二", "十二", "一百二十三", "五万", "三亿", "abc", "两千零五").withIndex()) {
            rec("s04_chinese_num_to_int", label(i) + "=in=" + show(input) + " out=" + StringUtils.chineseNumToInt(input))
        }
        // s05 stringToInt
        for ((i, input) in listOf("123", " 12 3 ", "１２３", "一百二十三", "-42", "abc", "").withIndex()) {
            rec("s05_string_to_int", label(i) + "=in=" + show(input) + " out=" + StringUtils.stringToInt(input))
        }
        rec("s05_string_to_int", "c08=in=<null> out=" + StringUtils.stringToInt(null))
        // s06 isContainNumber
        for ((i, input) in listOf("abc123", "abc", "", "１２３").withIndex()) {
            rec("s06_contain_number", label(i) + "=in=" + show(input) + " out=" + StringUtils.isContainNumber(input))
        }
        // s07 isNumeric
        for ((i, input) in listOf("123", "-123", "+123", "12a", "", "１２３", "123\n").withIndex()) {
            rec("s07_numeric", label(i) + "=in=" + show(input) + " out=" + StringUtils.isNumeric(input))
        }
        // s08 wordCountFormat(Int)
        for ((i, words) in listOf(0, -5, 500, 10000, 10001, 15000, 20000, 12345, 16777217).withIndex()) {
            rec("s08_word_count_int", label(i) + "=in=" + words + " out=" + show(StringUtils.wordCountFormat(words)))
        }
        // s09 wordCountFormat(String?)
        for ((i, input) in listOf("123", "15000", "abc", "", "１２３", "10000", "-123").withIndex()) {
            rec("s09_word_count_str", label(i) + "=in=" + show(input) + " out=" + show(StringUtils.wordCountFormat(input)))
        }
        rec("s09_word_count_str", "c08=in=<null> out=" + show(StringUtils.wordCountFormat(null)))
        // s10 trim
        for ((i, input) in listOf(" a b ", "　全角　", "", "   ", "\tabc\n", "\u0000a").withIndex()) {
            rec("s10_trim", label(i) + "=in=" + show(input) + " out=" + show(StringUtils.trim(input)))
        }
        // s11 repeat
        for ((i, pair) in listOf("ab" to 3, "" to 5, "x" to 1, "y" to 0, "z" to -1).withIndex()) {
            rec("s11_repeat", label(i) + "=in=" + show(pair.first) + "x" + pair.second + " out=" + show(StringUtils.repeat(pair.first, pair.second)))
        }
        // s12 removeUTFCharacters
        for ((i, input) in listOf("\\u4e2d\\u6587", "no-escape", "\\u0041", "\\uZZZZ", "\\u00e9").withIndex()) {
            rec("s12_remove_utf", label(i) + "=in=" + show(input) + " out=" + show(StringUtils.removeUTFCharacters(input)))
        }
        rec("s12_remove_utf", "c06=in=<null> out=" + show(StringUtils.removeUTFCharacters(null)))
        // s13 compress (upstream: captures 10-byte header only)
        for ((i, input) in listOf("hello", "中文字符串 abc", StringUtils.repeat("repeat-", 32), "").withIndex()) {
            val compressed = StringUtils.compress(input)
            val b64len = compressed.map { it.length }.getOrDefault(-1)
            val roundtrip = compressed.fold(
                onSuccess = { c -> if (StringUtils.unCompress(c).isSuccess) "success" else "failure" },
                onFailure = { "skip" }
            )
            rec("s13_gzip_roundtrip", label(i) + "=in=" + show(input) + " compressed=" + (if (compressed.isSuccess) "success" else "failure") +
                " b64len=" + b64len + " b64=" + show(compressed.getOrDefault("")) + " roundtrip=" + roundtrip)
        }
        // s14 dateConvert
        for ((i, pair) in listOf(
            "2020-01-01 00:00" to "yyyy-MM-dd HH:mm",
            "1999-12-31 00:00" to "yyyy-MM-dd HH:mm",
            "not-a-date" to "yyyy-MM-dd HH:mm",
            "2020-01-01 15:30" to "yyyy-MM-dd HH:mm"
        ).withIndex()) {
            rec("s14_date_convert", label(i) + "=in=" + show(pair.first) + " pattern=" + pair.second + " out=" + show(StringUtils.dateConvert(pair.first, pair.second)))
        }
        // s15 formatFriendlyDate
        for ((i, pair) in listOf("2020-01-01" to "yyyy-MM-dd", "2025-06-15" to "yyyy-MM-dd", "not-a-date" to "yyyy-MM-dd").withIndex()) {
            rec("s15_format_friendly_date", label(i) + "=in=" + show(pair.first) + " pattern=" + pair.second + " out=" + show(StringUtils.formatFriendlyDate(pair.first, pair.second)))
        }
        // s16 unCompress (valid gzip round-trip + invalid inputs)
        for ((i, text) in listOf("hello", "中文字符串 abc", StringUtils.repeat("gzip-", 40), "").withIndex()) {
            rec("s16_uncompress_valid", label(i) + "=plain=" + show(text) + " out=" + resultShow(StringUtils.unCompress(gzipBase64(text))))
        }
        for ((i, raw) in listOf("not base64!!", "aGVsbG8=", "", "H4sIAAAAAAAA/w==", "!!!!").withIndex()) {
            rec("s16_uncompress_invalid", label(i) + "=raw=" + show(raw) + " out=" + resultShow(StringUtils.unCompress(raw)))
        }
        // s17 base64Encode(String, flags)
        for ((i, pair) in listOf(
            "hello" to 2, "hello" to 0, "hello" to 1, "hello" to 8, "??>>" to 8, "??>>" to 2,
            StringUtils.repeat("a", 100) to 0, StringUtils.repeat("a", 100) to 4,
            StringUtils.repeat("a", 100) to 2, StringUtils.repeat("a", 100) to 6, "" to 2, "中文" to 2
        ).withIndex()) {
            rec("s17_base64_encode_text", label(i) + "=in=" + show(pair.first) + " flags=" + pair.second + " out=" + show(EncoderUtils.base64Encode(pair.first, pair.second)))
        }
        // s18 base64Encode(ByteArray, flags)
        run {
            val all = ByteArray(256) { it.toByte() }
            val cases = listOf(all to 2, all to 0, all to 8, all to 1, bytes("hello") to 2, ByteArray(0) to 0)
            for ((i, pair) in cases.withIndex()) {
                rec("s18_base64_encode_bytes", label(i) + "=bytes=" + hex(pair.first) + " len=" + pair.first.size + " flags=" + pair.second + " out=" + show(EncoderUtils.base64Encode(pair.first, pair.second)))
            }
        }
        // s19 base64DecodeToByteArray
        for ((i, pair) in listOf(
            "aGVsbG8=" to 0, "aGVsbG8=" to 2, "aGVsbG8=\n" to 0, "aGVsbG8=\r\n" to 2,
            "Pz8-Pg==" to 8, "5Lit5paH" to 2, "" to 0, "a" to 0, "!!!!" to 0, "aGVsbG8" to 0, "aGVsbG8==" to 0
        ).withIndex()) {
            val out = try { "hex=" + hex(EncoderUtils.base64DecodeToByteArray(pair.first, pair.second)) } catch (e: Exception) { "throws" }
            rec("s19_base64_decode_bytes", label(i) + "=in=" + show(pair.first) + " flags=" + pair.second + " out=" + out)
        }
        // s20 base64Decode(String, flags)
        for ((i, pair) in listOf("aGVsbG8=" to 0, "5Lit5paH" to 2, "!!" to 0, "" to 0, "YQ==" to 0).withIndex()) {
            val out = try { show(EncoderUtils.base64Decode(pair.first, pair.second)) } catch (e: Exception) { "throws" }
            rec("s20_base64_decode_text", label(i) + "=in=" + show(pair.first) + " flags=" + pair.second + " out=" + out)
        }
        // s21 base64 round-trip
        run {
            val patterns = listOf(ByteArray(256) { it.toByte() }, bytes("hello"), bytes("中文"), ByteArray(0))
            for ((i, orig) in patterns.withIndex()) {
                val enc = EncoderUtils.base64Encode(orig, 2)
                val back = EncoderUtils.base64DecodeToByteArray(enc, 2)
                val same = hex(back) == hex(orig)
                rec("s21_base64_roundtrip", label(i) + "=orig=" + hex(orig) + " enc=" + show(enc) + " back=" + hex(back) + " same=" + same)
            }
        }
        // s22 InputStream.isJson
        run {
            val inputs = listOf(
                "{}", "[]", "{ }", " {} ", "[1,2]", "{bad", "abc", "", "   ",
                "{" + " ".repeat(200) + "}", "[" + " ".repeat(300) + "]",
                "{\"a\":\"" + "x".repeat(300) + "\"}",
                "[" + "0,".repeat(100) + "0]",
                "x".repeat(300) + "}",
                "{" + " ".repeat(120) + "}"
            )
            for ((i, input) in inputs.withIndex()) {
                rec("s22_is_json", label(i) + "=len=" + input.length + " out=" + ByteArrayInputStream(bytes(input)).isJson())
            }
        }
        // s23 null stream isJson
        run {
            val s: InputStream? = null
            rec("s23_is_json_null", "c01=out=" + s.isJson())
        }
        // s24 contains
        for ((i, pair) in listOf(
            "hello world" to "world", "hello world" to "xyz", "abc123def" to "\\d+",
            "abc" to "^abc$", "line1\nline2" to "line2", "" to "a", "中文测试" to "测试",
            "aaab" to "a{2,}b", "abc" to "[A-Z]+"
        ).withIndex()) {
            rec("s24_stream_contains", label(i) + "=in=" + show(pair.first) + " pat=" + show(pair.second) + " out=" + ByteArrayInputStream(bytes(pair.first)).contains(pair.second))
        }
        // s25 null stream contains
        run {
            val s: InputStream? = null
            rec("s25_stream_contains_null", "c01=out=" + s.contains("x"))
        }
        // s26 JsURL full
        for ((i, url) in listOf(
            "https://example.com/path/to?x=1&y=2",
            "http://example.com:8080/a/b?q=hello%20world&plus=a+b&empty=",
            "https://example.com",
            "https://example.com/a?b=1=2&c=%E4%B8%AD%E6%96%87",
            "file://localhost/tmp/a.txt",
            "ftp://user@host.example:21/dir/file",
            "http://example.com/path",
            "http://example.com/?a=1",
            "http://example.com/path?",
            "http://example.com/path?a",
            "http://example.com/path?a=%ZZ",
            "not a url",
            "https://example.com/a/b?x=1&x=2"
        ).withIndex()) {
            rec("s26_jsurl_full", label(i) + "=in=" + show(url) + " " + urlRow(url))
        }
        // s27 JsURL base
        for ((i, pair) in listOf(
            "b?z=9" to "https://example.com/a/c",
            "/root?k=v" to "https://example.com/a/c?old=1",
            "?q=2" to "https://example.com/a/c?old=1",
            "http://other.org/x?p=1" to "https://example.com/a/c",
            "c" to "https://example.com/a",
            "c" to "https://example.com:8443/a/b"
        ).withIndex()) {
            rec("s27_jsurl_base", label(i) + "=rel=" + show(pair.first) + " base=" + show(pair.second) + " " + urlBaseRow(pair.first, pair.second))
        }
        // s28 IntentType.from(path)
        run {
            val paths = listOf<String?>(
                "a/b/c.mp3", "a/b/c.m4a", "a/b/c.mp4", "c.3gp", "c.MP3", "img.JPG", "a.txt", "a.json",
                "a.log", "a.apk", "a.tar.gz", "noext", "dir/", "file.", "a.b/c", "/", "c.mid", "c.xmf",
                "c.ogg", "c.wav", "c.gif", "c.png", "c.jpeg", "c.bmp", null
            )
            for ((i, path) in paths.withIndex()) {
                rec("s28_intent_type", label(i) + "=in=" + show(path) + " out=" + show(IntentType.from(path)))
            }
        }
        // s29 IntentType.from(Uri) / from(File)
        run {
            rec("s29_intent_type_uri_file", "c01=uri=" + show("content://x/a.mp3") + " out=" + show(IntentType.from(Uri("content://x/a.mp3"))))
            rec("s29_intent_type_uri_file", "c02=uri=" + show("https://x/y.PNG?z=1") + " out=" + show(IntentType.from(Uri("https://x/y.PNG?z=1"))))
            rec("s29_intent_type_uri_file", "c03=file=" + show("/storage/a.txt") + " out=" + show(IntentType.from(File("/storage/a.txt"))))
            rec("s29_intent_type_uri_file", "c04=file=" + show("/storage/a.MP4") + " out=" + show(IntentType.from(File("/storage/a.MP4"))))
        }
        // s30 RandomColor
        run {
            val combos = listOf(
                listOf(255, 80, 200, 200), listOf(0, 0, 255, 100), listOf(300, -10, 300, 100),
                listOf(-5, 100, 150, 100), listOf(128, 0, 255, 100), listOf(10, 200, 300, 100),
                listOf(10, -5, -1, 1), listOf(999999, 80, 200, 50)
            )
            for ((i, c) in combos.withIndex()) {
                val alpha = c[0]; val lower = c[1]; val upper = c[2]; val samples = c[3]
                val prefix = label(i) + "=a=" + alpha + " l=" + lower + " u=" + upper
                try {
                    val rc = RandomColor(alpha, lower, upper)
                    val effA = if (alpha > 255) 255 else if (alpha < 0) 0 else alpha
                    val effL = if (lower < 0) 0 else lower
                    val effU = if (upper > 255) 255 else upper
                    var alphaOk = true; var rangeOk = true; var buildThrows = false
                    try {
                        repeat(samples) {
                            val color = rc.build()
                            val a = (color ushr 24) and 0xff
                            val r = (color ushr 16) and 0xff
                            val g = (color ushr 8) and 0xff
                            val b = color and 0xff
                            if (a != effA) alphaOk = false
                            if (r < effL || r > effU || g < effL || g > effU || b < effL || b > effU) rangeOk = false
                        }
                    } catch (e: Exception) { buildThrows = true }
                    rec("s30_random_color", prefix + " alphaOk=" + alphaOk + " rangeOk=" + rangeOk + " buildThrows=" + buildThrows)
                } catch (e: Exception) {
                    rec("s30_random_color", prefix + " ctorThrows=true")
                }
            }
        }
        // s31 RandomColor default ctor
        run {
            val rc = RandomColor()
            var alphaOk = true; var rangeOk = true
            repeat(200) {
                val color = rc.build()
                if (((color ushr 24) and 0xff) != 255) alphaOk = false
                val r = (color ushr 16) and 0xff; val g = (color ushr 8) and 0xff; val b = color and 0xff
                if (r < 80 || r > 200 || g < 80 || g > 200 || b < 80 || b > 200) rangeOk = false
            }
            rec("s31_random_color_default", "c01=a=255 l=80 u=200 alphaOk=" + alphaOk + " rangeOk=" + rangeOk)
        }
        print(render())
    }
}
