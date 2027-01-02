package org.jsoup.nodes

/**
 * [case-glue] 边界替身：Jsoup.parse(html).text() 的最小实现。
 * 去注释/script/style → 剥标签 → 解码常见 HTML 实体 → 空白折叠（与产品 HtmlFormatter.htmlToReadableText 同口径）。
 */
class Document(private val html: String) {
    fun text(): String {
        var s = html.replace(Regex("<!--[\\s\\S]*?-->"), " ")
        s = s.replace(Regex("<(script|style)\\b[^>]*>[\\s\\S]*?</\\1\\s*>", RegexOption.IGNORE_CASE), " ")
        s = s.replace(Regex("<[^>]*>"), " ")
        s = decodeEntities(s)
        return s.replace(Regex("\\s+"), " ").trim()
    }

    private fun decodeEntities(text: String): String {
        var out = text
        out = out.replace("&nbsp;", "\u00A0")
        out = Regex("&#x([0-9a-fA-F]+);").replace(out) { m ->
            val cp = m.groupValues[1].toIntOrNull(16)
            if (cp != null && cp in 0..0x10FFFF) String(Character.toChars(cp)) else m.value
        }
        out = Regex("&#([0-9]+);").replace(out) { m ->
            val cp = m.groupValues[1].toIntOrNull()
            if (cp != null && cp in 0..0x10FFFF) String(Character.toChars(cp)) else m.value
        }
        return out
            .replace("&lt;", "<").replace("&gt;", ">")
            .replace("&quot;", "\"").replace("&apos;", "'")
            .replace("&amp;", "&")
    }
}
