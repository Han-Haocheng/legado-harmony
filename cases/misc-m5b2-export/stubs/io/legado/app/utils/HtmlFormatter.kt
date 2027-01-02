package io.legado.app.utils

/** 边界替身：HtmlFormatter.format（<br> → 换行；完整净化规则不在本卡可证范围）。 */
object HtmlFormatter {
    fun format(html: String?): String = if (html == null) "" else html.replace("<br>", "\n")
}
