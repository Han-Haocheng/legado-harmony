package io.legado.app.stub.epubbook

import io.legado.app.data.entities.Book
import io.legado.app.model.localBook.EpubFile
import me.ag2s.epublib.domain.Author
import me.ag2s.epublib.domain.EpubBook
import me.ag2s.epublib.domain.Metadata

/**
 * EpubFile.upBookInfo() 的 golden harness。
 * 上游：app/src/main/java/io/legado/app/model/localBook/EpubFile.kt:266-292
 *
 * 期望值全部**先手算再断言**（见 README「手算推导链」）：expect 一旦与手算不符，gen-golden 直接失败，
 * 不会产出「实现自己说了算」的 golden。
 *
 * 不触达封面：upBookCover() 是 [case-glue] 边界，只记调用次数；
 * 不触达 jsoup：XML 简介分支不在转写面内，闭包里的 Jsoup 替身调用即抛。
 */
object Main {
    private val scenarios = LinkedHashMap<String, MutableList<String>>()
    private val Q: Char = 0x22.toChar()
    private val BQ: Char = 0x5C.toChar()

    private fun rec(scenario: String, line: String) {
        scenarios.getOrPut(scenario) { mutableListOf() }.add(line)
    }

    private fun check(ok: Boolean, msg: String) {
        if (!ok) throw IllegalStateException(msg)
    }

    private fun expect(scenario: String, label: String, actual: String, expected: String): String {
        check(actual == expected) { scenario + " " + label + " 手算=" + expected + " 实际=" + actual }
        return actual
    }

    private fun expectInt(scenario: String, label: String, actual: Int, expected: Int): String {
        check(actual == expected) { scenario + " " + label + " 手算=" + expected + " 实际=" + actual }
        return actual.toString()
    }

    private fun esc(text: String): String {
        val sb = StringBuilder()
        for (c in text) {
            when {
                c == Q -> sb.append(BQ).append(Q)
                c == BQ -> sb.append(BQ).append(BQ)
                c == '\n' -> sb.append(BQ).append('n')
                c == '\r' -> sb.append(BQ).append('r')
                c == '\t' -> sb.append(BQ).append('t')
                c < ' ' -> {
                    val hex = Integer.toHexString(c.code).uppercase()
                    sb.append(BQ).append('u').append("0000".substring(hex.length)).append(hex)
                }
                else -> sb.append(c)
            }
        }
        return sb.toString()
    }

    private fun quote(text: String): String = Q + esc(text) + Q

    private fun render(): String {
        val sb = StringBuilder()
        sb.append('[')
        var first = true
        for ((scenario, lines) in scenarios) {
            if (!first) sb.append(',')
            first = false
            sb.append("{\"scenario\":").append(quote(scenario)).append(",\"pages\":[")
            lines.forEachIndexed { index, line ->
                if (index > 0) sb.append(',')
                sb.append("{\"text\":").append(quote(line)).append('}')
            }
            sb.append("]}")
        }
        sb.append(']')
        return sb.toString()
    }

    private fun book(url: String, name: String, origin: String, intro: String? = null): Book {
        val b = Book()
        b.bookUrl = url
        b.name = name
        b.originName = origin
        b.intro = intro
        return b
    }

    private fun metadata(titles: List<String>, authors: List<Author>, descriptions: List<String>): Metadata {
        val m = Metadata()
        m.titles = titles
        m.authors = authors
        m.descriptions = descriptions
        return m
    }

    private fun epub(metadata: Metadata?): EpubBook? {
        if (metadata == null) return null
        val e = EpubBook()
        e.metadata = metadata
        return e
    }

    private fun run1(scenario: String, b: Book, m: Metadata?, export: (EpubFile) -> Int): Int {
        val f = EpubFile(b)
        f.epubBook = epub(m)
        return export(f)
    }

    @JvmStatic
    fun main(args: Array<String>) {
        // ---------- 01 firstTitle 非空 ----------
        run {
            val s = "01 firstTitle 非空：name 取 firstTitle，作者/简介各取 [0]"
            val b = book("epub://01", "", "三体.epub")
            val calls = run1(s, b, metadata(listOf("三体"), listOf(Author("刘慈欣")), listOf("科幻小说"))) { it.exportUpBookInfo() }
            rec(s, "name=" + expect(s, "name", b.name, "三体"))
            rec(s, "author=" + expect(s, "author", b.author, "刘慈欣"))
            rec(s, "intro=" + expect(s, "intro", b.intro ?: "null", "科幻小说"))
            rec(s, "coverCalls=" + expectInt(s, "coverCalls", calls, 1))
        }

        // ---------- 02 元数据全空 ----------
        run {
            val s = "02 元数据全空：name 回落 originName 去 .epub，author 不动，intro 保持 null"
            val b = book("epub://02", "", "无名.epub")
            val calls = run1(s, b, metadata(emptyList(), emptyList(), emptyList())) { it.exportUpBookInfo() }
            rec(s, "name=" + expect(s, "name", b.name, "无名"))
            rec(s, "author=" + expect(s, "author", b.author, ""))
            rec(s, "intro=" + expect(s, "intro", b.intro ?: "null", "null"))
            rec(s, "coverCalls=" + expectInt(s, "coverCalls", calls, 1))
        }

        // ---------- 03 originName 含多个 .epub ----------
        run {
            val s = "03 originName 含多个 .epub：Kotlin String.replace 是全部替换"
            val b = book("epub://03", "", "a.epub.epub")
            run1(s, b, metadata(emptyList(), emptyList(), emptyList())) { it.exportUpBookInfo() }
            rec(s, "originName=" + expect(s, "originName", b.originName, "a.epub.epub"))
            rec(s, "name=" + expect(s, "name", b.name, "a"))
        }

        // ---------- 04 titles 全空白 ----------
        run {
            val s = "04 titles 全空白：firstTitle 返回 \"\"，name 走 originName"
            val b = book("epub://04", "", "空白.epub")
            val calls = run1(s, b, metadata(listOf("", "  ", "\t"), emptyList(), emptyList())) { it.exportUpBookInfo() }
            rec(s, "name=" + expect(s, "name", b.name, "空白"))
            rec(s, "author=" + expect(s, "author", b.author, ""))
            rec(s, "intro=" + expect(s, "intro", b.intro ?: "null", "null"))
            rec(s, "coverCalls=" + expectInt(s, "coverCalls", calls, 1))
        }

        // ---------- 05 titles 首个空白、次个非空 ----------
        run {
            val s = "05 titles 首个空白次个非空：取首个非空白且不 trim（前后各留一空格）"
            val b = book("epub://05", "", "红楼梦.epub")
            run1(s, b, metadata(listOf("  ", " 红楼梦 "), emptyList(), emptyList())) { it.exportUpBookInfo() }
            rec(s, "nameLen=" + expectInt(s, "nameLen", b.name.length, 5))
            rec(s, "name=" + expect(s, "name", b.name, " 红楼梦 "))
        }

        // ---------- 06 多作者 ----------
        run {
            val s = "06 多作者：只用 authors[0]，第二个作者不参与"
            val b = book("epub://06", "", "多作者.epub")
            run1(s, b, metadata(emptyList(), listOf(Author("甲"), Author("乙", "丙")), emptyList())) { it.exportUpBookInfo() }
            rec(s, "author=" + expect(s, "author", b.author, "甲"))
            rec(s, "authorLen=" + expectInt(s, "authorLen", b.author.length, 1))
        }

        // ---------- 07 双字段作者 ----------
        run {
            val s = "07 双字段作者：toString = \"姓, 名\"，内部逗号保留（只吃行首/行尾 \", \"）"
            val b = book("epub://07", "", "双字段.epub")
            run1(s, b, metadata(emptyList(), listOf(Author("三", "张")), emptyList())) { it.exportUpBookInfo() }
            rec(s, "author=" + expect(s, "author", b.author, "张, 三"))
            rec(s, "authorLen=" + expectInt(s, "authorLen", b.author.length, 4))
        }

        // ---------- 08 多简介 ----------
        run {
            val s = "08 多简介：只用 descriptions[0]，第二段不参与"
            val b = book("epub://08", "", "多简介.epub")
            run1(s, b, metadata(emptyList(), emptyList(), listOf("第一段", "第二段"))) { it.exportUpBookInfo() }
            rec(s, "intro=" + expect(s, "intro", b.intro ?: "null", "第一段"))
            rec(s, "introLen=" + expectInt(s, "introLen", b.intro?.length ?: -1, 3))
        }

        // ---------- 09 descriptions 为空 ----------
        run {
            val s = "09 descriptions 为空：intro 保持原值，不写任何回退文案"
            val b = book("epub://09", "", "保持.epub", "原简介")
            run1(s, b, metadata(emptyList(), emptyList(), emptyList())) { it.exportUpBookInfo() }
            rec(s, "intro=" + expect(s, "intro", b.intro ?: "null", "原简介"))
            rec(s, "introLen=" + expectInt(s, "introLen", b.intro?.length ?: -1, 3))
        }

        // ---------- 10 epubBook 为 null ----------
        run {
            val s = "10 epubBook 为 null：intro=书籍导入异常，name/author 不改写，不取封面"
            val b = book("epub://10", "原名", "原名.epub")
            val f = EpubFile(b)
            f.epubBook = null
            EpubFile.eFile = f
            val eFileBefore = EpubFile.eFile?.book?.bookUrl ?: "null"
            val calls = f.exportUpBookInfo()
            val eFileAfter = EpubFile.eFile?.book?.bookUrl ?: "null"
            rec(s, "eFileBefore=" + expect(s, "eFileBefore", eFileBefore, "epub://10"))
            rec(s, "intro=" + expect(s, "intro", b.intro ?: "null", "书籍导入异常"))
            rec(s, "name=" + expect(s, "name", b.name, "原名"))
            rec(s, "author=" + expect(s, "author", b.author, ""))
            rec(s, "coverCalls=" + expectInt(s, "coverCalls", calls, 0))
            rec(s, "eFileAfter=" + expect(s, "eFileAfter", eFileAfter, "null"))
        }

        // ---------- 11 描述为空串 ----------
        run {
            val s = "11 描述为空串：非空列表就写回，intro 被清成空串（不是 null）"
            val b = book("epub://11", "", "空串.epub", "原简介")
            run1(s, b, metadata(emptyList(), emptyList(), listOf(""))) { it.exportUpBookInfo() }
            rec(s, "intro=" + expect(s, "intro", b.intro ?: "null", ""))
            rec(s, "introLen=" + expectInt(s, "introLen", b.intro?.length ?: -1, 0))
        }

        // ---------- 12 作者两字段全空 ----------
        run {
            val s = "12 作者两字段全空：toString 得 \", \"，行首正则吃掉后 author 为空串"
            val b = book("epub://12", "", "空作者.epub")
            run1(s, b, metadata(emptyList(), listOf(Author("", "")), emptyList())) { it.exportUpBookInfo() }
            rec(s, "author=" + expect(s, "author", b.author, ""))
            rec(s, "authorLen=" + expectInt(s, "authorLen", b.author.length, 0))
        }

        // ---------- 13 简介形似标签但非 XML ----------
        run {
            val s = "13 简介形似标签但结尾不是 >：isXml=false，按纯文本原样写入"
            val b = book("epub://13", "", "半标签.epub")
            run1(s, b, metadata(emptyList(), emptyList(), listOf("<未>完"))) { it.exportUpBookInfo() }
            rec(s, "intro=" + expect(s, "intro", b.intro ?: "null", "<未>完"))
            rec(s, "introLen=" + expectInt(s, "introLen", b.intro?.length ?: -1, 4))
        }

        println(render())
    }
}
