package io.legado.app.lib.mobi

import io.legado.app.lib.mobi.decompress.Decompressor
import io.legado.app.lib.mobi.decompress.Lz77Decompressor
import io.legado.app.lib.mobi.decompress.PlainDecompressor
import io.legado.app.lib.mobi.entities.ExthRecordType
import io.legado.app.lib.mobi.entities.KF8Header
import io.legado.app.lib.mobi.entities.MobiEntryHeaders
import io.legado.app.lib.mobi.entities.MobiHeader
import io.legado.app.lib.mobi.entities.PalmDocHeader
import io.legado.app.lib.mobi.utils.and
import io.legado.app.lib.mobi.utils.readByteArray
import io.legado.app.lib.mobi.utils.readIntArray
import io.legado.app.lib.mobi.utils.readString
import io.legado.app.lib.mobi.utils.readUInt16
import io.legado.app.lib.mobi.utils.readUInt16Array
import io.legado.app.lib.mobi.utils.readUInt32
import io.legado.app.lib.mobi.utils.readUInt64
import io.legado.app.lib.mobi.utils.readUInt8
import java.nio.ByteBuffer
import java.nio.charset.Charset
import java.nio.charset.StandardCharsets

/**
 * lib/mobi 批 B1+B2 的 JVM golden harness —— 只产证据，不含被测逻辑。
 *
 * 输入全部在本文件钉死：字节流用 hex 常量，文本用固定字面量，不读文件/时间/随机数，
 * 因此同一输入跑多少次都逐字节一致。每个 scenario 的每一行是一条 {text} 记录，
 * 形状与 verify-fidelity 默认契约一致：[{scenario, pages:[{text}]}]。
 *
 * 与 cases/mobi-b1b2/src/replay.ts 的场景/行一一对应（行文本两侧逐字相同）。
 */
object Main {
    private val scenarios: LinkedHashMap<String, MutableList<String>> = LinkedHashMap()

    private fun rec(scenario: String, row: String) {
        scenarios.getOrPut(scenario) { mutableListOf() }.add(row)
    }

    private fun esc(s: String): String {
        val b = StringBuilder()
        for (c in s) {
            when {
                c == '"' -> b.append("\\\"")
                c == '\\' -> b.append("\\\\")
                c == '\n' -> b.append("\\n")
                c == '\r' -> b.append("\\r")
                c == '\t' -> b.append("\\t")
                c.code < 0x20 || c.code == 0x7F -> b.append("\\u").append(c.code.toString(16).padStart(4, '0'))
                else -> b.append(c)
            }
        }
        return b.toString()
    }

    private fun bytes(hexText: String): ByteArray {
        val clean = hexText.replace(" ", "")
        val out = ByteArray(clean.length / 2)
        for (i in out.indices) {
            out[i] = clean.substring(i * 2, i * 2 + 2).toInt(16).toByte()
        }
        return out
    }

    private fun hex(data: ByteArray): String {
        val sb = StringBuilder()
        for (b in data) {
            sb.append((b.toInt() and 0xFF).toString(16).padStart(2, '0'))
        }
        return sb.toString()
    }

    private fun digest(data: ByteArray): String {
        if (data.size <= 48) {
            return "len=" + data.size + " hex=" + hex(data)
        }
        var sum = 0
        for (b in data) {
            sum += b.toInt() and 0xFF
        }
        return "len=" + data.size + " head=" + hex(data.copyOfRange(0, 16)) +
            " tail=" + hex(data.copyOfRange(data.size - 16, data.size)) + " sum=" + sum
    }

    private fun ints(values: IntArray): String {
        val sb = StringBuilder()
        for (i in values.indices) {
            if (i > 0) {
                sb.append(',')
            }
            sb.append(values[i])
        }
        return sb.toString()
    }

    private fun errorName(e: Exception): String = e.javaClass.simpleName

    private fun latin(data: ByteArray): String = esc(String(data, Charsets.ISO_8859_1))

    private fun s01() {
        val s = "s01_bitwise_and"
        rec(s, "byte -1 & 0xFF=" + ((-1).toByte() and 0xFF))
        rec(s, "byte -128 & 0x7F=" + ((-128).toByte() and 0x7F))
        rec(s, "byte 90 & 0x0F=" + (90.toByte() and 0x0F))
        rec(s, "byte -1 & 0x1FF=" + ((-1).toByte() and 0x1FF))
        rec(s, "byte 127 & 0x80=" + (127.toByte() and 0x80))
        rec(s, "short -1 & 0xFFFF=" + ((-1).toShort() and 0xFFFF))
        rec(s, "short -32768 & 0x7FFF=" + ((-32768).toShort() and 0x7FFF))
        rec(s, "short 4660 & 0x00FF=" + (4660.toShort() and 0x00FF))
        rec(s, "short -1 & 0x1FFFF=" + ((-1).toShort() and 0x1FFFF))
        rec(s, "int 2147483647 & 0xFFFFFFFFL=" + (2147483647 and 0xFFFFFFFFL))
        rec(s, "int -1 & 0xFFFFFFFFL=" + (-1 and 0xFFFFFFFFL))
        rec(s, "int -1 & 0x1FFFFFFFFL=" + (-1 and 0x1FFFFFFFFL))
    }

    private fun s02() {
        val s = "s02_bytebuffer_scalars"
        val data = bytes("017F80FF123456789ABCDEF080000001FFFFFFFFFFFFFFFF")
        val buffer = ByteBuffer.wrap(data)
        rec(s, "u8@0=" + buffer.readUInt8(0))
        rec(s, "u8@2=" + buffer.readUInt8(2))
        rec(s, "u8@3=" + buffer.readUInt8(3))
        buffer.position(0)
        val seq0 = buffer.readUInt8()
        val seq1 = buffer.readUInt8()
        rec(s, "u8seq=" + seq0 + "," + seq1 + " pos=" + buffer.position())
        rec(s, "u16@4=" + buffer.readUInt16(4))
        rec(s, "u16@2=" + buffer.readUInt16(2))
        rec(s, "u32@4=" + buffer.readUInt32(4))
        rec(s, "u32@8=" + buffer.readUInt32(8))
        buffer.position(4)
        val seq32 = buffer.readUInt32()
        rec(s, "u32seq=" + seq32 + " pos=" + buffer.position())
        rec(s, "u64@12=" + buffer.readUInt64(12))
        rec(s, "u64@4=" + buffer.readUInt64(4))
        rec(s, "u64@16=" + buffer.readUInt64(16))
        rec(s, "u64pos=" + buffer.position())
        val errs = mutableListOf<String>()
        try {
            buffer.position(data.size + 1)
            errs.add("pos+1=none")
        } catch (e: Exception) {
            errs.add("pos+1=" + errorName(e))
        }
        try {
            buffer.position(-1)
            errs.add("pos-1=none")
        } catch (e: Exception) {
            errs.add("pos-1=" + errorName(e))
        }
        try {
            buffer.readUInt32(21)
            errs.add("underflow=none")
        } catch (e: Exception) {
            errs.add("underflow=" + errorName(e))
        }
        rec(s, "errors=" + errs.joinToString(";"))
    }

    private fun s03() {
        val s = "s03_bytebuffer_arrays"
        val data = bytes("00010203FFFE0102F0F1F2F38000000111223344")
        val buffer = ByteBuffer.wrap(data)
        rec(s, "ba@2,4=" + hex(buffer.readByteArray(2, 4)) + " pos=" + buffer.position())
        rec(s, "ba4=" + hex(buffer.readByteArray(4)) + " pos=" + buffer.position())
        rec(s, "ia@0,2=" + ints(buffer.readIntArray(0, 2)) + " pos=" + buffer.position())
        rec(s, "u16a@4,3=" + ints(buffer.readUInt16Array(4, 3)) + " pos=" + buffer.position())
        rec(s, "ia@8,1=" + ints(buffer.readIntArray(8, 1)))
        rec(s, "u16a@0,2=" + ints(buffer.readUInt16Array(0, 2)))
        rec(s, "ba0@0,0=" + hex(buffer.readByteArray(0, 0)) + " pos=" + buffer.position())
        rec(s, "ba1=" + hex(buffer.readByteArray(1)) + " pos=" + buffer.position())
    }

    private fun s04() {
        val s = "s04_bytebuffer_strings"
        val utf8: Charset = StandardCharsets.UTF_8
        val cp1252: Charset = Charset.forName("windows-1252")
        val data = bytes("4D4F424945585448E4B9A6E5908D809394E99285C3A9E9E8")
        val buffer = ByteBuffer.wrap(data)
        rec(s, "s@0,4=" + esc(buffer.readString(0, 4)))
        rec(s, "s@8,6=" + esc(buffer.readString(8, 6)))
        rec(s, "s@8,6,u8=" + esc(buffer.readString(8, 6, utf8)))
        rec(s, "s@14,6,cp=" + esc(buffer.readString(14, 6, cp1252)))
        rec(s, "s@20,2,u8=" + esc(buffer.readString(20, 2, utf8)))
        rec(s, "s@22,2,cp=" + esc(buffer.readString(22, 2, cp1252)))
        buffer.position(4)
        rec(s, "sSeq=" + esc(buffer.readString(2)) + " pos=" + buffer.position())
        rec(s, "s@0,4,u8=" + esc(buffer.readString(0, 4, utf8)) + " pos=" + buffer.position())
    }

    private fun s05() {
        val s = "s05_plain_decompressor"
        val dec: Decompressor = PlainDecompressor()
        val data = bytes("00017F80FF")
        val empty = ByteArray(0)
        val outEmpty = dec.decompress(empty)
        rec(s, "empty len=" + outEmpty.size + " sameRef=" + (outEmpty === empty))
        val out = dec.decompress(data)
        rec(s, "bytes=" + hex(out) + " sameRef=" + (out === data))
        val text = "legado-中文".toByteArray(Charsets.UTF_8)
        rec(s, "text=" + esc(String(dec.decompress(text), Charsets.UTF_8)) + " sameRef=" + (dec.decompress(text) === text))
        val dec2: Decompressor = PlainDecompressor()
        val again = dec2.decompress(data)
        rec(s, "cross=" + hex(again) + " sameRef=" + (again === data))
    }

    private fun s06() {
        val s = "s06_lz77_literals_and_spaces"
        val dec = Lz77Decompressor(64)
        val inputs = arrayOf(
            "41 42 7F 00 09",
            "01 5A",
            "03 61 62 63",
            "08 41 42 43 44 45 46 47 48",
            "05 41 42",
            "C0 FF E1 80 81 BF"
        )
        for (i in inputs.indices) {
            val out = dec.decompress(bytes(inputs[i]))
            rec(s, "in" + i + " len=" + out.size + " hex=" + hex(out) + " latin1=" + latin(out))
        }
        val dec2 = Lz77Decompressor(4096)
        val byteAll = ByteArray(256) { it.toByte() }
        rec(s, "struct-fill=" + digest(dec2.decompress(byteAll)))
    }

    private fun s07() {
        val s = "s07_lz77_backrefs"
        val dec = Lz77Decompressor(64)
        val inputs = arrayOf(
            "41 42 43 80 18",
            "41 42 80 0D",
            "41 42 43 44 80 27",
            "41 80 10",
            "41 42 80 00",
            "41 80"
        )
        for (i in inputs.indices) {
            val out = dec.decompress(bytes(inputs[i]))
            rec(s, "in" + i + " len=" + out.size + " hex=" + hex(out) + " latin1=" + latin(out))
        }
    }

    private fun s08() {
        val s = "s08_lz77_pool_reuse_and_bounds"
        val dec = Lz77Decompressor(4096)
        val first = dec.decompress(bytes("41 42 43 80 18"))
        val second = dec.decompress(bytes("44 45 46 47 80 27"))
        val fresh = Lz77Decompressor(4096).decompress(bytes("44 45 46 47 80 27"))
        rec(s, "first=" + hex(first))
        rec(s, "second=" + hex(second) + " fresh=" + hex(fresh) + " equal=" + second.contentEquals(fresh))
        val inBuf = ByteArray(256 * 9 + 2)
        var p = 0
        for (i in 0 until 256) {
            inBuf[p++] = 0x08
            for (j in 0 until 8) {
                inBuf[p++] = j.toByte()
            }
        }
        inBuf[p++] = 0xBF.toByte()
        inBuf[p++] = 0xF8.toByte()
        val big = dec.decompress(inBuf)
        rec(s, "large=" + digest(big))
        try {
            Lz77Decompressor(4).decompress(bytes("41 42 43 44 45"))
            rec(s, "overflow=none")
        } catch (e: Exception) {
            rec(s, "overflow=" + errorName(e))
        }
    }

    private fun palmRow(h: PalmDocHeader): String =
        "compression=" + h.compression + "|numTextRecords=" + h.numTextRecords +
            "|recordSize=" + h.recordSize + "|encryption=" + h.encryption

    private fun s09() {
        val s = "s09_palmdoc_header"
        rec(s, "a=" + palmRow(PalmDocHeader(2, 1234, 4096, 0)))
        rec(s, "b=" + palmRow(PalmDocHeader(17480, 65535, 0, 1)))
        rec(s, "c=" + palmRow(PalmDocHeader(-1, -2, 3, 4)))
    }

    private fun mobiRow(h: MobiHeader): String {
        return "identifier=" + h.identifier + "|length=" + h.length + "|type=" + h.type +
            "|encoding=" + h.encoding + "|uid=" + h.uid + "|version=" + h.version +
            "|titleOffset=" + h.titleOffset + "|titleLength=" + h.titleLength +
            "|localeRegion=" + h.localeRegion + "|localeLanguage=" + h.localeLanguage +
            "|resourceStart=" + h.resourceStart + "|huffcdic=" + h.huffcdic +
            "|numHuffcdic=" + h.numHuffcdic + "|exthFlag=" + h.exthFlag +
            "|trailingFlags=" + h.trailingFlags + "|indx=" + h.indx +
            "|title=" + esc(h.title) + "|languege=" + h.languege
    }

    private fun s10() {
        val s = "s10_mobi_header"
        rec(s, "a=" + mobiRow(MobiHeader("MOBI", 232, 2, 65001, 42, 8, 416, 12, 0, 9, 123, 7, 3, 64, 1, 5, "书名", "en")))
        rec(s, "b=" + mobiRow(MobiHeader("X", -1, 0, 1252, -7, 6, 0, 0, 1, 4, -1, 0, 0, 0, 0, 0, "", "")))
    }

    private fun kf8Row(h: KF8Header): String =
        "fdst=" + h.fdst + "|numFdst=" + h.numFdst + "|frag=" + h.frag +
            "|skel=" + h.skel + "|guide=" + h.guide

    private fun s11() {
        val s = "s11_kf8_header"
        rec(s, "a=" + kf8Row(KF8Header(220, 2, 1, 2, 3)))
        rec(s, "b=" + kf8Row(KF8Header(0, -1, 0, -2, 0)))
    }

    private fun anyText(v: Any): String = when (v) {
        is String -> "s:" + v
        is Int -> "i:" + v
        is List<*> -> "l:" + v.joinToString(",")
        else -> "?" + v.javaClass.simpleName
    }

    private fun entryRow(h: MobiEntryHeaders): String {
        val exth = h.exth.entries.sortedBy { it.key }.joinToString(";") { it.key + "=" + anyText(it.value) }
        val kf8 = if (h.kf8 === null) "<null>" else (h.kf8!!.fdst.toString() + "," + h.kf8!!.numFdst + "," +
            h.kf8!!.frag + "," + h.kf8!!.skel + "," + h.kf8!!.guide)
        return "palmdoc=" + h.palmdoc.compression + "," + h.palmdoc.numTextRecords + "," +
            h.palmdoc.recordSize + "," + h.palmdoc.encryption +
            " mobi=" + h.mobi.identifier + "/" + h.mobi.title + "/" + h.mobi.languege + "/" + h.mobi.uid +
            " exth=[" + exth + "] kf8=" + kf8
    }

    private fun s12() {
        val s = "s12_mobi_entry_headers"
        val pd = PalmDocHeader(2, 1234, 4096, 0)
        val mh = MobiHeader("MOBI", 232, 2, 65001, 42, 8, 416, 12, 0, 9, 123, 7, 3, 64, 1, 5, "书名", "en")
        val exth = linkedMapOf<String, Any>(
            "title" to "书名",
            "creator" to listOf("甲", "乙"),
            "numResources" to 3,
            "publisher" to "pub",
            "emptyList" to emptyList<String>()
        )
        rec(s, "nullkf8=" + entryRow(MobiEntryHeaders(pd, mh, exth, null)))
        val kf = KF8Header(220, 2, 1, 2, 3)
        rec(s, "kf8=" + entryRow(MobiEntryHeaders(pd, mh, linkedMapOf<String, Any>(), kf)))
    }

    private fun exthRow(e: ExthRecordType): String = e.name + "|" + e.type + "|" + e.many

    private fun s13() {
        val s = "s13_exth_record_type"
        rec(s, "default=" + exthRow(ExthRecordType("publisher")))
        rec(s, "creator=" + exthRow(ExthRecordType("creator", "string", true)))
        rec(s, "boundary=" + exthRow(ExthRecordType("boundary", "uint")))
        rec(s, "named=" + exthRow(ExthRecordType("x", many = true)))
        rec(s, "all=" + exthRow(ExthRecordType("whole", "uint", true)))
        rec(s, "empty=" + exthRow(ExthRecordType("", "", false)))
    }

    private fun render(): String {
        val sb = StringBuilder("[")
        var first = true
        for ((name, rows) in scenarios) {
            if (!first) {
                sb.append(',')
            }
            first = false
            sb.append("{\"scenario\":\"").append(esc(name)).append("\",\"pages\":[")
            for (i in rows.indices) {
                if (i > 0) {
                    sb.append(',')
                }
                sb.append("{\"text\":\"").append(esc(rows[i])).append("\"}")
            }
            sb.append("]}")
        }
        sb.append(']')
        return sb.toString()
    }

    @JvmStatic
    fun main(args: Array<String>) {
        s01()
        s02()
        s03()
        s04()
        s05()
        s06()
        s07()
        s08()
        s09()
        s10()
        s11()
        s12()
        s13()
        println(render())
    }
}
