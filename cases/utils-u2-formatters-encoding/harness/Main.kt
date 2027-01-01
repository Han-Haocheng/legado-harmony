package io.legado.app.utils

import io.legado.app.domain.gateway.BookExportSettingsGateway
import io.legado.app.domain.model.settings.BookExportSettings
import org.koin.core.context.GlobalContext
import java.io.PrintWriter

/**
 * utils 批 U2 的 JVM golden harness —— 只产证据，不含被测逻辑。
 *
 * 被测 6 文件（上游 pin 2e2c63c3 真身）：
 *   ReadRecordTimeFormatter.formatReadDuration / TimeUtils.toTimeAgo / ThrowableExtensions.stackTraceStr+asIOException /
 *   Utf8BomUtils.* / UuidExtensions.nameUuidFromBytes / CustomExportUtils.enableCustomExport+verificationField
 * 场景 11 个（s01–s11）；行文本全部 ASCII（esc 把 >=0x7f 的 code unit 转 \uXXXX），
 * 与 src/scenarios.ts 逐行同构。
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

    /** 行文本/JSON 字符串统一的 ASCII 转义：\ → \\，" → \"，<0x20 或 >=0x7f 的 code unit → \uXXXX。 */
    private fun esc(s: String): String {
        val out = StringBuilder()
        for (c in s) {
            val code = c.code
            when {
                code == 0x5c -> out.append("\\\\")
                code == 0x22 -> out.append("\\\"")
                code < 0x20 || code >= 0x7f -> out.append("\\u").append(hex4(code))
                else -> out.append(c)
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

    private fun bin(vararg values: Int): ByteArray = ByteArray(values.size) { values[it].toByte() }

    private class FakeThrowable(
        private val stackText: String,
        message: String?,
        private val loc: String?
    ) : RuntimeException(message) {
        override fun printStackTrace(s: PrintWriter) {
            s.print(stackText)
        }
        override fun getLocalizedMessage(): String? = loc
    }

    private class FakeGateway(override var currentSettings: BookExportSettings) : BookExportSettingsGateway

    private fun setExport(enabled: Boolean, type: Int) {
        GlobalContext.get().gateway = FakeGateway(BookExportSettings(enableCustomExport = enabled, exportType = type))
    }

    private fun bomBytesRow(label: String, input: ByteArray): String {
        val out = Utf8BomUtils.removeUTF8BOM(input)
        return label + "=len=" + out.size + " hex=" + hex(out) + " same=" + (out === input)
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
        // s01 formatReadDuration
        run {
            val values = longArrayOf(
                0L, 1L, 999L, 1000L, 59000L, 60000L, 61000L, 3599000L, 3600000L, 3661000L,
                86399000L, 86400000L, 90000000L, 90061000L, 9L * 86400000L + 5L * 3600000L + 7L * 60000L + 11000L,
                -1L, -90061000L, -86400000L, 1700000000000L, 10000000000L
            )
            for ((i, v) in values.withIndex()) {
                rec("s01_format_read_duration", "c" + (i + 1).toString().padStart(2, '0') + "=" + show(formatReadDuration(v)))
            }
        }
        // s02 toTimeAgo past（X.5 秒留 500ms 余量，避开时钟步进的 sub-second 抖动）
        run {
            val now = System.currentTimeMillis()
            val deltas = longArrayOf(
                5500L, 45500L, 59500L, 60500L, 90500L, 119500L, 120500L, 359500L, 3599500L, 3600500L,
                7200500L, 86399500L, 86400500L, 172800500L, 604799500L, 604800500L, 2419200500L,
                2628000500L, 31535999500L, 31536000500L, 63072000500L, 100000000500L
            )
            for ((i, d) in deltas.withIndex()) {
                rec("s02_to_time_ago_past", "c" + (i + 1).toString().padStart(2, '0') + "=" + show((now - d).toTimeAgo()))
            }
        }
        // s03 toTimeAgo future（+X.5 秒，500ms 余量）
        run {
            val now = System.currentTimeMillis()
            val deltas = longArrayOf(
                5500L, 45500L, 65500L, 125500L, 3665500L, 86405500L, 604805500L, 2628005500L, 31536005500L
            )
            for ((i, d) in deltas.withIndex()) {
                rec("s03_to_time_ago_future", "c" + (i + 1).toString().padStart(2, '0') + "=" + show((now + d).toTimeAgo()))
            }
        }
        // s04 Throwable.stackTraceStr
        run {
            rec("s04_stack_trace_str", "c01=" + show(FakeThrowable("STACK-A\n\tat f1\n", "MSG", "LOC").stackTraceStr))
            rec("s04_stack_trace_str", "c02=" + show(FakeThrowable("", "MSG", "LOC").stackTraceStr))
            rec("s04_stack_trace_str", "c03=" + show(FakeThrowable("", null, null).stackTraceStr))
            rec("s04_stack_trace_str", "c04=" + show(FakeThrowable("   ", "MSG", "LOC").stackTraceStr))
            rec("s04_stack_trace_str", "c05=" + show(FakeThrowable("X", null, null).stackTraceStr))
            rec("s04_stack_trace_str", "c06=" + show(FakeThrowable("\u6808\n", "MSG", "LOC").stackTraceStr))
        }
        // s05 Throwable.asIOException
        run {
            val e1 = RuntimeException("boom")
            val io1 = e1.asIOException()
            rec("s05_as_io_exception", "c01=" + io1.javaClass.simpleName + "|" + show(io1.message) + "|" + (io1.cause === e1) + "|" + (io1 !== e1))
            val e2 = RuntimeException("")
            val io2 = e2.asIOException()
            rec("s05_as_io_exception", "c02=" + io2.javaClass.simpleName + "|" + show(io2.message) + "|" + (io2.cause === e2) + "|" + (io2 !== e2))
            val e3 = RuntimeException("中文错误")
            val io3 = e3.asIOException()
            rec("s05_as_io_exception", "c03=" + io3.javaClass.simpleName + "|" + show(io3.message) + "|" + (io3.cause === e3) + "|" + (io3 !== e3))
            val e4 = RuntimeException("a:b|c")
            val io4 = e4.asIOException()
            rec("s05_as_io_exception", "c04=" + io4.javaClass.simpleName + "|" + show(io4.message) + "|" + (io4.cause === e4) + "|" + (io4 !== e4))
        }
        // s06 Utf8BomUtils.removeUTF8BOM(String)
        run {
            val texts = listOf(
                "\uFEFFabc", "\uFEFF", "\uFEFFa", "\uFEFF\uFEFFabc", "abc", "",
                "a\uFEFFb", "\uFEFF中文", "\uFEFF\uD83D\uDCD6", "\uFEFF\uD800", "\uD800", "\uFEFF "
            )
            for ((i, t) in texts.withIndex()) {
                rec("s06_utf8_bom_string", "c" + (i + 1).toString().padStart(2, '0') + "=" + show(Utf8BomUtils.removeUTF8BOM(t)))
            }
        }
        // s07 Utf8BomUtils.removeUTF8BOM(ByteArray) + hasBom
        run {
            rec("s07_utf8_bom_bytes", bomBytesRow("c01", bin(0x61, 0x62, 0x63)))
            rec("s07_utf8_bom_bytes", bomBytesRow("c02", bin(0xEF, 0xBB, 0xBF, 0x61, 0x62, 0x63)))
            rec("s07_utf8_bom_bytes", bomBytesRow("c03", bin(0xEF, 0xBB, 0xBF)))
            rec("s07_utf8_bom_bytes", bomBytesRow("c04", bin(0xEF, 0xBB, 0xBF, 0x00)))
            rec("s07_utf8_bom_bytes", bomBytesRow("c05", bin()))
            rec("s07_utf8_bom_bytes", bomBytesRow("c06", bin(0xEF, 0xBB, 0xBF, 0xEF, 0xBB, 0xBF, 0x61)))
            rec("s07_utf8_bom_bytes", bomBytesRow("c07", bin(0x61, 0xEF, 0xBB, 0xBF)))
            rec("s07_utf8_bom_bytes", "c08=" + Utf8BomUtils.hasBom(bin(0xEF, 0xBB, 0xBF, 0x61)))
            rec("s07_utf8_bom_bytes", "c09=" + Utf8BomUtils.hasBom(bin(0xEF, 0xBB, 0xBF)))
            rec("s07_utf8_bom_bytes", "c10=" + Utf8BomUtils.hasBom(bin(0xEF, 0xBB, 0xBF, 0x00)))
            rec("s07_utf8_bom_bytes", "c11=" + Utf8BomUtils.hasBom(bin(0xEF, 0xBB)))
            rec("s07_utf8_bom_bytes", "c12=" + Utf8BomUtils.hasBom(bin()))
            rec("s07_utf8_bom_bytes", "c13=" + Utf8BomUtils.hasBom(bin(0x61, 0x62, 0x63)))
        }
        // s08 nameUuidFromBytes
        run {
            rec("s08_name_uuid_from_bytes", "c01=" + nameUuidFromBytes(bytes("")))
            rec("s08_name_uuid_from_bytes", "c02=" + nameUuidFromBytes(bytes("hello")))
            rec("s08_name_uuid_from_bytes", "c03=" + nameUuidFromBytes(bytes("abc")))
            rec("s08_name_uuid_from_bytes", "c04=" + nameUuidFromBytes(bytes("你好")))
            rec("s08_name_uuid_from_bytes", "c05=" + nameUuidFromBytes(bytes("provider:model:1234567890")))
            rec("s08_name_uuid_from_bytes", "c06=" + nameUuidFromBytes(ByteArray(16) { it.toByte() }))
            rec("s08_name_uuid_from_bytes", "c07=" + nameUuidFromBytes(ByteArray(16) { 0xFF.toByte() }))
            rec("s08_name_uuid_from_bytes", "c08=" + nameUuidFromBytes(bin(0x00)))
            rec("s08_name_uuid_from_bytes", "c09=" + nameUuidFromBytes(ByteArray(64) { ((it * 7) and 0xFF).toByte() }))
            rec("s08_name_uuid_from_bytes", "c10=" + nameUuidFromBytes(bytes("The quick brown fox jumps over the lazy dog")))
        }
        // s09 nameUuidFromString（本地辅助；上游等价 = nameUuidFromBytes(text.toByteArray(UTF_8))）
        run {
            val texts = listOf("", "abc", "中文", "\uD83D\uDCD6emoji", "\uD800", "provider:model:1234567890")
            for ((i, t) in texts.withIndex()) {
                rec("s09_name_uuid_from_string", "c" + (i + 1).toString().padStart(2, '0') + "=" + nameUuidFromBytes(bytes(t)))
            }
        }
        // s10 enableCustomExport
        run {
            val combos = listOf(
                true to 1, true to 0, true to 2, false to 1, false to 0, true to -1
            )
            for ((i, c) in combos.withIndex()) {
                setExport(c.first, c.second)
                rec("s10_enable_custom_export", "c" + (i + 1).toString().padStart(2, '0') + "=" + enableCustomExport())
            }
        }
        // s11 verificationField
        run {
            val texts = listOf(
                "1", "1-3", "1,2", "1-3,5", "1-3,5-7,9", "01", "999999", "1-0", "1,1", "1-3,5-7,9-11,13",
                "", "abc", "1-", "1,,", ",1", "1,", "-1", "1-2-3", "1 2", " 1",
                "1 ", "1\n", "1\r\n", "\u0661", "\uFF11", "1--2", "+1", "1-3 ", "\n1", "1\t"
            )
            for ((i, t) in texts.withIndex()) {
                rec("s11_verification_field", "c" + (i + 1).toString().padStart(2, '0') + "=" + show(t) + "=" + verificationField(t))
            }
        }
        print(render())
    }
}
