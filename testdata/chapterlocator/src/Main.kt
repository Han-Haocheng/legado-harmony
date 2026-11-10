package bookhelpcase

import io.legado.app.data.entities.Book
import io.legado.app.data.entities.BookChapter
import io.legado.app.help.book.BookHelp
import io.legado.app.utils.StringUtils

/**
 * golden harness（必须放在 --src 内：gen-golden 的 jvm 分支只编译 --src）。
 *
 * 每个场景（Cases.records 一条）产出一组 page，page 就是一行「键=值」文本；
 * 输出稳定 JSON（无时间戳、无随机数、无绝对路径），一次性 println。
 *
 * 设计要点：
 *   - 章节列表类场景除最终 index 外，还逐章输出 getChapterNum / getPureChapterName，
 *     这样正则方言、fullToHalf、中文数字的差异会在具体章节名上暴露，而不是只看到一个不同的 index。
 *   - Jaccard 直接输出 double 的 IEEE-754 原始位（java.lang.Long.toHexString），
 *     避免 Kotlin/JS 的浮点格式化差异干扰比对。
 */
private const val LIST_PAGE_LIMIT = 64

/** 稳定转义：控制字符 / 不可见字符 / 代理项 -> 字面 \uXXXX；其余原样（CJK 保持可读）。 */
internal fun esc(text: String): String {
    val sb = StringBuilder(text.length + 8)
    for (i in text.indices) {
        val c = text[i].code
        if (needsEscape(c)) {
            sb.append("\\u").append(c.toString(16).uppercase().padStart(4, '0'))
        } else {
            sb.append(text[i])
        }
    }
    return sb.toString()
}

internal fun needsEscape(c: Int): Boolean =
    c < 0x20 || c == 0x7F || c == 0xA0 || c == 0xAD || c == 0x1680 ||
        (c >= 0x2000 && c <= 0x206F) || c == 0x3000 || c == 0xFEFF || (c >= 0xD800 && c <= 0xDFFF)

/** JSON 字符串字面量（内容已由 esc 处理，这里只处理 JSON 自身的引号与反斜杠）。 */
internal fun jsonStr(text: String): String {
    val sb = StringBuilder(text.length + 8)
    sb.append('"')
    for (i in text.indices) {
        val ch = text[i]
        if (ch == '"') sb.append("\\\"") else if (ch == '\\') sb.append("\\\\") else sb.append(ch)
    }
    sb.append('"')
    return sb.toString()
}

/** Double 的 IEEE-754 原始位（16 位小写十六进制），跨语言可逐字节比对。 */
internal fun bitsHex(value: Double): String =
    java.lang.Long.toHexString(java.lang.Double.doubleToRawLongBits(value)).padStart(16, '0')

internal fun chaptersOf(titles: List<String>): List<BookChapter> = titles.map { BookChapter(title = it) }

internal fun appendChapterPages(pages: MutableList<String>, titles: List<String>) {
    var i = 0
    while (i < titles.size && i < LIST_PAGE_LIMIT) {
        val title = titles[i]
        pages.add("ch|" + i + "|num=" + BookHelp.getChapterNum(title) + "|pure=" + esc(BookHelp.getPureChapterName(title)))
        i++
    }
    if (titles.size > LIST_PAGE_LIMIT) {
        pages.add("ch|truncated|of=" + titles.size)
    }
}

internal fun pagesOf(rec: Cases.Rec): List<String> {
    val pages = ArrayList<String>()
    when (rec.kind) {
        "locate" -> {
            val result = BookHelp.getDurChapter(rec.n, rec.a, chaptersOf(rec.list), rec.m)
            pages.add("loc|i=" + rec.n + "|sz=" + rec.m + "|t=" + rec.list.size + "|idx=" + result)
            pages.add("old|num=" + BookHelp.getChapterNum(rec.a) + "|pure=" + esc(BookHelp.getPureChapterName(rec.a)))
            appendChapterPages(pages, rec.list)
        }
        "locate_null" -> {
            val result = BookHelp.getDurChapter(rec.n, null, chaptersOf(rec.list), rec.m)
            pages.add("loc|null|i=" + rec.n + "|sz=" + rec.m + "|t=" + rec.list.size + "|idx=" + result)
            pages.add("old|null|num=" + BookHelp.getChapterNum(null) + "|pure=" + esc(BookHelp.getPureChapterName(null)))
            appendChapterPages(pages, rec.list)
        }
        "book" -> {
            val book = Book(durChapterIndex = rec.n, durChapterTitle = rec.a, totalChapterNum = rec.m)
            val result = BookHelp.getDurChapter(book, chaptersOf(rec.list))
            pages.add("book|i=" + rec.n + "|sz=" + rec.m + "|t=" + rec.list.size + "|idx=" + result)
        }
        "name" -> pages.add("name|in=" + esc(rec.a) + "|out=" + esc(BookHelp.formatBookName(rec.a)))
        "author" -> pages.add("author|in=" + esc(rec.a) + "|out=" + esc(BookHelp.formatBookAuthor(rec.a)))
        "chapnum" -> pages.add("num|in=" + esc(rec.a) + "|out=" + BookHelp.getChapterNum(rec.a))
        "chapnum_null" -> pages.add("num|null|out=" + BookHelp.getChapterNum(null))
        "pure" -> pages.add("pure|in=" + esc(rec.a) + "|out=" + esc(BookHelp.getPureChapterName(rec.a)))
        "pure_null" -> pages.add("pure|null|out=" + esc(BookHelp.getPureChapterName(null)))
        "f2h" -> pages.add("f2h|in=" + esc(rec.a) + "|out=" + esc(StringUtils.fullToHalf(rec.a)))
        "chn" -> pages.add("chn|in=" + esc(rec.a) + "|out=" + StringUtils.chineseNumToInt(rec.a))
        "s2i" -> pages.add("s2i|in=" + esc(rec.a) + "|out=" + StringUtils.stringToInt(rec.a))
        "s2i_null" -> pages.add("s2i|null|out=" + StringUtils.stringToInt(null))
        "jac" -> pages.add(
            "jac|a=" + esc(rec.a) + "|b=" + esc(rec.b) + "|bits=" + bitsHex(BookHelp.jaccardSimilarity.apply(rec.a, rec.b))
        )
        else -> throw IllegalStateException("unknown kind: " + rec.kind)
    }
    return pages
}

object Main {
    @JvmStatic
    fun main(args: Array<String>) {
        val sb = StringBuilder()
        sb.append('[')
        Cases.records.forEachIndexed { index, rec ->
            if (index > 0) sb.append(',')
            sb.append("{\"scenario\":").append(jsonStr(rec.id)).append(",\"pages\":[")
            val pages = pagesOf(rec)
            pages.forEachIndexed { i, text ->
                if (i > 0) sb.append(',')
                sb.append("{\"text\":").append(jsonStr(text)).append('}')
            }
            sb.append("]}")
        }
        sb.append(']')
        println(sb.toString())
    }
}
