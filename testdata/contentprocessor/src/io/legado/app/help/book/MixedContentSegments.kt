package io.legado.app.help.book

/**
 * 正文里 <usehtml> 富文本通道的切分与拼接。**抽取版**：只保留纯文本部分。
 *
 * 与上游 app/src/main/java/io/legado/app/help/book/MixedContentSegments.kt（113 行）的差异：
 *   1. 删掉 toPlainText()：依赖 jsoup + SemanticChapterBridge.htmlParagraphsText，
 *      且只被 ContentProcessor 的「用户编辑」阶段调用（本抽取版未翻译该阶段）。
 *   2. 删掉 transformHtmlText()：jsoup 解析 DOM 后改文本节点。ContentProcessor 里两处调用它：
 *      - 简繁转换的 rich 分支：抽取版退化为恒等（ContentProcessor 里就地注明）；
 *      - 替换净化的 rich 分支：上游本来就传 { it }，不受影响。
 *   3. 删掉 transformPlainTextMapped()：只为 TextProjection 服务，本案例整条投影路径已剥离。
 *   4. useHtmlRegex 由 AppPattern.useHtmlRegex 内联（模式与 flag 完全相同）。
 * 其余方法逐行保留。
 */
internal object MixedContentSegments {
    sealed interface Segment {
        data class Plain(val text: String) : Segment
        data class Rich(val html: String) : Segment
    }

    // 上游: AppPattern.useHtmlRegex = Regex("<usehtml>.*?</usehtml>", RegexOption.DOT_MATCHES_ALL)
    private val useHtmlRegex = Regex("<usehtml>.*?</usehtml>", RegexOption.DOT_MATCHES_ALL)

    fun split(content: String): List<Segment> = buildList {
        var cursor = 0
        useHtmlRegex.findAll(content).forEach { match ->
            if (cursor < match.range.first) add(Segment.Plain(content.substring(cursor, match.range.first)))
            add(Segment.Rich(match.value.removePrefix("<usehtml>").removeSuffix("</usehtml>")))
            cursor = match.range.last + 1
        }
        if (cursor < content.length) add(Segment.Plain(content.substring(cursor)))
    }

    fun transform(content: String, plain: (String) -> String, rich: (String) -> String): String =
        split(content).joinToString("") { segment ->
            when (segment) {
                is Segment.Plain -> plain(segment.text)
                is Segment.Rich -> "<usehtml>${rich(segment.html)}</usehtml>"
            }
        }

    private val legacyTag = Regex("""<(?:(?:"[^"]*")|(?:'[^']*')|[^'">])*>""")

    fun transformPlainText(text: String, transform: (String) -> String): String {
        var cursor = 0
        return buildString {
            legacyTag.findAll(text).forEach { tag ->
                append(transform(text.substring(cursor, tag.range.first)))
                append(tag.value)
                cursor = tag.range.last + 1
            }
            append(transform(text.substring(cursor)))
        }
    }

    /** Shared with final processing and the edit adapter, so their paragraph spaces agree. */
    fun paragraphs(content: String, indent: String, adaptHtml: Boolean, firstUnindented: Boolean = false): List<String> = buildList {
        fun plain(text: String) {
            text.split("\n").forEach { line ->
                val value = line.trim { it.code <= 0x20 || it == '　' }
                if (value.isNotEmpty()) add(if (firstUnindented && isEmpty()) value else indent + value)
            }
        }
        if (!adaptHtml) plain(content)
        else split(content).forEach { segment ->
            when (segment) {
                is Segment.Plain -> plain(segment.text)
                is Segment.Rich -> add("<usehtml>${segment.html}</usehtml>")
            }
        }
    }
}
