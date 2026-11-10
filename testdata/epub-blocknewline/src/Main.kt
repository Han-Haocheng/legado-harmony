package io.legado.app.blocknl

import io.legado.app.utils.HtmlFormatter
import io.legado.app.utils.replaceMapped
import io.legado.app.utils.unescapeHtml4Mapped
import org.jsoup.Jsoup
import java.io.File

/**
 * EPUB 块级换行基准 harness。
 *
 * 上游链路（EpubFile.getBody + LocalBookSemanticHtml.plainText）：
 *   xhtml -> Jsoup.parse(xhtml) -> body() -> outerHtml()（默认 prettyPrint=true）
 *         -> LocalBookSemanticHtml.plainText = HtmlFormatter.formatKeepImg + unescapeHtml4
 *
 * 本 harness 输出：
 *   [{"scenario":"<相对路径>","pages":[{"text":"<reader text>","pretty":"<jsoup prettyPrint>"}]}]
 *
 * text/pretty 逐 code unit 编码成 \uXXXX，避免孤立代理项在 UTF-8 stdout 上丢字节。
 * 稳定性：不读时间/随机数/绝对路径；文件按相对路径排序。
 */
private fun enc(s: String): String {
    val sb = StringBuilder(s.length + 16)
    for (c in s) {
        val code = c.code
        when {
            c == '\\' -> sb.append("\\\\")
            c == '"' -> sb.append("\\\"")
            code < 0x20 -> sb.append("\\u").append(code.toString(16).padStart(4, '0'))
            code < 0x7f -> sb.append(c)
            else -> sb.append("\\u").append(code.toString(16).padStart(4, '0'))
        }
    }
    return sb.toString()
}

/** 与 LocalBookSemanticHtml.plainTextMapped(html, decodeEntities = true, projection = null) 等价 */
private fun plainText(html: String): String {
    val text = HtmlFormatter.formatKeepImgMapped(html, null, null)
    return text.replaceMapped("&lt;img", "&lt; img", null, ignoreCase = true).unescapeHtml4Mapped(null)
}

private val EXTENSIONS = setOf("xhtml", "html", "htm")

fun main() {
    val root = File(System.getenv("BLOCKNL_CORPUS") ?: "corpus")
    require(root.isDirectory) { "corpus dir not found: " + root.absolutePath }
    val files = root.walkTopDown()
        .filter { it.isFile && it.extension.lowercase() in EXTENSIONS }
        .map { it.relativeTo(root).invariantSeparatorsPath to it }
        .sortedBy { it.first }
        .toList()
    val out = StringBuilder()
    out.append("[")
    files.forEachIndexed { index, pair ->
        if (index > 0) out.append(",")
        val html = pair.second.readText()
        val pretty = Jsoup.parse(html).body().outerHtml()
        val text = plainText(pretty)
        out.append("{\"scenario\":\"").append(pair.first).append("\",\"pages\":[{\"text\":\"")
            .append(enc(text)).append("\",\"pretty\":\"").append(enc(pretty)).append("\"}]}")
    }
    out.append("]")
    println(out)
}
