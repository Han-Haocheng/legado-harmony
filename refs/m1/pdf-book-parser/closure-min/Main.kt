package io.legado.app.stub.pdfbook

import io.legado.app.data.entities.Book
import io.legado.app.data.entities.BookChapter
import io.legado.app.model.localBook.PdfFile
import io.legado.app.stub.pdf.PageSource

/**
 * PdfFile 分章纯计算面的 golden harness。
 * 上游：app/src/main/java/io/legado/app/model/localBook/PdfFile.kt
 *
 * 期望值全部**先手算再断言**（见 README「手算推导链」）：expect 一旦与手算不符，gen-golden 直接失败，
 * 不会产出「实现自己说了算」的 golden。
 *
 * 不触达渲染：PageSource 只喂 pageCount；upBookCover() 是 [case-glue] 边界，只记调用次数。
 */
object Main {
    private val scenarios = LinkedHashMap<String, MutableList<String>>()
    private val Q: Char = 0x22.toChar()
    private val BQ: Char = 0x5C.toChar()

    private fun rec(scenario: String, line: String) {
        scenarios.getOrPut(scenario) { mutableListOf() }.add(line)
    }

    private fun esc(s: String): String {
        val out = StringBuilder()
        for (c in s) {
            val code = c.code
            if (code == 0x22) out.append(BQ).append(Q)
            else if (code == 0x5C) out.append(BQ).append(BQ)
            else if (code < 0x20) out.append(BQ).append('u').append("%04x".format(code))
            else out.append(c)
        }
        return out.toString()
    }

    private fun quote(s: String): String = Q + s + Q

    private fun render(): String {
        val sb = StringBuilder("[")
        var first = true
        for ((name, rows) in scenarios) {
            if (!first) sb.append(',')
            first = false
            sb.append('{').append(quote("scenario")).append(':').append(quote(esc(name)))
            sb.append(',').append(quote("pages")).append(':').append('[')
            rows.forEachIndexed { i, row ->
                if (i > 0) sb.append(',')
                sb.append('{').append(quote("text")).append(':').append(quote(esc(row))).append('}')
            }
            sb.append(']').append('}')
        }
        sb.append(']')
        return sb.toString()
    }

    private fun expect(scenario: String, label: String, actual: String, expected: String): String {
        check(actual == expected) { scenario + " " + label + " 手算=" + expected + " 实际=" + actual }
        return actual
    }

    private fun expectInt(scenario: String, label: String, actual: Int, expected: Int): String =
        expect(scenario, label, actual.toString(), expected.toString())

    /** 按**手写页号区间**拼 <img src="N" > 行；不复用实现里的 stride 公式，避免自证。 */
    private fun imgs(pages: IntRange): String {
        val sb = StringBuilder()
        for (p in pages) sb.append("<img src=").append(Q).append(p).append(Q).append(" >\n")
        return sb.toString()
    }

    private fun book(url: String, name: String, origin: String): Book = Book().also {
        it.bookUrl = url
        it.name = name
        it.originName = origin
    }

    private fun chapter(index: Int): BookChapter = BookChapter().also { it.index = index }

    /**
     * 逐章记账并断言。
     * @param expectedChapters 手算章数 ceil(pageCount/10)，pageCount<=0 时为 0
     * @param content 只对这些下标断言正文，值是手写页号生成的字符串
     */
    private fun dump(
        s: String,
        file: PdfFile,
        expectedChapters: Int,
        content: Map<Int, String>,
    ): ArrayList<BookChapter> {
        val list = file.exportChapterList()
        rec(s, "chapters=" + expectInt(s, "chapters", list.size, expectedChapters))
        for (i in list.indices) {
            rec(
                s,
                "ch" + i + "=" + expect(
                    s,
                    "ch" + i,
                    list[i].title + "|" + list[i].url,
                    "分段_" + i + "|pdf_" + i,
                ),
            )
        }
        for ((i, exp) in content) {
            // 章数为 0 时也要能探正文边界：用裸 index 造一个 chapter，不依赖 chapterList 长度
            val target = if (i < list.size) list[i] else chapter(i)
            val got = file.exportContent(target) ?: "null"
            rec(s, "ctx" + i + "=" + expect(s, "ctx" + i, got, exp))
        }
        return list
    }

    @JvmStatic
    fun main(args: Array<String>) {
        // ---------- 01 pageCount=0：pageCount>0 守卫挡住 ----------
        run {
            val s = "01 pageCount=0：pageCount>0 守卫挡住，0 章"
            val f = PdfFile(book("pdf://0", "", "空.pdf"), PageSource(0))
            dump(s, f, 0, mapOf(0 to ""))
        }

        // ---------- 02 pageCount=1 ----------
        run {
            val s = "02 pageCount=1：1 章，单页"
            val f = PdfFile(book("pdf://1", "", "单页.pdf"), PageSource(1))
            dump(s, f, 1, mapOf(0 to imgs(0..0)))
        }

        // ---------- 03 pageCount=9：不足一页组 ----------
        run {
            val s = "03 pageCount=9：1 章（不足 PAGE_SIZE）"
            val f = PdfFile(book("pdf://9", "", "九页.pdf"), PageSource(9))
            dump(s, f, 1, mapOf(0 to imgs(0..8)))
        }

        // ---------- 04 pageCount=10：整除边界 ----------
        run {
            val s = "04 pageCount=10：1 章（整除边界，不是 2 章）"
            val f = PdfFile(book("pdf://10", "", "十页.pdf"), PageSource(10))
            dump(s, f, 1, mapOf(0 to imgs(0..9)))
        }

        // ---------- 05 pageCount=11：末章只有 1 页 ----------
        run {
            val s = "05 pageCount=11：2 章，末章仅 1 页"
            val f = PdfFile(book("pdf://11", "", "十一页.pdf"), PageSource(11))
            dump(s, f, 2, mapOf(0 to imgs(0..9), 1 to imgs(10..10)))
        }

        // ---------- 06 pageCount=20：整除边界 ----------
        run {
            val s = "06 pageCount=20：2 章（整除边界）"
            val f = PdfFile(book("pdf://20", "", "二十页.pdf"), PageSource(20))
            dump(s, f, 2, mapOf(0 to imgs(0..9), 1 to imgs(10..19)))
        }

        // ---------- 07 pageCount=1334：真机样本，ceil(1334/10)=134 ----------
        run {
            val s = "07 pageCount=1334：134 章（真机样本 kourindou.pdf）"
            val f = PdfFile(book("pdf://1334", "神霊廟", "kourindou.pdf"), PageSource(1334))
            dump(
                s,
                f,
                134,
                mapOf(
                    0 to imgs(0..9),
                    1 to imgs(10..19),
                    132 to imgs(1320..1329),
                    133 to imgs(1330..1333),
                ),
            )
        }

        // ---------- 08 pageCount=-1：非法页数受 pageCount>0 守卫 ----------
        run {
            val s = "08 pageCount=-1：非法页数，0 章"
            val f = PdfFile(book("pdf://neg1", "", "负一.pdf"), PageSource(-1))
            dump(s, f, 0, mapOf(0 to ""))
        }

        // ---------- 09 pageCount=-10 ----------
        run {
            val s = "09 pageCount=-10：非法页数，0 章"
            val f = PdfFile(book("pdf://neg10", "", "负十.pdf"), PageSource(-10))
            dump(s, f, 0, mapOf(0 to ""))
        }

        // ---------- 10 渲染器不可用（非 PDF / 损坏）：upBookInfo 走 null 分支 ----------
        run {
            val s = "10 渲染器不可用（非 PDF/损坏）：0 章 + intro=书籍导入异常 + name 不改写"
            val b = book("pdf://null", "", "文本.txt")
            val f = PdfFile(b, null)
            dump(s, f, 0, mapOf(0 to "null"))
            val nameBefore = b.name
            val calls = f.exportUpBookInfo()
            rec(s, "nameBefore=" + expect(s, "nameBefore", nameBefore, ""))
            rec(s, "intro=" + expect(s, "intro", b.intro ?: "null", "书籍导入异常"))
            rec(s, "coverCalls=" + expectInt(s, "coverCalls", calls, 0))
        }

        // ---------- 11 upBookInfo：name 为空才用 originName 去后缀 ----------
        run {
            val s = "11 upBookInfo：name 为空 → originName 去掉 .pdf"
            val b = book("pdf://11n", "", "未命名.pdf")
            val f = PdfFile(b, PageSource(1))
            val nameBefore = b.name
            val calls = f.exportUpBookInfo()
            rec(s, "nameBefore=" + expect(s, "nameBefore", nameBefore, ""))
            rec(s, "intro=" + expect(s, "intro", b.intro ?: "null", "null"))
            rec(s, "coverCalls=" + expectInt(s, "coverCalls", calls, 1))
            rec(s, "nameAfter=" + expect(s, "nameAfter", b.name, "未命名"))
        }

        // ---------- 12 upBookInfo：name 非空则不覆盖 ----------
        run {
            val s = "12 upBookInfo：name 非空 → 保持原书名"
            val b = book("pdf://12n", "已有书名", "已有书名.pdf")
            val f = PdfFile(b, PageSource(1))
            val nameBefore = b.name
            val calls = f.exportUpBookInfo()
            rec(s, "nameBefore=" + expect(s, "nameBefore", nameBefore, "已有书名"))
            rec(s, "intro=" + expect(s, "intro", b.intro ?: "null", "null"))
            rec(s, "coverCalls=" + expectInt(s, "coverCalls", calls, 1))
            rec(s, "nameAfter=" + expect(s, "nameAfter", b.name, "已有书名"))
            rec(s, "originAfter=" + expect(s, "originAfter", b.originName, "已有书名.pdf"))
        }

        println(render())
    }
}
