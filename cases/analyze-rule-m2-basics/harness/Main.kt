package io.legado.app

import io.legado.app.model.analyzeRule.CustomUrl
import io.legado.app.model.analyzeRule.QueryTTF
import java.util.Base64

/**
 * 分析规则 model 批 M-2（#642）场景驱动：CustomUrl + QueryTTF。
 * 与 src/scenarios.ts 一一对应（同输入、同输出行格式）。
 * TTF 夹具为本案构造的最小字体（A=634 字节/短 loca/三类 cmap/简复合字形；B=280 字节/长 loca）。
 */
private const val FONT_A_B64 = "AAEAAAAGAAAAAAAAbmFtZQAAAAAAAABsAAAABmhlYWQAAAAAAAAAcgAAADZjbWFwAAAAAAAAAKgAAAFQbG9jYQAAAAAAAAH4AAAADG1heHAAAAAAAAACBAAAACBnbHlmAAAAAAAAAiQAAABWAAAAAAAAAAEAAAABAAAAAAAAXw889QAAA+gAAAAAAAAAAAAAAAAAAAAAAAD/zgDIASwAAAAIAAIAAAAAAAAAAwADAAAAAAAcAAMAAQAAASIAAwAKAAABMAAAAQYAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAQIDAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAABgAOAABOAAACAAQAAAAEACAAAAAEAAAAAAAAAEP//wAAAEH////AAAEAAAAAAAAAAAALABcAIQArAAEAAAAFAAMAAQAEAAEAAQAAAAAAAAAAAAAAAAABAAEAAQAAAAAAZABkAAEAAAEGAAoFABQD//8AAAAAAGQAZAAgAAEAAAAIAAEAAEAAAAEAAAAAADIAMgACAAA9AgUGBwAAAQAHAAgABwAIAAAAAAEABwAIAA=="
private const val FONT_B_B64 = "AAEAAAAGAAAAAAAAbmFtZQAAAAAAAABsAAAABmhlYWQAAAAAAAAAcgAAADZjbWFwAAAAAAAAAKgAAAAsbG9jYQAAAAAAAADUAAAADG1heHAAAAAAAAAA4AAAACBnbHlmAAAAAAAAAQAAAAAYAAAAAAAAAAEAAAABAAAAAAAAXw889QAAA+gAAAAAAAAAAAAAAAAAAAAAAAD/zgDIASwAAAAIAAIAAQAAAAAAAQADAAEAAAAMAAQAIAAAAAQAAAAAAAAAWv//AAAAWv///6cAAQAAAAAAAAAAAAAAAAAAABgAAQAAAAIAAwABAAQAAQABAAAAAAAAAAAAAAAAAAEAAQABAAAAAAAKABQAAQAAAQEACgAKABQAFA=="

fun main() {
    val scenarios = ArrayList<Pair<String, List<String>>>()

    // s01：无属性 URL 直通
    run {
        val u = CustomUrl("https://example.com/path?q=1")
        scenarios.add("s01_custom_url_plain" to listOf(
            "s01.url=" + u.getUrl(),
            "s01.size=" + u.getAttr().size,
            "s01.str=" + u.toString()
        ))
    }

    // s02：逗号 + JSON 属性解析（单属性，toString 形态可确定）
    run {
        val u = CustomUrl("https://example.com/path , {\"a\":\"1\"}")
        scenarios.add("s02_custom_url_attr" to listOf(
            "s02.url=" + u.getUrl(),
            "s02.size=" + u.getAttr().size,
            "s02.a=" + u.getAttr()["a"],
            "s02.str=" + u.toString()
        ))
    }

    // s03：putAttribute 链式返回 / 数字值 / null 删除
    run {
        val u = CustomUrl("https://example.com/p")
        val seg = u.putAttribute("k", "v")
        val same = seg === u
        u.putAttribute("n", 5)
        val sorted = u.getAttr().entries.sortedBy { it.key }.joinToString(",") { it.key + "=" + it.value }
        u.putAttribute("k", null)
        val sorted2 = u.getAttr().entries.sortedBy { it.key }.joinToString(",") { it.key + "=" + it.value }
        scenarios.add("s03_custom_url_put_attr" to listOf(
            "s03.same=" + same,
            "s03.sorted=" + sorted,
            "s03.sorted2=" + sorted2,
            "s03.str=" + u.toString()
        ))
    }

    // s04：坏 JSON / 无大括号 / 嵌套对象与数组的 toString 形态
    run {
        val bad = CustomUrl("http://h/p,{bad json}")
        val noBrace = CustomUrl("http://h/p,notjson")
        val nested = CustomUrl("http://h/p,{\"o\":{\"y\":true}}")
        val array = CustomUrl("http://h/p,{\"z\":[1,2]}")
        scenarios.add("s04_custom_url_invalid_nested" to listOf(
            "s04.bad-url=" + bad.getUrl(),
            "s04.bad-size=" + bad.getAttr().size,
            "s04.bad-str=" + bad.toString(),
            "s04.nobrace-url=" + noBrace.getUrl(),
            "s04.nobrace-str=" + noBrace.toString(),
            "s04.nested-str=" + nested.toString(),
            "s04.array-str=" + array.toString()
        ))
    }

    // s05：QueryTTF 字体 A——Unicode→glyphId→轮廓串（简单/复合/重复标志/format0/4/6）
    run {
        val f = QueryTTF(Base64.getDecoder().decode(FONT_A_B64))
        scenarios.add("s05_queryttf_maps" to listOf(
            "s05.id-A=" + f.getGlyfIdByUnicode(0x41),
            "s05.id-B=" + f.getGlyfIdByUnicode(0x42),
            "s05.id-C=" + f.getGlyfIdByUnicode(0x43),
            "s05.id-4e00=" + f.getGlyfIdByUnicode(0x4E00),
            "s05.id-4e01=" + f.getGlyfIdByUnicode(0x4E01),
            "s05.id-missing=" + f.getGlyfIdByUnicode(0x9FFF),
            "s05.glyf-A=" + f.getGlyfByUnicode(0x41),
            "s05.glyf-B=" + f.getGlyfByUnicode(0x42),
            "s05.glyf-C=" + f.getGlyfByUnicode(0x43),
            "s05.glyf-4e00=" + f.getGlyfByUnicode(0x4E00),
            "s05.glyf-4e01=" + f.getGlyfByUnicode(0x4E01),
            "s05.by-0=" + f.getGlyfById(0),
            "s05.by-1=" + f.getGlyfById(1),
            "s05.by-2=" + f.getGlyfById(2),
            "s05.by-3=" + f.getGlyfById(3),
            "s05.by-4=" + f.getGlyfById(4)
        ))
    }

    // s06：QueryTTF 字体 A——轮廓反查 Unicode 与空白字符判定
    run {
        val f = QueryTTF(Base64.getDecoder().decode(FONT_A_B64))
        val composite = f.getGlyfByUnicode(0x42)
        val blanks = intArrayOf(0x0009, 0x0020, 0x00A0, 0x2002, 0x2003, 0x2007, 0x200A, 0x200B, 0x200C, 0x200D, 0x202F, 0x205F)
        val nonBlanks = intArrayOf(0x0041, 0x0030, 0x2000, 0x2001, 0x3000, 0x0000, 0xFFFF)
        scenarios.add("s06_queryttf_reverse_blank" to listOf(
            "s06.uni-1=" + f.getUnicodeByGlyf(f.getGlyfById(1)!!),
            "s06.uni-2=" + f.getUnicodeByGlyf(composite!!),
            "s06.uni-3=" + f.getUnicodeByGlyf(f.getGlyfById(3)!!),
            "s06.uni-4=" + f.getUnicodeByGlyf(f.getGlyfById(4)!!),
            "s06.uni-missing=" + f.getUnicodeByGlyf("no-such"),
            "s06.blank=" + blanks.joinToString(",") { f.isBlankUnicode(it).toString() },
            "s06.nonblank=" + nonBlanks.joinToString(",") { f.isBlankUnicode(it).toString() }
        ))
    }

    // s07：QueryTTF 字体 B——长 loca（indexToLocFormat=1）
    run {
        val f = QueryTTF(Base64.getDecoder().decode(FONT_B_B64))
        scenarios.add("s07_queryttf_long_loca" to listOf(
            "s07.id-Z=" + f.getGlyfIdByUnicode(0x5A),
            "s07.glyf-Z=" + f.getGlyfByUnicode(0x5A),
            "s07.uni=" + f.getUnicodeByGlyf("10,20|10,20"),
            "s07.by-0=" + f.getGlyfById(0),
            "s07.missing=" + f.getGlyfByUnicode(0x41)
        ))
    }

    // golden 契约：[{ "scenario": name, "pages": [{ "text": line }] }]
    val json = scenarios.joinToString(",") { (name, ls) ->
        val pages = ls.joinToString(",") { l ->
            val safe = l.replace("\\", "\\\\").replace("\"", "\\\"").replace("\n", "\\n")
            "{\"text\":\"" + safe + "\"}"
        }
        "{\"scenario\":\"" + name + "\",\"pages\":[" + pages + "]}"
    }
    println("[" + json + "]")
}
