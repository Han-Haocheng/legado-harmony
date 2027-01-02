package org.jsoup

import org.jsoup.nodes.Document

/** [case-glue] 边界替身：Jsoup.parse(html).text()（见 Document.text；只覆盖 countReadableTextLength 的纯文本口径）。 */
object Jsoup {
    @JvmStatic
    fun parse(html: String): Document = Document(html)
}
