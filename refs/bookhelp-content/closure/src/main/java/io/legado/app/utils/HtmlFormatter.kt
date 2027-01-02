// [case-generated] 由 prepare.mjs 从 pin 2e2c63c3a7d2786719919fd0b11a197af9cf29bd 的 utils/HtmlFormatter.kt 逐字抽取片段生成；
// 抽取行区间：19-36（countReadableTextLength 的 6 个专用正则 + 注释）, 233-244（countReadableTextLength）。
package io.legado.app.utils

import org.jsoup.Jsoup

object HtmlFormatter {
    // 字数统计专用：正文里携带的图片 Base64/SVG 源码不能计入字数。
    // 容器型媒体标签整体连内容一起删除(base64、SVG 路径数据都藏在标签内部)
    private val mediaBlockRegex = Regex(
        "(?is)<(script|style|svg|math|video|audio|canvas|picture|iframe|object|embed|figure|template)\\b[^>]*>.*?</\\1\\s*>"
    )
    // 未闭合的 <svg>(后面没有 </svg>): 删到结尾, 避免剩余矢量数据被当成正文
    private val unclosedSvgRegex = Regex("(?is)<svg\\b[^>]*>[\\s\\S]*$")
    // 自闭合/空元素标签(img 的 src 里就是整段 data:image;base64)
    private val voidMediaRegex = Regex(
        "(?is)<(?:img|br|hr|input|source|track|area|col|link|meta)\\b[^>]*/?>"
    )
    // 散落在属性之外的 data: URI 与 XML 声明/doctype
    private val dataUriRegex = Regex(
        "(?i)['\"(]?data:[a-z0-9.+-]+/[a-z0-9.+,-]+(?:;[a-z0-9.+-]+)?(?:;base64)?[^\\s'\"<>)]*['\")]?"
    )
    private val xmlDeclRegex = Regex("(?is)<\\?[\\s\\S]*?\\?>|<!doctype[^>]*>")
    // Markdown 图片/链接语法 ![alt](url)
    private val markdownMediaRegex = Regex("!\\[[^\\]]*\\]\\([^)]*\\)")
    fun countReadableTextLength(content: String?): Int {
        if (content.isNullOrEmpty()) return 0
        var text = mediaBlockRegex.replace(content, "")
        text = unclosedSvgRegex.replace(text, "")
        text = voidMediaRegex.replace(text, "")
        text = markdownMediaRegex.replace(text, "")
        text = xmlDeclRegex.replace(text, "")
        text = dataUriRegex.replace(text, "")
        // 剩余标签与 HTML 实体交给 Jsoup 按纯文本解出
        text = Jsoup.parse(text).text()
        return text.count { !it.isWhitespace() && it != '\u00a0' && it != '\u3000' }
    }
}
