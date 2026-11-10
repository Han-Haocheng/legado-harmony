package io.legado.app.model.localBook

import io.legado.app.data.entities.Book
import io.legado.app.data.entities.BookChapter
import io.legado.app.data.entities.TxtTocRule
import java.io.File
import java.io.FileInputStream
import java.security.MessageDigest
import java.util.Locale

/**
 * golden 场景 harness（必须放在 --src 内：gen-golden 的 jvm 分支只编译 --src）。
 *
 * 只读 .refs/textfile-case/data 下的固定文件，输出稳定 JSON（无时间戳/随机数/绝对路径）。
 * 数据目录：TEXTFILE_CASE_DATA 环境变量 > 绝对兜底路径。
 *
 * 每个场景产出一组 page：
 *   page0        book|n=<章节数>|wc=<book.wordCount>|cs=<book.charset>|tu=<book.tocUrl>|intro=<book.intro>
 *   page1..n     ch|i|t|s|e|w|v|l|u|b|x（标题/起止字节/字数/是否分卷/层级/url/bookUrl/index）
 *   ct|i|...     正文：len<=200 全量转义；否则 len + sha256 + 前 60 字
 */
object Main {

    // 章节规则：第[零一二三四五六七八九十百千万0-9]+[章节回卷集部篇] 开头的整行
    private const val RULE_CH = "^第[零一二三四五六七八九十百千万0-9]+[章节回卷集部篇].*$"
    // 更宽松的规则：命中数相同，用于验证 selectTxtTocRule 的同分优先（低 serialNumber 胜）
    private const val RULE_LOOSE = "^第.章.*$"
    // 非法正则：验证 onInvalidPattern 跳过分支
    private const val RULE_INVALID = "第["
    // 不命中任何语料
    private const val RULE_NO_MATCH = "^第[0-9]+节"
    // 分卷规则
    private const val VOLUME_RULE = "^第[零一二三四五六七八九十]+卷.*$"

    private val dataDir: File by lazy {
        val env = System.getenv("TEXTFILE_CASE_DATA")
        if (!env.isNullOrEmpty()) File(env)
        else File("/mnt/d/Project/legado-with-MD3/.refs/textfile-case/data")
    }

    private fun ruleCh(serial: Int): TxtTocRule = TxtTocRule(
        id = serial.toLong(), name = "ch${serial}", chapterRule = RULE_CH,
        serialNumber = serial, enable = true,
    )

    private fun ruleChVolume(serial: Int): TxtTocRule = TxtTocRule(
        id = serial.toLong(), name = "chvol${serial}", chapterRule = RULE_CH,
        volumeRule = VOLUME_RULE, serialNumber = serial, enable = true,
    )

    private fun ruleLoose(serial: Int): TxtTocRule = TxtTocRule(
        id = serial.toLong(), name = "loose${serial}", chapterRule = RULE_LOOSE,
        serialNumber = serial, enable = true,
    )

    private fun ruleInvalid(serial: Int): TxtTocRule = TxtTocRule(
        id = serial.toLong(), name = "invalid${serial}", chapterRule = RULE_INVALID,
        serialNumber = serial, enable = true,
    )

    private fun ruleNoMatch(serial: Int): TxtTocRule = TxtTocRule(
        id = serial.toLong(), name = "nomatch${serial}", chapterRule = RULE_NO_MATCH,
        serialNumber = serial, enable = true,
    )

    private class Ctx(
        val file: String,
        charset: String?,
        tocUrl: String,
        rules: List<TxtTocRule>,
        detected: String,
        split: Boolean = false,
        modified: Boolean = false,
        txtBufferSize: Int = 8 * 1024 * 1024,
        maxNoToc: Int = 3000,
    ) {
        val book: Book = Book(
            bookUrl = "file:///textfile-case/" + file,
            originName = file,
            name = file,
            charset = charset,
            tocUrl = tocUrl,
            localModified = modified,
        ).also { it.setSplitLongChapter(split) }
        val textFile: TextFile = TextFile(
            book = book,
            openStream = { FileInputStream(File(dataDir, file)) },
            tocRules = rules,
            maxLengthWithNoTocSetting = maxNoToc,
            detectCharset = { _ -> detected },
            txtBufferSize = txtBufferSize,
        )

        fun toc(): ArrayList<BookChapter> = textFile.getChapterList()

        fun content(toc: List<BookChapter>, i: Int): String = textFile.getContent(toc[i])
    }

    private fun esc(s: String?): String {
        if (s == null) return "null"
        val sb = StringBuilder("\"")
        for (c in s) {
            when (c) {
                '\\' -> sb.append("\\\\")
                '"' -> sb.append("\\\"")
                '\n' -> sb.append("\\n")
                '\r' -> sb.append("\\r")
                '\t' -> sb.append("\\t")
                else -> if (c < ' ') sb.append("\\u%04x".format(c.code)) else sb.append(c)
            }
        }
        return sb.append("\"").toString()
    }

    private fun sha256(s: String): String {
        val d = MessageDigest.getInstance("SHA-256").digest(s.toByteArray(Charsets.UTF_8))
        val sb = StringBuilder()
        for (b in d) sb.append("%02x".format(b.toInt() and 0xFF))
        return sb.toString()
    }

    private fun bookPage(book: Book, toc: List<BookChapter>): String =
        "book|n=" + toc.size + "|wc=" + esc(book.wordCount) + "|cs=" + esc(book.charset) +
            "|tu=" + esc(book.tocUrl) + "|intro=" + esc(book.intro)

    private fun chapterPage(i: Int, ch: BookChapter): String =
        "ch|i=" + i + "|t=" + esc(ch.title) + "|s=" + ch.start + "|e=" + ch.end +
            "|w=" + esc(ch.wordCount) + "|v=" + ch.isVolume + "|l=" + ch.tocLevel +
            "|u=" + esc(ch.url) + "|b=" + esc(ch.bookUrl) + "|x=" + ch.index

    private fun contentPage(i: Int, text: String): String {
        val body = if (text.length <= 200) {
            "|txt=" + esc(text)
        } else {
            "|sha=" + sha256(text) + "|head=" + esc(text.substring(0, 60))
        }
        return "ct|i=" + i + "|len=" + text.length + body
    }

    private fun errorPage(e: Throwable): String = "err|" + e::class.simpleName

    @JvmStatic
    fun main(args: Array<String>) {
        Locale.setDefault(Locale.ROOT)
        val out = StringBuilder("[")
        var first = true

        fun emit(name: String, pages: List<String>) {
            if (!first) out.append(',')
            first = false
            out.append("{\"scenario\":").append(esc(name)).append(",\"pages\":[")
            pages.forEachIndexed { i, p ->
                if (i > 0) out.append(',')
                out.append("{\"text\":").append(esc(p)).append('}')
            }
            out.append("]}")
        }

        fun tocScenario(name: String, ctx: Ctx, contentIndexes: List<Int> = emptyList()) {
            val toc = ctx.toc()
            val pages = mutableListOf(bookPage(ctx.book, toc))
            toc.forEachIndexed { i, ch -> pages.add(chapterPage(i, ch)) }
            for (i in contentIndexes) pages.add(contentPage(i, ctx.content(toc, i)))
            emit(name, pages)
        }

        fun errorScenario(name: String, ctx: Ctx) {
            try {
                ctx.toc()
                emit(name, listOf("no-error"))
            } catch (e: Throwable) {
                emit(name, listOf(errorPage(e)))
            }
        }

        // UTF-8 无 BOM：tocUrl 为空 → 走规则探测；两条规则同分 → 低 serialNumber 胜
        tocScenario(
            "s01_utf8_probe",
            Ctx("utf8_chapters.txt", "UTF-8", "", listOf(ruleCh(1), ruleLoose(2)), "UTF-8")
        )
        // UTF-8 快路径：charset + tocUrl 都已知且未修改 → 跳过探测块
        tocScenario(
            "s02_utf8_fastpath",
            Ctx("utf8_chapters.txt", "UTF-8", RULE_CH, listOf(ruleCh(1)), "UTF-8")
        )
        // GBK：charset 为 null → 探测编码，再探测规则；并读正文
        tocScenario(
            "s03_gbk_detect",
            Ctx("gbk_chapters.txt", null, "", listOf(ruleCh(1)), "GBK"),
            listOf(0, 1, 2)
        )
        // GBK 无规则：走无 toc 分章（bytesPerChar = 2）
        tocScenario(
            "s04_gbk_notoc",
            Ctx("gbk_chapters.txt", "GBK", "", listOf(ruleNoMatch(1)), "GBK")
        )
        // UTF-8 BOM：有规则分章（analyze 的 BOM 跳过分支）
        tocScenario(
            "s05_utf8_bom",
            Ctx("utf8_bom.txt", "UTF-8", RULE_CH, listOf(ruleCh(1)), "UTF-8")
        )
        // UTF-8 BOM：无规则分章（analyze() 的 BOM 分支）
        tocScenario(
            "s06_utf8_bom_notoc",
            Ctx("utf8_bom.txt", "UTF-8", "", listOf(ruleNoMatch(1)), "UTF-8")
        )
        // CRLF：分章 + 正文（padRegex / substringAfter）
        tocScenario(
            "s07_crlf",
            Ctx("crlf_chapters.txt", "UTF-8", RULE_CH, listOf(ruleCh(1)), "UTF-8"),
            listOf(0, 1)
        )
        // 无章节：无 toc 分章（14 章）
        tocScenario(
            "s08_no_chapters",
            Ctx("no_chapters.txt", "UTF-8", "", emptyList(), "UTF-8")
        )
        // 空文件：EmptyFileException
        errorScenario("s09_empty", Ctx("empty.txt", "UTF-8", "", emptyList(), "UTF-8"))
        // 超长行：buffer 填满且找不到换行 → end 回退分支
        tocScenario(
            "s10_longline",
            Ctx("longline.txt", "UTF-8", "", emptyList(), "UTF-8"),
            listOf(0, 1)
        )
        // 长章节：循环内拆分（> maxLengthWithToc 102400）
        tocScenario(
            "s11_large_split",
            Ctx("large.txt", "UTF-8", RULE_CH, listOf(ruleCh(1)), "UTF-8", split = true)
        )
        // 长尾章：循环后拆分
        tocScenario(
            "s12_large_split_last",
            Ctx("large_last.txt", "UTF-8", RULE_CH, listOf(ruleCh(1)), "UTF-8", split = true)
        )
        // 分卷：volumePattern 命中
        tocScenario(
            "s13_volume_rule",
            Ctx("volume.txt", "UTF-8", RULE_CH, listOf(ruleChVolume(1)), "UTF-8")
        )
        // 分卷：无 volumeRule → 用“标题后是否空白”推断 isVolume
        tocScenario(
            "s14_volume_norule",
            Ctx("volume.txt", "UTF-8", RULE_CH, listOf(ruleCh(1)), "UTF-8")
        )
        // 非法正则规则：跳过，继续选后面的规则
        tocScenario(
            "s15_invalid_rule",
            Ctx("utf8_chapters.txt", "UTF-8", "", listOf(ruleInvalid(1), ruleCh(2)), "UTF-8")
        )
        // 缓冲区换载：txtBufferSize=1000，读 0/3/1/4 → 前进换载、后退换载、跨界直读
        tocScenario(
            "s16_content_buffer",
            Ctx("no_chapters.txt", "UTF-8", "", emptyList(), "UTF-8", txtBufferSize = 1000),
            listOf(0, 3, 1, 4)
        )
        // 本地已修改：强制重新探测编码与规则
        tocScenario(
            "s17_modified",
            Ctx("utf8_chapters.txt", "UTF-8", RULE_CH, listOf(ruleCh(1)), "UTF-8", modified = true)
        )
        // 长前言：intro 截断到 500
        tocScenario(
            "s18_long_preface",
            Ctx("long_preface.txt", "UTF-8", RULE_CH, listOf(ruleCh(1)), "UTF-8")
        )
        // 缓冲区内直取（else 分支）：整文件 < txtBufferSize
        tocScenario(
            "s19_content_in_buffer",
            Ctx("utf8_chapters.txt", "UTF-8", RULE_CH, listOf(ruleCh(1)), "UTF-8", txtBufferSize = 1000),
            listOf(0, 1, 2)
        )
        out.append("]")
        println(out)
    }
}
