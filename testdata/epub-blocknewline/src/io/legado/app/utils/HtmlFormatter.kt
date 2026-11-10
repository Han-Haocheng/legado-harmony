package io.legado.app.utils

import io.legado.app.domain.model.TextProjection
import io.legado.app.model.analyzeRule.AnalyzeUrl
import java.net.URL

// 程序化抽取：上游 HtmlFormatter.kt 的 11-17 / 42-49 / 75-89 / 155-194 行。
@Suppress("RegExpRedundantEscape")
object HtmlFormatter {
        private val nbspRegex = "(&nbsp;)+".toRegex()
        private val espRegex = "(&ensp;|&emsp;)".toRegex()
        private val noPrintRegex = "(&thinsp;|&zwnj;|&zwj;|\u2009|\u200C|\u200D)".toRegex()
        private val wrapHtmlRegex = "</?(?:div|p|br|hr|h\\d|article|dd|dl)[^>]*>".toRegex()
        private val commentRegex = "<!--[^>]*-->".toRegex() //注释
        private val notImgHtmlRegex = "</?(?!img)[a-zA-Z]+(?=[ >])[^<>]*>".toRegex()
        private val otherHtmlRegex = "</?[a-zA-Z]+(?=[ >])[^<>]*>".toRegex()

        private val formatImagePattern = Regex(
            "<img[^>]*\\ssrc\\s*=\\s*['\"]([^'\"{>]*\\{(?:[^{}]|\\{[^}>]+\\})+\\})['\"][^>]*>|<img[^>]*\\s(?:data-src|src)\\s*=\\s*['\"]([^'\">]+)['\"][^>]*>|<img[^>]*\\sdata-[^=>]*=\\s*['\"]([^'\">]*)['\"][^>]*>",
            RegexOption.IGNORE_CASE
        )
        private val indent1Regex = "\\s*\\n+\\s*".toRegex()
        private val indent2Regex = "^[\\n\\s]+".toRegex()
        private val lastRegex = "[\\n\\s]+$".toRegex()
        private const val PARAGRAPH_INDENT = "　　"

        fun format(html: String?, otherRegex: Regex = otherHtmlRegex): String =
            format(html, otherRegex, "　　")

        private fun format(html: String?, otherRegex: Regex, paragraphIndent: String, projection: TextProjection? = null): String {
            html ?: return ""
            return html.replaceMapped(nbspRegex, " ", projection)
                .replaceMapped(espRegex, " ", projection)
                .replaceMapped(noPrintRegex, "", projection)
                .replaceMapped(wrapHtmlRegex, "\n", projection)
                .replaceMapped(commentRegex, "", projection)
                .replaceMapped(otherRegex, "", projection)
                .replaceMapped(indent1Regex, "\n$paragraphIndent", projection)
                .replaceMapped(indent2Regex, paragraphIndent, projection)
                .replaceMapped(lastRegex, "", projection)
        }

        fun formatKeepImg(html: String?, redirectUrl: URL? = null): String = formatKeepImgMapped(html, redirectUrl, null)

        internal fun formatKeepImgMapped(html: String?, redirectUrl: URL? = null, projection: TextProjection?): String {
            html ?: return ""
            val keepImgHtml = format(html, notImgHtmlRegex, "　　", projection)

            //正则的“|”处于顶端而不处于（）中时，具有类似||的熔断效果，故以此机制简化原来的代码
            var appendPos = 0
            val sb = StringBuilder()
            val edits = mutableListOf<TextProjection.Edit>()
            for (m in formatImagePattern.findAll(keepImgHtml)) {
                var param = ""
                val before = sb.length
                sb.append(
                    keepImgHtml.substring(appendPos, m.range.first), "<img src=\"${
                        NetworkUtils.getAbsoluteURL(
                            redirectUrl,
                            m.groups[1]?.value?.let {
                                val urlMatch = AnalyzeUrl.paramPattern.find(it)
                                if (urlMatch != null) {
                                    param = ',' + it.substring(urlMatch.range.last + 1)
                                    it.substring(0, urlMatch.range.first)
                                } else it
                            } ?: m.groups[2]?.value ?: m.groups[3]!!.value
                        ) + param
                    }\">"
                )
                if (projection != null) edits += TextProjection.Edit(m.range.first, m.range.last + 1,
                    sb.length - before - (m.range.first - appendPos))
                appendPos = m.range.last + 1
            }
            if (appendPos < keepImgHtml.length) sb.append(
                keepImgHtml.substring(
                    appendPos,
                    keepImgHtml.length
                )
            )
            projection?.replace(edits)
            return sb.toString()
        }
}
