package io.legado.app.help.book

import io.legado.app.data.entities.Book
import io.legado.app.data.entities.BookChapter
import io.legado.app.data.entities.ReplaceRule
import probe.Probe

/** 边界替身：ContentProcessor.get(bookName, bookOrigin) + getContent / getTitleReplaceRules。 */
class ContentProcessor private constructor() {
    companion object {
        var titleRules: List<ReplaceRule> = emptyList()

        fun reset() {
            titleRules = listOf(ReplaceRule(name = "r1", pattern = "a", replacement = "b", isEnabled = true))
        }

        fun get(bookName: String, bookOrigin: String): ContentProcessor {
            Probe.record("contentProcessor.get:" + bookName + "|" + bookOrigin)
            return ContentProcessor()
        }
    }

    fun getTitleReplaceRules(): List<ReplaceRule> = titleRules

    fun getContent(
        book: Book,
        chapter: BookChapter,
        content: String,
        includeTitle: Boolean = true,
        useReplace: Boolean = true,
        chineseConvert: Boolean = true,
        reSegment: Boolean = true,
    ): String {
        Probe.record("contentProcessor.getContent:" + book.bookUrl + "#" + chapter.index +
            "|includeTitle=" + includeTitle + ",useReplace=" + useReplace +
            ",chineseConvert=" + chineseConvert + ",reSegment=" + reSegment +
            ",isVip=" + chapter.isVip + "|content=" + Probe.esc(content))
        var out = content
        if (includeTitle) out = "T[" + chapter.title + "]" + out
        if (useReplace) out = "R(" + out + ")"
        if (chineseConvert) out = "C(" + out + ")"
        if (reSegment) out = "S(" + out + ")"
        return out
    }
}
