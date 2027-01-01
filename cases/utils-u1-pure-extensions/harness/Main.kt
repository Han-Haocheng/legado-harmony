package io.legado.app.utils

import io.legado.app.data.entities.BookChapter

/**
 * utils 批 U1 的 JVM golden harness —— 只产证据，不含被测逻辑。
 *
 * 被测 5 文件（上游 pin 2e2c63c3 真身）：
 *   BookChapterExtensions.internString / ByteArrayExtensions.indexOf / CollectionExtensions.* /
 *   MapExtensions.* / SvgBitmapSizePolicy.fitWithin
 * 场景 11 个（s01–s11），每场景多行；行文本全部 ASCII（esc 把 >=0x7f 的 code unit 转 \uXXXX），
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

    private fun hex8(bits: Int): String {
        val h = Integer.toHexString(bits)
        return "0".repeat(8 - h.length) + h
    }

    private fun bits(value: Float): String = hex8(java.lang.Float.floatToRawIntBits(value))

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

    private fun attempt(block: () -> String): String {
        return try {
            block()
        } catch (e: Throwable) {
            "err=" + e.javaClass.simpleName + ":" + e.message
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

    private fun bytes(s: String): ByteArray = s.toByteArray(Charsets.UTF_8)

    private data class ScoreRow(val id: String, val score: Int?)

    private fun <K, V> keysOf(map: Map<K, V>): String {
        if (map.isEmpty()) return "<empty>"
        return map.entries.sortedBy { it.key.toString() }.joinToString(",") { it.key.toString() + "=" + it.value }
    }

    private fun sumBits(values: List<Float>): String =
        "in=" + values.joinToString(",") { bits(it) } + " bits=" + bits(values.fastSum())

    private fun fit(w: Int, h: Int, mw: Int?, mh: Int?): String {
        val r = SvgBitmapSizePolicy.fitWithin(w, h, mw, mh)
        return if (r == null) "null" else r.width.toString() + "x" + r.height.toString()
    }

    @JvmStatic
    fun main(args: Array<String>) {
        // s01 BookChapter.internString
        run {
            val c1 = BookChapter(title = "第1章 开始", bookUrl = "https://example.com/book/1")
            c1.internString()
            rec("s01_book_chapter_intern", "c01=" + show(c1.title) + "|" + show(c1.bookUrl))
            val c2 = BookChapter(title = "abc", bookUrl = "abc")
            c2.internString()
            rec("s01_book_chapter_intern", "c02=" + show(c2.title) + "|" + show(c2.bookUrl))
            val c3 = BookChapter()
            c3.internString()
            rec("s01_book_chapter_intern", "c03=" + show(c3.title) + "|" + show(c3.bookUrl))
            val c4 = BookChapter(title = "same-title", bookUrl = "same-title")
            c4.internString()
            c4.internString()
            rec("s01_book_chapter_intern", "c04=" + show(c4.title) + "|" + show(c4.bookUrl))
            val c5 = BookChapter(title = "A\uD83D\uDCD6B", bookUrl = "u")
            c5.internString()
            rec("s01_book_chapter_intern", "c05=" + show(c5.title) + "|" + show(c5.bookUrl))
            val c6 = BookChapter(title = "  padded title  ", bookUrl = "https://e.com/p?q=1#frag")
            c6.internString()
            rec("s01_book_chapter_intern", "c06=" + show(c6.title) + "|" + show(c6.bookUrl))
        }
        // s02 ByteArray.indexOf 基础
        run {
            val d = bytes("hello world")
            rec("s02_byte_array_index_of", "c01=" + d.indexOf(bytes("world")))
            rec("s02_byte_array_index_of", "c02=" + d.indexOf(bytes("o")))
            rec("s02_byte_array_index_of", "c03=" + d.indexOf(bytes("xyz")))
            rec("s02_byte_array_index_of", "c04=" + d.indexOf(bytes("hello")))
            rec("s02_byte_array_index_of", "c05=" + d.indexOf(bytes("world!")))
            rec("s02_byte_array_index_of", "c06=" + bytes("").indexOf(bytes("a")))
            rec("s02_byte_array_index_of", "c07=" + d.indexOf(bytes(""), 5, 5))
            rec("s02_byte_array_index_of", "c08=" + bytes("aaaaa").indexOf(bytes("aa")))
            rec("s02_byte_array_index_of", "c09=" + bytes("aaaaa").indexOf(bytes("aaaaaa")))
            rec("s02_byte_array_index_of", "c10=" + bytes("abababc").indexOf(bytes("ababc")))
            rec("s02_byte_array_index_of", "c11=" + bytes("aabaaab").indexOf(bytes("aaab")))
            rec("s02_byte_array_index_of", "c12=" + bytes("ABCABCABD").indexOf(bytes("ABCABD")))
            rec("s02_byte_array_index_of", "c13=" + bytes("mississippi").indexOf(bytes("issi")))
            rec("s02_byte_array_index_of", "c14=" + bytes("mississippi").indexOf(bytes("issip")))
            val raw = byteArrayOf(0, 1, 2, 0, 1, 2)
            rec("s02_byte_array_index_of", "c15=" + raw.indexOf(byteArrayOf(0, 1, 2)))
            rec("s02_byte_array_index_of", "c16=" + raw.indexOf(byteArrayOf(0, 1, 2), 1))
        }
        // s03 ByteArray.indexOf start/stop 窗口
        run {
            val d = bytes("hello world")
            rec("s03_byte_array_index_of_windows", "c01=" + d.indexOf(bytes("o")))
            rec("s03_byte_array_index_of_windows", "c02=" + d.indexOf(bytes("o"), 5))
            rec("s03_byte_array_index_of_windows", "c03=" + d.indexOf(bytes("o"), 8))
            rec("s03_byte_array_index_of_windows", "c04=" + d.indexOf(bytes("o"), 12))
            rec("s03_byte_array_index_of_windows", "c05=" + d.indexOf(bytes("o"), 0, 4))
            rec("s03_byte_array_index_of_windows", "c06=" + d.indexOf(bytes("o"), 0, 5))
            val h = bytes("hello")
            rec("s03_byte_array_index_of_windows", "c07=" + h.indexOf(bytes("l"), 0, 3))
            rec("s03_byte_array_index_of_windows", "c08=" + h.indexOf(bytes("l"), 0, 2))
            rec("s03_byte_array_index_of_windows", "c09=" + h.indexOf(bytes("ll"), 1, 4))
            rec("s03_byte_array_index_of_windows", "c10=" + h.indexOf(bytes("ll"), 2, 4))
            val a = bytes("abcabc")
            rec("s03_byte_array_index_of_windows", "c11=" + a.indexOf(bytes("cab"), 2))
            rec("s03_byte_array_index_of_windows", "c12=" + a.indexOf(bytes("cab"), 3))
            rec("s03_byte_array_index_of_windows", "c13=" + a.indexOf(bytes("abc"), 0, 3))
            rec("s03_byte_array_index_of_windows", "c14=" + a.indexOf(bytes("abc"), 1))
            rec("s03_byte_array_index_of_windows", "c15=" + a.indexOf(bytes("abc"), 10, 5))
            rec("s03_byte_array_index_of_windows", "c16=" + a.indexOf(bytes("abc"), 2, 2))
            rec("s03_byte_array_index_of_windows", "c17=" + a.indexOf(bytes("abc"), 0, 0))
            rec("s03_byte_array_index_of_windows", "c18=" + a.indexOf(bytes("c"), 1, 5))
            rec("s03_byte_array_index_of_windows", "c19=" + a.indexOf(bytes("c"), 0, 2))
            rec("s03_byte_array_index_of_windows", "c20=" + a.indexOf(bytes("bc"), 2, 5))
            rec("s03_byte_array_index_of_windows", "c21=" + a.indexOf(bytes("bc"), 1, 6))
        }
        // s04 CollectionExtensions.fastSum（Float32 位模式）
        run {
            rec("s04_collection_fast_sum", "c01 " + sumBits(emptyList()))
            rec("s04_collection_fast_sum", "c02 " + sumBits(listOf(1.0f)))
            rec("s04_collection_fast_sum", "c03 " + sumBits(listOf(1.5f, 2.25f)))
            rec("s04_collection_fast_sum", "c04 " + sumBits(listOf(0.1f, 0.2f)))
            rec("s04_collection_fast_sum", "c05 " + sumBits(listOf(0.1f, 0.2f, 0.3f)))
            rec("s04_collection_fast_sum", "c06 " + sumBits(listOf(1.0f, 1.0e-8f, -1.0f)))
            rec("s04_collection_fast_sum", "c07 " + sumBits(listOf(Float.MAX_VALUE, Float.MAX_VALUE)))
            rec("s04_collection_fast_sum", "c08 " + sumBits(listOf(Float.fromBits(1))))
            rec("s04_collection_fast_sum", "c09 " + sumBits(listOf(-0.0f)))
            rec("s04_collection_fast_sum", "c10 " + sumBits(listOf(1.0e7f, 1.0f, -1.0e7f)))
            rec("s04_collection_fast_sum", "c11 " + sumBits(listOf(Float.MAX_VALUE, -Float.MAX_VALUE, 1.0f)))
            rec("s04_collection_fast_sum", "c12 " + sumBits(listOf(1.0e7f, -1.0e7f, 1.0f)))
        }
        // s05 CollectionExtensions.fastBinarySearch
        run {
            val ints = listOf(1, 3, 5, 7, 9, 11)
            rec("s05_collection_binary_search", "c01=" + ints.fastBinarySearch { it.compareTo(1) })
            rec("s05_collection_binary_search", "c02=" + ints.fastBinarySearch { it.compareTo(11) })
            rec("s05_collection_binary_search", "c03=" + ints.fastBinarySearch { it.compareTo(7) })
            rec("s05_collection_binary_search", "c04=" + ints.fastBinarySearch { it.compareTo(6) })
            rec("s05_collection_binary_search", "c05=" + ints.fastBinarySearch { it.compareTo(0) })
            rec("s05_collection_binary_search", "c06=" + ints.fastBinarySearch { it.compareTo(2) })
            rec("s05_collection_binary_search", "c07=" + ints.fastBinarySearch { it.compareTo(12) })
            val seq = listOf(0, 1, 2, 3, 4)
            rec("s05_collection_binary_search", "c08=" + seq.fastBinarySearch(2, 4) { it.compareTo(3) })
            rec("s05_collection_binary_search", "c09=" + seq.fastBinarySearch(1, 5) { it.compareTo(0) })
            rec("s05_collection_binary_search", "c10=" + seq.fastBinarySearch(2, 2) { it.compareTo(2) })
            rec("s05_collection_binary_search", "c11=" + ints.fastBinarySearch(0, 6) { it.compareTo(5) })
            rec("s05_collection_binary_search", "c12=" + seq.fastBinarySearch(0, 4) { it.compareTo(4) })
            val words = listOf("a", "c", "e", "g")
            rec("s05_collection_binary_search", "c13=" + words.fastBinarySearch { it.compareTo("c") })
            rec("s05_collection_binary_search", "c14=" + words.fastBinarySearch { it.compareTo("d") })
            rec("s05_collection_binary_search", "c15=" + words.fastBinarySearch { it.compareTo("z") })
            val dup3 = listOf(2, 2, 2)
            val dup4 = listOf(2, 2, 2, 2)
            rec("s05_collection_binary_search", "c16=" + dup3.fastBinarySearch { it.compareTo(2) })
            rec("s05_collection_binary_search", "c17=" + dup4.fastBinarySearch { it.compareTo(2) })
            rec("s05_collection_binary_search", "c18=" + attempt { ints.fastBinarySearch(2, 1) { it.compareTo(5) }.toString() })
            val three = listOf(1, 2, 3)
            rec("s05_collection_binary_search", "c19=" + attempt { three.fastBinarySearch(-1, 3) { it.compareTo(2) }.toString() })
            rec("s05_collection_binary_search", "c20=" + attempt { three.fastBinarySearch(0, 4) { it.compareTo(2) }.toString() })
            rec("s05_collection_binary_search", "c21=" + attempt { three.fastBinarySearch(-1, -2) { it.compareTo(2) }.toString() })
            rec("s05_collection_binary_search", "c22=" + three.fastBinarySearch(3, 3) { it.compareTo(2) })
        }
        // s06 CollectionExtensions.fastBinarySearchBy
        run {
            val rows = listOf(ScoreRow("b", null), ScoreRow("a", 1), ScoreRow("c", 3))
            val nkInt: Int? = null
            rec("s06_collection_binary_search_by", "c01=" + rows.fastBinarySearchBy(1) { it.score })
            rec("s06_collection_binary_search_by", "c02=" + rows.fastBinarySearchBy(nkInt) { it.score })
            rec("s06_collection_binary_search_by", "c03=" + rows.fastBinarySearchBy(3) { it.score })
            rec("s06_collection_binary_search_by", "c04=" + rows.fastBinarySearchBy(2) { it.score })
            rec("s06_collection_binary_search_by", "c05=" + rows.fastBinarySearchBy(0) { it.score })
            rec("s06_collection_binary_search_by", "c06=" + rows.fastBinarySearchBy(4) { it.score })
            val words = listOf("alpha", "beta", "gamma")
            rec("s06_collection_binary_search_by", "c07=" + words.fastBinarySearchBy("beta") { it })
            rec("s06_collection_binary_search_by", "c08=" + words.fastBinarySearchBy("delta") { it })
            rec("s06_collection_binary_search_by", "c09=" + words.fastBinarySearchBy("alpha") { it })
            rec("s06_collection_binary_search_by", "c10=" + words.fastBinarySearchBy("zzz") { it })
            val nkStr: String? = null
            rec("s06_collection_binary_search_by", "c11=" + words.fastBinarySearchBy(nkStr) { it })
            rec("s06_collection_binary_search_by", "c12=" + attempt { rows.fastBinarySearchBy(1, 2, 1) { it.score }.toString() })
            rec("s06_collection_binary_search_by", "c13=" + rows.fastBinarySearchBy(1, 1, 2) { it.score })
            rec("s06_collection_binary_search_by", "c14=" + rows.fastBinarySearchBy(1, 2, 3) { it.score })
            rec("s06_collection_binary_search_by", "c15=" + rows.fastBinarySearchBy(1, 0, 0) { it.score })
            val nullRows = listOf(ScoreRow("x", null), ScoreRow("y", null))
            rec("s06_collection_binary_search_by", "c16=" + nullRows.fastBinarySearchBy(nkInt) { it.score })
        }
        // s07 CollectionExtensions.removeLastElement / move
        run {
            val l1 = mutableListOf(1, 2, 3)
            val r1 = l1.removeLastElement()
            rec("s07_collection_remove_move", "c01=" + r1 + "|" + l1.joinToString(","))
            val l2 = mutableListOf("only")
            val r2 = l2.removeLastElement()
            rec("s07_collection_remove_move", "c02=" + r2 + "|" + l2.joinToString(","))
            val l3 = mutableListOf<Int>()
            rec("s07_collection_remove_move", "c03=" + attempt { l3.removeLastElement().toString() })
            val l4 = mutableListOf("a", "b", "c", "d")
            l4.move(0, 2)
            rec("s07_collection_remove_move", "c04=" + l4.joinToString(","))
            val l5 = mutableListOf("a", "b", "c", "d")
            l5.move(3, 0)
            rec("s07_collection_remove_move", "c05=" + l5.joinToString(","))
            val l6 = mutableListOf("a", "b", "c", "d")
            l6.move(1, 1)
            rec("s07_collection_remove_move", "c06=" + l6.joinToString(","))
            val l7 = mutableListOf("a", "b")
            l7.move(0, 1)
            rec("s07_collection_remove_move", "c07=" + l7.joinToString(","))
            val l8 = mutableListOf("a", "b", "c")
            l8.move(2, 1)
            rec("s07_collection_remove_move", "c08=" + l8.joinToString(","))
            val l9 = mutableListOf("a")
            l9.move(0, 0)
            rec("s07_collection_remove_move", "c09=" + l9.joinToString(","))
            val l10 = mutableListOf("a", "b", "c")
            l10.move(0, 2)
            rec("s07_collection_remove_move", "c10=" + l10.joinToString(","))
            val l11 = mutableListOf("a", "b", "c", "d")
            l11.move(1, 3)
            rec("s07_collection_remove_move", "c11=" + l11.joinToString(","))
        }
        // s08 MapExtensions.has / get
        run {
            val m = hashMapOf("bookUrl" to "u1", "name" to "N")
            rec("s08_map_has_get", "c01=" + m.has("bookUrl"))
            rec("s08_map_has_get", "c02=" + m.has("BOOKURL"))
            rec("s08_map_has_get", "c03=" + m.has("BOOKURL", true))
            rec("s08_map_has_get", "c04=" + m.has("BookUrl", true))
            rec("s08_map_has_get", "c05=" + m.has("missing", true))
            rec("s08_map_has_get", "c06=" + show(m.get("name")))
            rec("s08_map_has_get", "c07=" + show(m.get("NAME")))
            rec("s08_map_has_get", "c08=" + show(m.get("NAME", true)))
            rec("s08_map_has_get", "c09=" + show(m.get("missing", true)))
            val empty = hashMapOf<String, String>()
            rec("s08_map_has_get", "c10=" + empty.has("a", true))
            rec("s08_map_has_get", "c11=" + show(empty.get("a", true)))
            val counts = hashMapOf<String, Int>("count" to 42)
            rec("s08_map_has_get", "c12=" + show(counts.get("count")?.toString()))
            val lower = hashMapOf("a" to "lower")
            rec("s08_map_has_get", "c13=" + lower.has("A", true))
            val upper = hashMapOf("A" to "upper")
            rec("s08_map_has_get", "c14=" + show(upper.get("a", true)))
            val accent = hashMapOf("\u00c9" to "acc")
            rec("s08_map_has_get", "c15=" + accent.has("\u00e9", true))
            rec("s08_map_has_get", "c16=" + show(accent.get("\u00e9", true)))
            rec("s08_map_has_get", "c17=" + accent.has("\u00e9"))
            rec("s08_map_has_get", "c18=" + show(accent.get("\u00c9")))
        }
        // s09 MapExtensions.getOrPutLimit
        run {
            val map = LinkedHashMap<String, Int>()
            var calls = 0
            val v1 = map.getOrPutLimit("a", 2) { calls++; 1 }
            rec("s09_map_get_or_put_limit", "c01=" + v1 + " calls=" + calls + " keys=" + keysOf(map))
            val v2 = map.getOrPutLimit("a", 2) { calls++; 2 }
            rec("s09_map_get_or_put_limit", "c02=" + v2 + " calls=" + calls + " keys=" + keysOf(map))
            val v3 = map.getOrPutLimit("b", 2) { calls++; 2 }
            rec("s09_map_get_or_put_limit", "c03=" + v3 + " calls=" + calls + " keys=" + keysOf(map))
            val v4 = map.getOrPutLimit("c", 2) { calls++; 3 }
            rec("s09_map_get_or_put_limit", "c04=" + v4 + " calls=" + calls + " keys=" + keysOf(map))
            val v5 = map.getOrPutLimit("b", 2) { calls++; 9 }
            rec("s09_map_get_or_put_limit", "c05=" + v5 + " calls=" + calls + " keys=" + keysOf(map))
            val map6 = LinkedHashMap<String, Int>()
            var c6 = 0
            val v6 = map6.getOrPutLimit("x", 0) { c6++; 7 }
            rec("s09_map_get_or_put_limit", "c06=" + v6 + " calls=" + c6 + " keys=" + keysOf(map6))
            val map7 = LinkedHashMap<String, Int>()
            var c7 = 0
            val v7a = map7.getOrPutLimit("p", 1) { c7++; 10 }
            val v7b = map7.getOrPutLimit("q", 1) { c7++; 20 }
            rec("s09_map_get_or_put_limit", "c07=v1=" + v7a + " v2=" + v7b + " calls=" + c7 + " keys=" + keysOf(map7))
            val map8 = LinkedHashMap<String, Int>()
            var c8 = 0
            val v8a = map8.getOrPutLimit("p", 1) { c8++; 10 }
            val v8b = map8.getOrPutLimit("p", 1) { c8++; 99 }
            rec("s09_map_get_or_put_limit", "c08=v1=" + v8a + " v2=" + v8b + " calls=" + c8 + " keys=" + keysOf(map8))
            val nm9 = LinkedHashMap<String, String?>()
            nm9["n"] = null
            var c9 = 0
            val v9 = nm9.getOrPutLimit("n", 2) { c9++; "z" }
            rec("s09_map_get_or_put_limit", "c09=" + show(v9) + " calls=" + c9 + " keys=" + keysOf(nm9))
            val nm10 = LinkedHashMap<String, String?>()
            var c10 = 0
            val v10 = nm10.getOrPutLimit("k", 2) { c10++; "v" }
            rec("s09_map_get_or_put_limit", "c10=" + show(v10) + " calls=" + c10 + " keys=" + keysOf(nm10))
            val map11 = LinkedHashMap<String, Int>()
            var c11 = 0
            val v11a = map11.getOrPutLimit("a", 2) { c11++; 1 }
            val v11b = map11.getOrPutLimit("b", 2) { c11++; 2 }
            val v11c = map11.getOrPutLimit("c", 2) { c11++; 3 }
            val v11d = map11.getOrPutLimit("c", 2) { c11++; 4 }
            rec("s09_map_get_or_put_limit", "c11=v1=" + v11a + " v2=" + v11b + " v3=" + v11c + " v4=" + v11d + " calls=" + c11 + " keys=" + keysOf(map11))
            val map12 = LinkedHashMap<String, Int>()
            var c12 = 0
            val v12 = map12.getOrPutLimit("a", -1) { c12++; 5 }
            rec("s09_map_get_or_put_limit", "c12=" + v12 + " calls=" + c12 + " keys=" + keysOf(map12))
        }
        // s10 SvgBitmapSizePolicy.fitWithin 基础
        run {
            rec("s10_svg_bitmap_size", "c01=" + fit(100, 50, null, null))
            rec("s10_svg_bitmap_size", "c02=" + fit(100, 50, 50, 50))
            rec("s10_svg_bitmap_size", "c03=" + fit(100, 50, 25, null))
            rec("s10_svg_bitmap_size", "c04=" + fit(100, 50, null, 10))
            rec("s10_svg_bitmap_size", "c05=" + fit(100, 50, 200, 200))
            rec("s10_svg_bitmap_size", "c06=" + fit(10, 10, 5, 5))
            rec("s10_svg_bitmap_size", "c07=" + fit(64, 48, 32, 40))
            rec("s10_svg_bitmap_size", "c08=" + fit(300, 200, 150, 150))
            rec("s10_svg_bitmap_size", "c09=" + fit(1, 100, 100, 50))
            rec("s10_svg_bitmap_size", "c10=" + fit(9, 7, 2, 2))
        }
        // s11 SvgBitmapSizePolicy.fitWithin 边界
        run {
            rec("s11_svg_bitmap_size_edges", "c01=" + fit(0, 10, 100, 100))
            rec("s11_svg_bitmap_size_edges", "c02=" + fit(-1, 10, 100, 100))
            rec("s11_svg_bitmap_size_edges", "c03=" + fit(10, 0, 100, 100))
            rec("s11_svg_bitmap_size_edges", "c04=" + fit(10, -5, 100, 100))
            rec("s11_svg_bitmap_size_edges", "c05=" + fit(0, 0, null, null))
            rec("s11_svg_bitmap_size_edges", "c06=" + fit(100, 50, 0, 10))
            rec("s11_svg_bitmap_size_edges", "c07=" + fit(100, 50, 25, 0))
            rec("s11_svg_bitmap_size_edges", "c08=" + fit(100, 50, -5, 25))
            rec("s11_svg_bitmap_size_edges", "c09=" + fit(100, 50, 25, -5))
            rec("s11_svg_bitmap_size_edges", "c10=" + fit(100, 100, 0, 0))
            rec("s11_svg_bitmap_size_edges", "c11=" + fit(1, 1, 0, 0))
            rec("s11_svg_bitmap_size_edges", "c12=" + fit(3, 7, 2, 2))
            rec("s11_svg_bitmap_size_edges", "c13=" + fit(1000, 500, 333, 333))
            rec("s11_svg_bitmap_size_edges", "c14=" + fit(2, 2, 1, 1))
            rec("s11_svg_bitmap_size_edges", "c15=" + fit(100000, 50000, 50000, 50000))
            rec("s11_svg_bitmap_size_edges", "c16=" + fit(1, 1, null, null))
            rec("s11_svg_bitmap_size_edges", "c17=" + fit(100, 50, null, 50))
            rec("s11_svg_bitmap_size_edges", "c18=" + fit(100, 50, 50, null))
            rec("s11_svg_bitmap_size_edges", "c19=" + fit(100, 50, 0, 0))
            rec("s11_svg_bitmap_size_edges", "c20=" + fit(100, 50, -1, -1))
        }
        print(render())
    }
}
