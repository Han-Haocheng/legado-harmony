package io.legado.app.model.reader

import io.legado.app.data.entities.Book
import io.legado.app.data.entities.BookChapter
import io.legado.app.data.entities.BookSource
import io.legado.app.data.entities.ContentRule
import io.legado.app.feature.reader.core.source.ReaderChapterSource
import io.legado.app.help.book.BookContent

object Main {
    private val scenarios = LinkedHashMap<String, MutableList<String>>()

    private fun rec(scenario: String, s: String) {
        scenarios.getOrPut(scenario) { mutableListOf() }.add(s)
    }

    private fun esc(s: String): String {
        val b = StringBuilder()
        for (c in s) {
            when (c) {
                '"' -> b.append("\\\"")
                '\\' -> b.append("\\\\")
                '\n' -> b.append("\\n")
                else -> if (c.code < 0x20) b.append("\\u%04x".format(c.code)) else b.append(c)
            }
        }
        return b.toString()
    }

    private fun render(): String {
        val sb = StringBuilder("[")
        var first = true
        for ((name, rows) in scenarios) {
            if (!first) sb.append(',')
            first = false
            sb.append("{\"scenario\":\"").append(esc(name)).append("\",\"pages\":[")
            rows.forEachIndexed { i, row ->
                if (i > 0) sb.append(',')
                sb.append("{\"text\":\"").append(esc(row)).append("\"}")
            }
            sb.append("]}")
        }
        sb.append(']')
        return sb.toString()
    }

    private fun brief(i: ReaderChapterInput): String =
        "book=" + i.book.bookUrl + "|bs=" + (i.bookSource?.bookUrl ?: "null") +
            "|ch=" + i.chapter.index + "|title=" + i.displayTitle +
            "|content=" + i.content.textList.joinToString(",") + "|sameTitle=" + i.content.sameTitleRemoved +
            "|src=" + i.source.chapterIndex + "|" + i.source.title +
            "|hashes=" + i.contentHash + "/" + i.contentProcessesHash + "/" + i.sourceHash + "/" + i.bookSourceHash +
            "|gen=" + i.pageEstimateGeneration + "|cast=" + i.castRenderHash

    private fun input(
        book: Book = Book("u1", "书一", false),
        bookSource: BookSource? = BookSource("s1", ContentRule("pay")),
        chapter: BookChapter = BookChapter(1, "章一", true, false),
        displayTitle: String = "显示标题",
        content: BookContent = BookContent(false, listOf("段一", "段二")),
        source: ReaderChapterSource = ReaderChapterSource(1, "源标题"),
        contentHash: Int = 11,
        contentProcessesHash: Int = 22,
        sourceHash: Int = 33,
        bookSourceHash: Int = 44,
        pageEstimateGeneration: Long = 55L,
        castRenderHash: Int = 0,
    ): ReaderChapterInput = ReaderChapterInput(
        book = book,
        bookSource = bookSource,
        chapter = chapter,
        displayTitle = displayTitle,
        content = content,
        source = source,
        contentHash = contentHash,
        contentProcessesHash = contentProcessesHash,
        sourceHash = sourceHash,
        bookSourceHash = bookSourceHash,
        pageEstimateGeneration = pageEstimateGeneration,
        castRenderHash = castRenderHash,
    )

    @JvmStatic
    fun main(args: Array<String>) {
        // s1 字段与默认值
        rec("s1_fields", brief(input()))
        rec("s1_fields", brief(input(castRenderHash = 7, pageEstimateGeneration = 900L)))

        // s2 isPayable 判定矩阵
        rec("s2_is_payable", "allPayable=" + input().isPayable)
        rec("s2_is_payable", "local=" + input(book = Book("u1", "书一", true)).isPayable)
        rec("s2_is_payable", "noSource=" + input(bookSource = null).isPayable)
        rec("s2_is_payable", "payActionNull=" + input(bookSource = BookSource("s1", ContentRule(null))).isPayable)
        rec("s2_is_payable", "payActionBlank=" + input(bookSource = BookSource("s1", ContentRule("   "))).isPayable)
        rec("s2_is_payable", "notVip=" + input(chapter = BookChapter(1, "章一", false, false)).isPayable)
        rec("s2_is_payable", "paid=" + input(chapter = BookChapter(1, "章一", true, true)).isPayable)

        // s3 ReaderChapterInputWindow 默认值与显式传参
        val empty = ReaderChapterInputWindow()
        rec("s3_window", "empty=" + (empty.previous == null) + "/" + (empty.current == null) + "/" +
            (empty.next == null) + "/" + (empty.nextPlus == null))
        val cur = input(displayTitle = "当前")
        val window = ReaderChapterInputWindow(
            previous = input(displayTitle = "上一章"),
            current = cur,
            next = input(displayTitle = "下一章"),
            nextPlus = input(displayTitle = "下下章"),
        )
        rec("s3_window", "titles=" + window.previous?.displayTitle + "/" + window.current?.displayTitle + "/" +
            window.next?.displayTitle + "/" + window.nextPlus?.displayTitle)

        print(render())
    }
}
