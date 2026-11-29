package io.legado.app.stub.epubbook

import io.legado.app.data.entities.Book
import io.legado.app.model.localBook.EpubFile
import me.ag2s.epublib.domain.Author
import me.ag2s.epublib.domain.EpubBook
import me.ag2s.epublib.domain.Metadata
import java.io.ByteArrayInputStream
import java.lang.reflect.Method
import javax.xml.parsers.DocumentBuilderFactory
import org.w3c.dom.Document
import org.w3c.dom.Element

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

    // ---------- dc:creator 读取链（14-19）：真跑上游 Java，不手抄 ----------
    // 作者元不是本切片转写出来的，是 PackageDocumentMetadataReader 造的；本切片只消费
    // metadata.authors[0].toString()。为了让 golden 钉住「文本 → Author」这一步，
    // 这里喂真实 OPF 文档、走真实 readMetadata/readCreators，而不是手 New 一个 Author。

    private fun opf(creators: List<String>): String {
        val sb = StringBuilder()
        sb.append("""<?xml version="1.0" encoding="UTF-8"?>""")
        sb.append("<package xmlns=\"http://www.idpf.org/2007/opf\"")
        sb.append(" xmlns:dc=\"http://purl.org/dc/elements/1.1/\" version=\"2.0\" unique-identifier=\"bid\">")
        sb.append("<metadata>")
        sb.append("""<dc:identifier id="bid">urn:uuid:00000000-0000-0000-0000-000000000000</dc:identifier>""")
        creators.forEach { sb.append("<dc:creator>").append(it).append("</dc:creator>") }
        sb.append("</metadata></package>")
        return sb.toString()
    }

    // 必须 namespace-aware：上游 DOMUtil / PackageDocumentMetadataReader 全部用
    // getElementsByTagNameNS(NAMESPACE_DUBLIN_CORE|NAMESPACE_OPF, ...) 定位；默认非感知模式下
    // 元素的 namespaceURI 恒为 null，查不到任何 dc:*，readMetadata 会静默返回空 Metadata。
    private fun docOf(xml: String): Document =
        DocumentBuilderFactory.newInstance().apply { isNamespaceAware = true }.newDocumentBuilder()
            .parse(ByteArrayInputStream(xml.toByteArray(Charsets.UTF_8)))

    // 上游 reader 是包私有类、readMetadata/createAuthor/readCreators 是静态方法（createAuthor 私有），
    // 只能反射取。按方法名+签名定位：上游改名就直接抛异常，不会静默跳过。
    private fun readerMethod(name: String, vararg types: Class<*>): Method {
        val cls = Class.forName("me.ag2s.epublib.epub.PackageDocumentMetadataReader")
        val m = cls.getDeclaredMethod(name, *types)
        m.isAccessible = true
        return m
    }

    @Suppress("UNCHECKED_CAST")
    private fun creatorsOf(xml: String): List<Author> =
        readerMethod("readCreators", Element::class.java)
            .invoke(null, docOf(xml).documentElement) as List<Author>

    private fun metadataOf(xml: String): Metadata =
        readerMethod("readMetadata", Document::class.java)
            .invoke(null, docOf(xml)) as Metadata

    // 端到端：真实 reader 造 Metadata → upBookInfo 取 authors[0].toString() → 正则 → book.author
    private fun runReal(scenario: String, b: Book, xml: String): Int =
        run1(scenario, b, metadataOf(xml)) { it.exportUpBookInfo() }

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

        // ---------- 14 dc:creator 单名：createAuthor 无空格 → 单名构造 ----------
        run {
            val s = "14 dc:creator 单名刘慈欣：走 Author(singleName)，toString 尾部逗号空格由正则吃掉"
            val b = book("epub://14", "", "三体.epub")
            val xml = opf(listOf("刘慈欣"))
            val creators = creatorsOf(xml)
            rec(s, "creators=" + expectInt(s, "creators", creators.size, 1))
            rec(s, "firstname=" + expect(s, "firstname", creators[0].firstname, ""))
            rec(s, "lastname=" + expect(s, "lastname", creators[0].lastname, "刘慈欣"))
            rec(s, "toString=" + expect(s, "toString", creators[0].toString(), "刘慈欣, "))
            val calls = runReal(s, b, xml)
            rec(s, "author=" + expect(s, "author", b.author, "刘慈欣"))
            rec(s, "coverCalls=" + expectInt(s, "coverCalls", calls, 1))
        }

        // ---------- 15 单个空格：只在最后一个空格处切 ----------
        run {
            val s = "15 dc:creator 张 三：lastIndexOf(空格) 切出 firstname=张 lastname=三，toString=三, 张"
            val b = book("epub://15", "", "张三.epub")
            val xml = opf(listOf("张 三"))
            val creators = creatorsOf(xml)
            rec(s, "firstname=" + expect(s, "firstname", creators[0].firstname, "张"))
            rec(s, "lastname=" + expect(s, "lastname", creators[0].lastname, "三"))
            rec(s, "toString=" + expect(s, "toString", creators[0].toString(), "三, 张"))
            val calls = runReal(s, b, xml)
            rec(s, "author=" + expect(s, "author", b.author, "三, 张"))
            rec(s, "coverCalls=" + expectInt(s, "coverCalls", calls, 1))
        }

        // ---------- 16 多空格名：只切最后一个空格，前面的空格留在 firstname 里 ----------
        run {
            val s = "16 dc:creator J. K. Rowling：只切最后一个空格，firstname 保留 J. K."
            val b = book("epub://16", "", "hp.epub")
            val xml = opf(listOf("J. K. Rowling"))
            val creators = creatorsOf(xml)
            rec(s, "firstname=" + expect(s, "firstname", creators[0].firstname, "J. K."))
            rec(s, "lastname=" + expect(s, "lastname", creators[0].lastname, "Rowling"))
            rec(s, "toString=" + expect(s, "toString", creators[0].toString(), "Rowling, J. K."))
            val calls = runReal(s, b, xml)
            rec(s, "author=" + expect(s, "author", b.author, "Rowling, J. K."))
            rec(s, "coverCalls=" + expectInt(s, "coverCalls", calls, 1))
        }

        // ---------- 17 尾部空格：DOMUtil.getTextChildrenContent 先 trim，空格撑不到 createAuthor ----------
        run {
            val s = "17 dc:creator 张三 带尾部空格：DOMUtil 取文本时已 trim，仍按单名处理"
            val b = book("epub://17", "", "张三.epub")
            val xml = opf(listOf("张三 "))
            val creators = creatorsOf(xml)
            rec(s, "creators=" + expectInt(s, "creators", creators.size, 1))
            rec(s, "lastname=" + expect(s, "lastname", creators[0].lastname, "张三"))
            rec(s, "toString=" + expect(s, "toString", creators[0].toString(), "张三, "))
            val calls = runReal(s, b, xml)
            rec(s, "author=" + expect(s, "author", b.author, "张三"))
            rec(s, "coverCalls=" + expectInt(s, "coverCalls", calls, 1))
        }

        // ---------- 18 全空白作者：createAuthor 返回 null，作者不进列表 ----------
        run {
            val s = "18 dc:creator 全空白：createAuthor 返回 null，authors 为空，book.author 保持原值"
            val b = book("epub://18", "", "空白.epub")
            b.author = "原值"
            val xml = opf(listOf("   "))
            val creators = creatorsOf(xml)
            rec(s, "creators=" + expectInt(s, "creators", creators.size, 0))
            rec(s, "author=" + expect(s, "author", b.author, "原值"))
            val calls = runReal(s, b, xml)
            rec(s, "name=" + expect(s, "name", b.name, "空白"))
            rec(s, "coverCalls=" + expectInt(s, "coverCalls", calls, 1))
        }

        // ---------- 19 多作者：readCreators 全收，upBookInfo 只取 [0] ----------
        run {
            val s = "19 两个 dc:creator：readCreators 保序全收，upBookInfo 只消费 authors[0]"
            val b = book("epub://19", "", "合著.epub")
            val xml = opf(listOf("甲 一", "乙 二"))
            val creators = creatorsOf(xml)
            rec(s, "creators=" + expectInt(s, "creators", creators.size, 2))
            rec(s, "first=" + expect(s, "first", creators[0].toString(), "一, 甲"))
            rec(s, "second=" + expect(s, "second", creators[1].toString(), "二, 乙"))
            val calls = runReal(s, b, xml)
            rec(s, "author=" + expect(s, "author", b.author, "一, 甲"))
            rec(s, "coverCalls=" + expectInt(s, "coverCalls", calls, 1))
        }

        println(render())
    }
}
