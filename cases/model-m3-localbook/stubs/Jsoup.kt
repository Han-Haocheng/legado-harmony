package org.jsoup

import org.jsoup.nodes.Document

/** [case-glue] 边界替身：org.jsoup.Jsoup.parse -> 本案极简 HTML 解析（见 Nodes.kt 的 HtmlParser）。 */
object Jsoup {
    @JvmStatic
    fun parse(html: String): Document = org.jsoup.nodes.HtmlParser.parse(html)
}
