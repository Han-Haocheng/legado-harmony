package io.legado.app.utils

import io.legado.app.domain.model.TextProjection
import org.apache.commons.text.translate.EntityArrays
import java.net.URL

/**
 * batch1 扩展 golden harness。
 *
 * 输出形状与 15 场景 golden 不同，统一为：
 *   [{"scenario":"...","pages":[{"text":"<\\uXXXX 编码>","projection":"<快照或空串>"}]}]
 * text 用逐 code unit 的 \uXXXX 编码，避免孤立代理项在 UTF-8 stdout 上丢字节；
 * projection 快照直接反射 TextProjection 的 starts/ends/inherited/originLength，
 * 用于验证 replaceMapped / unescapeHtml4Mapped / formatKeepImgMapped 的记账。
 *
 * 稳定性：不读时间/随机数/绝对路径；EntityArrays 的 key 先排序再拼接。
 */
object MainBatch1 {
    private fun enc(s: String): String {
        val sb = StringBuilder(s.length * 6)
        for (c in s) {
            sb.append("\\u")
            sb.append(c.code.toString(16).padStart(4, '0'))
        }
        return sb.toString()
    }

    private fun page(name: String, text: String, projection: TextProjection? = null): String {
        val p = if (projection == null) "" else enc(snapshot(projection))
        return "{\"scenario\":\"" + name + "\",\"pages\":[{\"text\":\"" + enc(text) + "\",\"projection\":\"" + p + "\"}]}"
    }

    private fun intField(projection: TextProjection, name: String): IntArray {
        val f = projection.javaClass.getDeclaredField(name)
        f.isAccessible = true
        return f.get(projection) as IntArray
    }

    private fun boolField(projection: TextProjection, name: String): BooleanArray {
        val f = projection.javaClass.getDeclaredField(name)
        f.isAccessible = true
        return f.get(projection) as BooleanArray
    }

    private fun snapshot(projection: TextProjection): String {
        val starts = intField(projection, "starts")
        val ends = intField(projection, "ends")
        val inherited = boolField(projection, "inherited")
        return "len=" + projection.length +
            ";origin=" + projection.originLength +
            ";starts=[" + starts.joinToString(",") + "]" +
            ";ends=[" + ends.joinToString(",") + "]" +
            ";inherited=[" + inherited.joinToString(",") + "]"
    }

    private fun keep(name: String, html: String?, redirectUrl: URL? = null): String {
        val projection = TextProjection(html?.length ?: 0)
        val text = HtmlFormatter.formatKeepImgMapped(html, redirectUrl, projection)
        return page(name, text, projection)
    }

    private fun unescape(name: String, input: String): String {
        val projection = TextProjection(input.length)
        val text = input.unescapeHtml4Mapped(projection)
        return page(name, text, projection)
    }

    private fun unescapeSafe(name: String, input: String): String {
        val text = try {
            input.unescapeHtml4Mapped(null)
        } catch (e: Exception) {
            "<ERROR>"
        }
        return page(name, text)
    }

    private fun mapped(name: String, input: String, regex: Regex, replacement: String): String {
        val projection = TextProjection(input.length)
        val text = input.replaceMapped(regex, replacement, projection)
        return page(name, text, projection)
    }

    private fun mappedNull(name: String, input: String, regex: Regex, replacement: String): String =
        page(name, input.replaceMapped(regex, replacement, null))

    @JvmStatic
    fun main(args: Array<String>) {
        val out = ArrayList<String>()

        // ---- format：15 场景之外的 JVM/正则边界 ----
        out.add(page("f01_tail_ascii_ws", HtmlFormatter.format("a \t\n")))
        out.add(page("f02_nbsp_u2028", HtmlFormatter.format("a\u00a0b \u2028")))
        out.add(page("f03_unicode_ws", HtmlFormatter.format("a\u00a0\u2000\u2007\u202f\ufeff\u3000b")))
        out.add(page("f04_comment_gt", HtmlFormatter.format("前<!-- a > b -->后")))
        out.add(page("f05_tag_prefix", HtmlFormatter.format("<division>x</division>")))
        out.add(page("f06_upper_img", HtmlFormatter.format("<IMG SRC=\"a.png\">x")))
        out.add(page("f07_tag_no_space", HtmlFormatter.format("<br>x</br>")))
        out.add(page("f08_attr_gt2", HtmlFormatter.format("<a title='x>y' href='z'>T</a>")))
        out.add(page("f09_entities", HtmlFormatter.format("&#65; &apos; &amp;")))
        out.add(page("f10_multiline", HtmlFormatter.format(" a\n \n b ")))
        out.add(page("f11_only_ws", HtmlFormatter.format(" \n\t ")))
        out.add(page("f12_crlf", HtmlFormatter.format("a\r\nb")))
        out.add(page("f13_lone_surrogate", HtmlFormatter.format("\uD800a\uDC00")))
        out.add(page("f14_fullwidth", HtmlFormatter.format("　a　")))
        out.add(page("f15_trailing_u2028_space", HtmlFormatter.format("a \u2028")))
        out.add(page("f16_trailing_nel_space", HtmlFormatter.format("a \u0085")))
        out.add(page("f17_trailing_ls", HtmlFormatter.format("a\u2028")))
        out.add(page("f18_bom", HtmlFormatter.format("a\ufeff b")))
        out.add(page("f19_br_attr", HtmlFormatter.format("a<br class=x>b")))
        out.add(page("f20_img_upper_attr", HtmlFormatter.format("<img SRC='a.png'>")))

        // ---- formatKeepImg / formatKeepImgMapped ----
        out.add(keep("k01_basic", "<p>甲</p><img src=\"a.png\">乙"))
        out.add(keep("k02_relative_base", "<img src=\"b.png\">", URL("http://example.com/a/")))
        out.add(keep("k03_absolute", "<img src=\"https://cdn/x.png\">", URL("http://example.com/a/")))
        out.add(keep("k04_data_src", "<img data-src=\"a.png\">"))
        out.add(keep("k05_data_attr", "<img data-original=\"o.png\">"))
        out.add(keep("k06_curly", "<img src=\"http://x/{a}.png\">"))
        out.add(keep("k07_curly_param", "<img src=\"http://x/cover,{bookId}\">"))
        out.add(keep("k08_curly_param_space", "<img src=\"http://x/cover , {bookId}\">"))
        out.add(keep("k09_upper_src_attr", "<img SRC=\"A.PNG\">"))
        out.add(keep("k10_upper_tag", "<IMG SRC=\"A.PNG\">"))
        out.add(keep("k11_empty_data", "<img data-x=\"\">"))
        out.add(keep("k12_data_url", "<img src=\"data:image/png;base64,AAAA\">"))
        out.add(keep("k13_javascript_null_base", "<img src=\"javascript:alert(1)\">"))
        out.add(keep("k14_two_imgs", "甲<img src=\"a.png\">乙<img data-src=\"b.png\">丙"))
        out.add(keep("k15_no_img", "<p>纯文本</p>"))
        out.add(keep("k16_gt_in_attr", "<img alt=\">\" src=\"a.png\">"))
        out.add(keep("k17_src_and_data_src", "<img src=\"a.png\" data-src=\"b.png\">"))
        out.add(keep("k18_projection_long", "<div>前言</div><img src=\"img/1.png\"><p>后记</p>"))
        out.add(keep("k19_param_braces", "<img src=\"http://x/cover,{a}{b}\">"))
        out.add(keep("k20_upper_tag_lower_src", "<IMG src=\"a.png\">"))
        out.add(keep("k21_null", null))
        out.add(keep("k22_base_no_slash", "<img src=\"b.png\">", URL("http://example.com/a")))
        out.add(keep("k23_base_query", "<img src=\"../c.png?q=2\">", URL("http://example.com/a/b?x=1#f")))
        out.add(keep("k24_root", "<img src=\"/root.png\">", URL("http://example.com/a/")))
        out.add(keep("k25_network_path", "<img src=\"//cdn/x.png\">", URL("http://example.com/a/")))
        out.add(keep("k26_query_only", "<img src=\"?q=1\">", URL("http://example.com/a/")))
        out.add(keep("k27_fragment", "<img src=\"#frag\">", URL("http://example.com/a/")))
        out.add(keep("k28_dot_segments", "<img src=\"./x/../y.png\">", URL("http://example.com/a/")))
        out.add(keep("k29_space", "<img src=\"x y.png\">", URL("http://example.com/a/")))
        out.add(keep("k30_empty_data_base", "<img data-x=\"\">", URL("http://example.com/a/")))
        out.add(keep("k31_base_fragment", "<img src=\"b.png\">", URL("http://example.com/a/b?x=1#f")))
        out.add(keep("k32_dotdot_no_slash", "<img src=\"../x.png\">", URL("http://example.com/a")))
        out.add(keep("k33_unicode", "<img src=\"中.png\">", URL("http://example.com/a/")))
        out.add(keep("k34_dotdot2", "<img src=\"../../x.png\">", URL("http://example.com/a/")))
        out.add(keep("k35_empty_base_path", "<img src=\"./x/../y.png\">", URL("http://example.com")))
        out.add(keep("k36_query_no_slash", "<img src=\"?q=1\">", URL("http://example.com/a")))
        out.add(keep("k37_mixed_dot", "<img src=\"x/../../y.png\">", URL("http://example.com/a")))
        out.add(keep("k38_empty_base_root_dotdot", "<img src=\"/../x.png\">", URL("http://example.com")))

        // ---- unescapeHtml4Mapped ----
        out.add(unescape("u01_named", "&amp;&lt;&gt;&quot;&nbsp;&copy;"))
        out.add(unescape("u02_apos_unknown", "&apos; &AMP; &foo; &copy"))
        out.add(unescape("u03_longest", "&not; &notin; &notit; &notin"))
        out.add(unescape("u04_numeric", "&#65;&#x41;&#X41;&#00065;&#x0041;"))
        out.add(unescape("u05_no_semicolon", "&#65 &#x41 &#;&#x;"))
        out.add(unescape("u06_surrogates", "&#xD800;&#55296;&#xDFFF;&#x1F600;&#x10FFFF;"))
        out.add(unescape("u07_mixed", "x&#x41;y&amp;z\uD83D\uDE00&nbsp;"))
        out.add(unescape("u08_overflow", "&#xFFFFFFFF;"))
        out.add(unescapeSafe("u09_error", "&#x110000;"))
        out.add(unescape("u10_empty", ""))
        out.add(unescape("u11_entity_at_end", "abc&amp;"))
        out.add(unescape("u12_repeated", "&amp;&amp;&amp;&nbsp;&nbsp;"))
        out.add(unescape("u13_iso", "&Auml;&szlig;&yen;&frac12;"))
        out.add(unescape("u14_html40", "&Alpha;&rarr;&hearts;&OElig;&thetasym;"))
        val allNamed = (EntityArrays.BASIC_UNESCAPE.keys + EntityArrays.ISO8859_1_UNESCAPE.keys +
            EntityArrays.HTML40_EXTENDED_UNESCAPE.keys).map { it.toString() }.sorted().joinToString(" ")
        out.add(unescape("u15_all_named", allNamed))
        out.add(unescape("u16_lone_before", "\uD800&amp;\uDC00"))
        out.add(unescape("u17_bad_numeric", "&#-1;&#+1;&# 65;&#xG;&#12a;&#xZZ;"))

        // ---- TextProjection 纯逻辑 ----
        out.add(page("p01_new", snapshot(TextProjection(5))))
        out.add(run {
            val p = TextProjection(6)
            p.replace(1, 4, 2)
            page("p02_replace", snapshot(p))
        })
        out.add(run {
            val p = TextProjection(6)
            p.replace(2, 5, 3, false)
            page("p03_replace_no_inherit", snapshot(p))
        })
        out.add(run {
            val p = TextProjection(6)
            p.replace(listOf(TextProjection.Edit(1, 3, 2), TextProjection.Edit(4, 4, 1)))
            page("p04_replace_list", snapshot(p))
        })
        out.add(run {
            val p = TextProjection(6)
            p.rebuild(listOf(
                TextProjection.Piece(0, 2),
                TextProjection.Piece(2, 4, 3),
                TextProjection.Piece(4, 6)
            ))
            page("p05_rebuild", snapshot(p))
        })
        out.add(page("p06_slice", snapshot(TextProjection(10).slice(2, 7))))
        out.add(run {
            val p = TextProjection(10)
            val a = p.slice(0, 3)
            val b = p.slice(5, 7)
            p.join(listOf(a, b), 2, 1)
            page("p07_join", snapshot(p))
        })
        out.add(run {
            val p = TextProjection(4)
            val ok = p.bindWhitespace("a\u3000 b", "a b")
            page("p08_bind_true", snapshot(p) + ";ok=" + ok)
        })
        out.add(run {
            val p = TextProjection(3)
            val ok = p.bindWhitespace("a\u00a0b", "a b")
            page("p09_bind_false", snapshot(p) + ";ok=" + ok)
        })
        out.add(run {
            val p = TextProjection(8)
            p.replace(2, 6, 2)
            val ranges = p.ranges(0, p.originLength)
            page("p10_ranges", snapshot(p) + ";ranges=" + ranges.joinToString(",") { it.first.toString() + "-" + it.last })
        })
        out.add(run {
            val p = TextProjection(6)
            p.replace(1, 3, 1)
            val boundaries = (0..p.originLength).joinToString(",") { p.boundary(it)?.toString() ?: "null" }
            page("p11_boundary", snapshot(p) + ";boundary=" + boundaries)
        })
        out.add(page("p12_empty", snapshot(TextProjection(0))))
        out.add(run {
            val p = TextProjection(4)
            p.rebuild(listOf(TextProjection.Piece(0, 1), TextProjection.Piece(1, 3, 0), TextProjection.Piece(3, 4)))
            page("p13_rebuild_zero", snapshot(p))
        })
        out.add(run {
            val p = TextProjection(5)
            p.replace(listOf(TextProjection.Edit(2, 4, 1, true, true)))
            page("p14_replace_previous", snapshot(p))
        })
        out.add(run {
            val p = TextProjection(6)
            p.replace(1, 4, 2)
            val styling = p.ranges(0, 6, true)
            page("p15_ranges_styling", snapshot(p) + ";ranges=" + styling.joinToString(",") { it.first.toString() + "-" + it.last })
        })

        // ---- replaceMapped：Java appendReplacement / Kotlin replace 的替换串语法 ----
        out.add(mapped("e01_group", "a1b22c", Regex("(\\d+)"), "<$1>"))
        out.add(mapped("e02_whole", "a1b", Regex("(\\d)"), "[$0|$1]"))
        out.add(mapped("e03_dollar_escape", "a1b", Regex("(\\d)"), "\\$1"))
        out.add(mapped("e04_backslash", "a1b", Regex("\\d"), "\\\\"))
        out.add(mapped("e05_named", "a1b", Regex("(?<num>\\d)"), "\${num}-\${num}"))
        out.add(mapped("e06_unmatched", "ab", Regex("(a)|(b)"), "$2$1"))
        out.add(mapped("e07_no_match", "abc", Regex("z"), "$1"))
        out.add(mapped("e08_empty_replacement", "abc", Regex("b"), ""))
        out.add(mapped("e09_zero_width", "abc", Regex("(?=b)"), "X"))
        out.add(mapped("e10_multi_zero", "abc", Regex("\\b"), "-"))
        out.add(mappedNull("n01_group", "a1b22c", Regex("(\\d+)"), "<$1>"))
        out.add(mappedNull("n02_whole", "a1b", Regex("(\\d)"), "[$0|$1]"))
        out.add(mappedNull("n03_dollar_escape", "a1b", Regex("(\\d)"), "\\$1"))
        out.add(mappedNull("n04_backslash", "a1b", Regex("\\d"), "\\\\"))
        out.add(mappedNull("n05_named", "a1b", Regex("(?<num>\\d)"), "\${num}-\${num}"))
        out.add(mappedNull("n06_zero_width", "abc", Regex("(?=b)"), "X"))

        println("[" + out.joinToString(",") + "]")
    }

    private inline fun run(block: () -> String): String = block()
}
