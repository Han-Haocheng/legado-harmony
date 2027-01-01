package m3case

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.pdf.PdfRenderer
import android.net.Uri
import android.os.ParcelFileDescriptor
import android.util.Size
import io.legado.app.R
import io.legado.app.constant.AppLog
import io.legado.app.data.entities.Book
import io.legado.app.data.entities.BookChapter
import io.legado.app.data.entities.BookSource
import io.legado.app.domain.gateway.DownloadCacheSettingsGateway
import io.legado.app.domain.gateway.OtherSettingsGateway
import io.legado.app.help.book.BookHelp
import io.legado.app.help.book.isEpub
import io.legado.app.lib.mobi.KF6Book
import io.legado.app.lib.mobi.KF6Section
import io.legado.app.lib.mobi.KF8Book
import io.legado.app.lib.mobi.KF8Pos
import io.legado.app.lib.mobi.KF8Section
import io.legado.app.lib.mobi.Fragment
import io.legado.app.lib.mobi.MobiMetadata
import io.legado.app.lib.mobi.MobiReader
import io.legado.app.lib.mobi.entities.TOC
import io.legado.app.model.ImageProvider
import io.legado.app.model.ParagraphBubbleRenderer
import io.legado.app.model.localBook.BaseLocalBookParse
import io.legado.app.model.localBook.EpubFile
import io.legado.app.model.localBook.LocalBook
import io.legado.app.model.localBook.MobiFile
import io.legado.app.model.localBook.PdfFile
import io.legado.app.model.localBook.UmdFile
import io.legado.app.utils.BitmapUtils
import io.legado.app.utils.FileUtils
import io.legado.app.utils.SvgUtils
import io.legado.app.utils.SystemUtils
import io.legado.app.utils.ToastLog
import kotlinx.coroutines.runBlocking
import org.koin.core.context.GlobalContext
import splitties.init.appCtx
import java.io.ByteArrayInputStream
import java.io.File

object Main {
    private val scenarios = LinkedHashMap<String, MutableList<String>>()

    private fun rec(scenario: String, s: String) {
        scenarios.getOrPut(scenario) { mutableListOf() }.add(s)
    }

    private fun esc(s: String?): String {
        if (s == null) return "null"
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

    private fun hex(bytes: ByteArray?): String {
        if (bytes == null) return "null"
        return bytes.joinToString("") { "%02x".format(it) }
    }

    private fun umdData(title: String, author: String, kind: String, coverHex: String,
        chapters: List<Pair<String, String>>): String {
        val sb = StringBuilder("UMD1\n")
        sb.append("TITLE|").append(title).append("\n")
        sb.append("AUTHOR|").append(author).append("\n")
        sb.append("KIND|").append(kind).append("\n")
        sb.append("COVER|").append(coverHex).append("\n")
        for ((t, c) in chapters) sb.append("CH|").append(t).append("|").append(c).append("\n")
        return sb.toString()
    }

    private fun readStream(input: java.io.InputStream?): String {
        if (input == null) return "null"
        return input.readBytes().toString(Charsets.UTF_8)
    }

    @JvmStatic
    fun main(args: Array<String>) {
        val baseDir = File(System.getProperty("java.io.tmpdir"), "m3-localbook-case")
        baseDir.deleteRecursively()
        baseDir.mkdirs()
        LocalBook.coverDir = File(baseDir, "covers").absolutePath

        // ---------- s01 BaseLocalBookParse 接口形状（反射） ----------
        run {
            val methods = BaseLocalBookParse::class.java.declaredMethods.sortedBy { it.name }
            for (m in methods) {
                val ret = when (m.returnType.name) {
                    "void" -> "void"
                    "java.util.ArrayList" -> "BookChapter[]"
                    "java.lang.String" -> "String?"
                    "java.io.InputStream" -> "InputStream?"
                    else -> m.returnType.name
                }
                rec("s01_base_interface", "method=" + m.name + "|params=" + m.parameterCount + "|return=" + ret)
            }
        }

        // ---------- UmdFile ----------
        val u1 = "file:///books/u1.umd"
        LocalBook.streams[u1] = ByteArrayInputStream(umdData("UMD书名", "UMD作者", "UMD类型", "434f56",
            listOf("一章" to "正文一", "二章" to "正文二", "三章" to "正文三")).toByteArray())
        val bU1 = Book(bookUrl = u1, name = "", originName = "u1.umd")
        UmdFile.upBookInfo(bU1)
        rec("s02_umd_info", "name=" + bU1.name)
        rec("s02_umd_info", "author=" + bU1.author)
        rec("s02_umd_info", "kind=" + bU1.kind)
        rec("s02_umd_info", "intro=" + esc(bU1.intro))
        val u1Cover = bU1.coverUrl
        rec("s02_umd_info", "coverBase=" + (if (u1Cover == null) "null" else File(u1Cover).name))
        rec("s02_umd_info", "coverBytes=" + hex(if (u1Cover != null && File(u1Cover).exists()) File(u1Cover).readBytes() else null))

        val u1Chapters = UmdFile.getChapterList(bU1)
        rec("s03_umd_chapters", "size=" + u1Chapters.size)
        for (i in u1Chapters.indices) {
            val ch = u1Chapters[i]
            rec("s03_umd_chapters", "ch" + i + "=" + ch.title + "|" + ch.url + "|" + ch.index + "|" + ch.bookUrl)
        }

        rec("s04_umd_content", "c0=" + esc(UmdFile.getContent(bU1, BookChapter(index = 0))))
        rec("s04_umd_content", "c1=" + esc(UmdFile.getContent(bU1, BookChapter(index = 1))))
        rec("s04_umd_content", "c2=" + esc(UmdFile.getContent(bU1, BookChapter(index = 2))))

        rec("s05_umd_image", "image=" + esc(readStream(UmdFile.getImage(bU1, "h"))))

        // s06 fastCheck：已存在封面文件时构造期 upBookCover(true) 不覆盖
        val u3 = "file:///books/u3.umd"
        LocalBook.streams[u3] = ByteArrayInputStream(umdData("U3", "A3", "K3", "434f5633", listOf("C" to "D")).toByteArray())
        val bU3 = Book(bookUrl = u3, originName = "u3.umd")
        val u3CoverFile = File(LocalBook.getCoverPath(bU3))
        u3CoverFile.parentFile?.mkdirs()
        u3CoverFile.writeText("PRE")
        UmdFile.getChapterList(bU3)
        rec("s06_umd_fastcheck", "coverUnchanged=" + (u3CoverFile.readText() == "PRE"))

        val ubad = "file:///books/bad.umd"
        LocalBook.streams[ubad] = ByteArrayInputStream("BAD|data".toByteArray())
        val bBad = Book(bookUrl = ubad, name = "原名", originName = "bad.umd")
        UmdFile.upBookInfo(bBad)
        rec("s07_umd_bad", "intro=" + esc(bBad.intro))
        rec("s07_umd_bad", "name=" + bBad.name)
        rec("s07_umd_bad", "chapters=" + UmdFile.getChapterList(bBad).size)
        rec("s07_umd_bad", "content=" + esc(UmdFile.getContent(bBad, BookChapter(index = 0))))

        // ---------- PdfFile ----------
        SystemUtils.screenWidthPx = 300
        val pcs = listOf(0, 1, 9, 10, 11, 20, 1334)
        for (pc in pcs) {
            val path = "/books/p" + pc + ".pdf"
            ParcelFileDescriptor.pageCountByPath[path] = pc
            val b = Book(bookUrl = "file://" + path, name = "x", originName = "p" + pc + ".pdf")
            val list = PdfFile.getChapterList(b)
            rec("s08_pdf_chapters", "pc" + pc + "_chapters=" + list.size)
            if (list.isNotEmpty()) {
                val first = list[0]
                val last = list[list.size - 1]
                rec("s08_pdf_chapters", "pc" + pc + "_first=" + first.title + "|" + first.url + "|" + first.index + "|" + first.bookUrl)
                rec("s08_pdf_chapters", "pc" + pc + "_last=" + last.title + "|" + last.url + "|" + last.index)
                rec("s08_pdf_chapters", "pc" + pc + "_ctx0=" + esc(PdfFile.getContent(b, first)))
                rec("s08_pdf_chapters", "pc" + pc + "_ctxLast=" + esc(PdfFile.getContent(b, last)))
            } else {
                rec("s08_pdf_chapters", "pc" + pc + "_ctx0=" + esc(PdfFile.getContent(b, BookChapter(index = 0))))
            }
        }

        val infoPath = "/books/info.pdf"
        ParcelFileDescriptor.pageCountByPath[infoPath] = 3
        val bInfo = Book(bookUrl = "file://" + infoPath, name = "", originName = "三体.pdf")
        PdfFile.upBookInfo(bInfo)
        rec("s09_pdf_info", "name=" + bInfo.name)
        rec("s09_pdf_info", "intro=" + esc(bInfo.intro))
        val infoCover = bInfo.coverUrl
        rec("s09_pdf_info", "coverBase=" + (if (infoCover == null) "null" else File(infoCover).name))
        rec("s09_pdf_info", "coverExists=" + (infoCover != null && File(infoCover).exists() && File(infoCover).length() > 0))

        val imgPath = "/books/img.pdf"
        ParcelFileDescriptor.pageCountByPath[imgPath] = 5
        val bImg = Book(bookUrl = "file://" + imgPath, name = "img", originName = "img.pdf")
        rec("s11_pdf_image", "page2=" + esc(readStream(PdfFile.getImage(bImg, "2"))))
        rec("s11_pdf_image", "pageX=" + esc(readStream(PdfFile.getImage(bImg, "x"))))
        rec("s11_pdf_image", "page9=" + esc(readStream(PdfFile.getImage(bImg, "9"))))
        rec("s11_pdf_image", "pageNeg=" + esc(readStream(PdfFile.getImage(bImg, "-1"))))

        val cPath = "/books/c.pdf"
        ParcelFileDescriptor.pageCountByPath[cPath] = 11
        val bC = Book(bookUrl = "file://" + cPath, name = "c", originName = "c.pdf")
        val cList = PdfFile.getChapterList(bC)
        rec("s12_pdf_content", "chapters=" + cList.size)
        rec("s12_pdf_content", "ch0=" + esc(PdfFile.getContent(bC, cList[0])))
        rec("s12_pdf_content", "ch1=" + esc(PdfFile.getContent(bC, cList[1])))
        rec("s12_pdf_content", "ch2=" + esc(PdfFile.getContent(bC, BookChapter(index = 2))))

        val csUriPath = "books/cs.pdf"
        val csPfd = ParcelFileDescriptor("content-cs")
        appCtx.contentResolver.pfdByUriPath[csUriPath] = csPfd
        ParcelFileDescriptor.pageCountByPath["content-cs"] = 3
        val bCs = Book(bookUrl = "content://" + csUriPath, name = "cs", originName = "cs.pdf")
        val csList = PdfFile.getChapterList(bCs)
        rec("s13_pdf_content_scheme", "chapters=" + csList.size)
        rec("s13_pdf_content_scheme", "title0=" + (if (csList.isEmpty()) "none" else csList[0].title))

        // ---------- MobiFile ----------
        // KF6 夹具
        val m1 = "file:///books/m1.mobi"
        val s0 = KF6Section(0, "0", null, 1000)
        val s1 = KF6Section(1, "2:filepos:0000001005", null, 2000)
        val s2 = KF6Section(2, "2", null, 3000)
        s0.next = s1; s1.next = s2
        val kf6 = KF6Book()
        kf6.sections = listOf(s0, s1, s2)
        kf6.sectionIdMap = emptyMap()
        kf6.sectionTexts = mapOf(
            "0" to "<title>T0</title><p style=\"display:none\">hide</p><p>Hello</p>",
            "2:filepos:0000001005" to "<p>Memo</p>",
            "2" to "<img recindex=\"00001\" alt=\"pic\" onclick=\"x\" src=\"old\"><a filepos=\"123\">go</a><p>End</p>")
        kf6.resources = mapOf("recindex:00001" to "IMG-A".toByteArray())
        kf6.toc = listOf(
            TOC("第一章", "filepos:0000000005"),
            TOC("卷一", "filepos:0000001005", listOf(TOC("第二章", "filepos:0000001005"))),
            TOC("第三章", "filepos:0000002005"))
        kf6.metadata = MobiMetadata()
        BookHelp.pfdByBookUrl[m1] = ParcelFileDescriptor(m1)
        MobiReader.mobiByPath[m1] = kf6
        val bM1 = Book(bookUrl = m1, name = "", originName = "m1.mobi")
        val kf6List = MobiFile.getChapterList(bM1)
        rec("s14_mobi_kf6_chapters", "size=" + kf6List.size)
        for (i in kf6List.indices) {
            val ch = kf6List[i]
            rec("s14_mobi_kf6_chapters", "ch" + i + "=" + ch.title + "|" + ch.url + "|vol=" + ch.isVolume +
                "|next=" + ch.getVariable("nextUrl"))
        }
        rec("s15_mobi_kf6_content", "c0=" + esc(MobiFile.getContent(bM1, kf6List[0])))
        rec("s15_mobi_kf6_content", "c1=" + esc(MobiFile.getContent(bM1, kf6List[1])))
        rec("s15_mobi_kf6_content", "c2=" + esc(MobiFile.getContent(bM1, kf6List[2])))
        rec("s15_mobi_kf6_content", "c3=" + esc(MobiFile.getContent(bM1, kf6List[3])))
        rec("s15_mobi_kf6_content", "c4=" + esc(MobiFile.getContent(bM1, kf6List[4])))

        // KF8 夹具
        val m2 = "file:///books/m2.azw3"
        val k0 = KF8Section(0, "a", null, listOf(Fragment(1)), true)
        val k1 = KF8Section(1, "b", null, listOf(Fragment(2)), true)
        val k2 = KF8Section(2, "c", null, emptyList(), false)
        val k3 = KF8Section(3, "d", null, listOf(Fragment(3)), true)
        k0.next = k1; k1.next = k2; k2.next = k3
        val kf8 = KF8Book()
        kf8.sections = listOf(k0, k1, k2, k3)
        kf8.sectionIdMap = emptyMap()
        kf8.sectionTexts = mapOf(
            "a" to "<title>K8T</title><p>Alpha</p>",
            "b" to "<p>Mid</p>",
            "d" to "<p>End</p>")
        kf8.textsByHref = mapOf(
            "kindle:pos:fid:1:off:0|2:kindle:pos:fid:3:off:0" to "<p>Head</p>")
        kf8.resources = mapOf("recindex:00001" to "IMG-K8".toByteArray())
        kf8.toc = listOf(
            TOC("第一章", "kindle:pos:fid:1:off:0"),
            TOC("卷二", "kindle:pos:fid:3:off:0", listOf(TOC("第二章", "kindle:pos:fid:3:off:0"))))
        kf8.metadata = MobiMetadata()
        BookHelp.pfdByBookUrl[m2] = ParcelFileDescriptor(m2)
        MobiReader.mobiByPath[m2] = kf8
        val bM2 = Book(bookUrl = m2, name = "", originName = "m2.azw3")
        val kf8List = MobiFile.getChapterList(bM2)
        rec("s16_mobi_kf8_chapters", "size=" + kf8List.size)
        for (i in kf8List.indices) {
            val ch = kf8List[i]
            rec("s16_mobi_kf8_chapters", "ch" + i + "=" + ch.title + "|" + ch.url + "|vol=" + ch.isVolume +
                "|next=" + ch.getVariable("nextUrl"))
        }
        rec("s17_mobi_kf8_content", "c0=" + esc(MobiFile.getContent(bM2, kf8List[0])))
        rec("s17_mobi_kf8_content", "c1=" + esc(MobiFile.getContent(bM2, kf8List[1])))
        rec("s17_mobi_kf8_content", "c2=" + esc(MobiFile.getContent(bM2, kf8List[2])))
        rec("s17_mobi_kf8_content", "c3=" + esc(MobiFile.getContent(bM2, kf8List[3])))

        rec("s18_mobi_image", "img=" + esc(readStream(MobiFile.getImage(bM1, "recindex:00001"))))
        rec("s18_mobi_image", "missing=" + esc(readStream(MobiFile.getImage(bM1, "recindex:9"))))

        // s19 upBookInfo：metadata + 封面 + name 回退
        val m3 = "file:///books/m3.mobi"
        val bM3fixture = KF6Book()
        bM3fixture.sections = listOf(s0)
        bM3fixture.sectionTexts = mapOf("0" to "<p>x</p>")
        bM3fixture.metadata = MobiMetadata(title = "元数据书名", author = listOf("作者甲", "作者乙"), description = "简介文本")
        bM3fixture.coverBytes = "WxH".toByteArray()
        BitmapFactory.decodeByteArrayResult = Bitmap(8, 8)
        BookHelp.pfdByBookUrl[m3] = ParcelFileDescriptor(m3)
        MobiReader.mobiByPath[m3] = bM3fixture
        val bM3 = Book(bookUrl = m3, name = "", originName = "m3.mobi")
        MobiFile.upBookInfo(bM3)
        rec("s19_mobi_book_info", "name=" + bM3.name)
        rec("s19_mobi_book_info", "author=" + bM3.author)
        rec("s19_mobi_book_info", "intro=" + esc(bM3.intro))
        val m3Cover = bM3.coverUrl
        rec("s19_mobi_book_info", "coverBase=" + (if (m3Cover == null) "null" else File(m3Cover).name))
        rec("s19_mobi_book_info", "coverBytes=" + hex(if (m3Cover != null && File(m3Cover).exists()) File(m3Cover).readBytes() else null))

        // s19b 元数据为空：name 回退 originName 去后缀
        val m4 = "file:///books/m4.azw3"
        val bM4fixture = KF6Book()
        bM4fixture.sections = listOf(KF6Section(0, "0", null, 100))
        bM4fixture.sectionTexts = mapOf("0" to "<p>y</p>")
        bM4fixture.metadata = MobiMetadata(title = "", author = emptyList(), description = "")
        BookHelp.pfdByBookUrl[m4] = ParcelFileDescriptor(m4)
        MobiReader.mobiByPath[m4] = bM4fixture
        val bM4 = Book(bookUrl = m4, name = "", originName = "我的书.azw3")
        MobiFile.upBookInfo(bM4)
        rec("s19_mobi_book_info", "fallbackName=" + bM4.name)
        rec("s19_mobi_book_info", "fallbackIntro=" + esc(bM4.intro))

        val m5 = "file:///books/m5.mobi"
        BookHelp.pfdByBookUrl[m5] = null
        val bM5 = Book(bookUrl = m5, name = "原名M5", originName = "m5.mobi")
        MobiFile.upBookInfo(bM5)
        rec("s20_mobi_unavailable", "intro=" + esc(bM5.intro))
        rec("s20_mobi_unavailable", "name=" + bM5.name)

        // ---------- ImageProvider ----------
        val cacheGateway = DownloadCacheSettingsGateway()
        val otherGateway = OtherSettingsGateway()
        GlobalContext.register(DownloadCacheSettingsGateway::class.java, cacheGateway)
        GlobalContext.register(OtherSettingsGateway::class.java, otherGateway)
        BitmapFactory.resourceBitmaps[R.drawable.image_loading_error] = Bitmap(16, 16)
        val M = 1024 * 1024

        for (v in listOf(50, 1, 2047, 0, 2048, -1, 100)) {
            cacheGateway.currentSettings.bitmapCacheSize = v
            rec("s21_cache_size", "size(" + v + ")=" + ImageProvider.cacheSize)
        }
        cacheGateway.currentSettings.bitmapCacheSize = 50

        // s22 LRU + 扩容
        run {
            val cache = ImageProvider.bitmapLruCache
            rec("s22_lru", "maxStart=" + cache.maxSize())
            ImageProvider.put("k40", Bitmap(1, 1, 40 * M))
            rec("s22_lru", "sizeAfter40=" + cache.size())
            rec("s22_lru", "countAfter40=" + cache.count)
            ImageProvider.put("k20", Bitmap(1, 1, 20 * M))
            rec("s22_lru", "maxAfterGrow=" + cache.maxSize())
            rec("s22_lru", "sizeAfter60=" + cache.size())
            rec("s22_lru", "countAfter60=" + cache.count)
            rec("s22_lru", "hitK40=" + (ImageProvider.get("k40") != null))
            rec("s22_lru", "removeK20=" + (ImageProvider.remove("k20") != null))
            rec("s22_lru", "sizeAfterRemove=" + cache.size())
            rec("s22_lru", "countAfterRemove=" + cache.count)
            rec("s22_lru", "missing=" + (ImageProvider.get("nope") == null))
            cache.evictAll()
            rec("s22_lru", "sizeAfterEvictAll=" + cache.size())
        }

        // s23 put 替换 / recycled / remove
        run {
            ImageProvider.put("k1", Bitmap(1, 1, 1000))
            rec("s23_recycled", "size1=" + ImageProvider.bitmapLruCache.size())
            ImageProvider.put("k2", Bitmap(1, 1, 2000))
            rec("s23_recycled", "size2=" + ImageProvider.bitmapLruCache.size())
            rec("s23_recycled", "hitK1=" + (ImageProvider.get("k1") != null))
            ImageProvider.put("k1", Bitmap(1, 1, 500))
            rec("s23_recycled", "sizeAfterReplace=" + ImageProvider.bitmapLruCache.size())
            rec("s23_recycled", "removeK2=" + (ImageProvider.remove("k2") != null))
            rec("s23_recycled", "sizeAfterRemove=" + ImageProvider.bitmapLruCache.size())
            ImageProvider.put("kr", Bitmap(1, 1, 4, isRecycled = true))
            rec("s23_recycled", "recycledGet=" + (if (ImageProvider.get("kr") == null) "null" else "hit"))
            rec("s23_recycled", "recycledAfter=" + (if (ImageProvider.get("kr") == null) "null" else "hit"))
        }

        // s24 cacheImage
        val bEpub = Book(bookUrl = "file:///books/b1.epub", name = "b1", originName = "b1.epub")
        val p1Path = File(baseDir, "images/b1-p1.png").absolutePath
        BookHelp.imageByBookSrc[bEpub.bookUrl + "|p1"] = File(p1Path)
        EpubFile.images[bEpub.bookUrl + "|p1"] = "EPUB-IMG".toByteArray()
        run {
            val v1 = runBlocking { ImageProvider.cacheImage(bEpub, "p1", null) }
            rec("s24_cache_image", "epubPath=" + v1.name)
            rec("s24_cache_image", "epubWritten=" + (if (v1.exists()) v1.readText() else "null"))
            val v2 = runBlocking { ImageProvider.cacheImage(bEpub, "p1", null) }
            rec("s24_cache_image", "epubSecondExists=" + (v2 == v1 && v2.exists()))
            rec("s24_cache_image", "epubImageExist=" + BookHelp.isImageExist(bEpub, "p1"))
        }
        val bTxt = Book(bookUrl = "file:///books/t1.txt", name = "t1", originName = "t1.txt")
        val p2Path = File(baseDir, "images/t1-p2.png").absolutePath
        BookHelp.imageByBookSrc[bTxt.bookUrl + "|p2"] = File(p2Path)
        run {
            val v = runBlocking { ImageProvider.cacheImage(bTxt, "p2", BookSource("src1")) }
            rec("s24_cache_image", "textWritten=" + v.exists())
            rec("s24_cache_image", "saveCalls=" + BookHelp.saveCalls.joinToString(","))
        }

        // s25 refreshImage
        run {
            ParagraphBubbleRenderer.bubbleSrcs.add("bub")
            ImageProvider.put("bub#1", Bitmap(1, 1, 10))
            ImageProvider.put("bub#2", Bitmap(1, 1, 10))
            ImageProvider.put("other", Bitmap(1, 1, 10))
            val ok = runBlocking { ImageProvider.refreshImage(bEpub, "bub", null) }
            rec("s25_refresh_image", "bubbleRefresh=" + ok)
            val keys = ImageProvider.bitmapLruCache.snapshot().keys
            rec("s25_refresh_image", "bubbleKeysAfter=" + keys.count { it.startsWith("bub#") })
            rec("s25_refresh_image", "otherKept=" + keys.contains("other"))
        }
        run {
            ImageProvider.put(p1Path, Bitmap(1, 1, 10))
            val ok = runBlocking { ImageProvider.refreshImage(bEpub, "p1", null) }
            rec("s25_refresh_image", "epubRefresh=" + ok)
            rec("s25_refresh_image", "epubAfterContent=" + (if (File(p1Path).exists()) File(p1Path).readText() else "null"))
        }
        run {
            val r1 = File(baseDir, "images/r1.png")
            val r2 = File(baseDir, "images/r2.png")
            BookHelp.refreshResult = linkedSetOf(r1, r2)
            ImageProvider.put(r1.absolutePath, Bitmap(1, 1, 10))
            ImageProvider.put(r2.absolutePath, Bitmap(1, 1, 10))
            val ok = runBlocking { ImageProvider.refreshImage(bTxt, "r", null) }
            rec("s25_refresh_image", "copiesRefresh=" + ok)
            rec("s25_refresh_image", "copiesCalls=" + BookHelp.refreshCalls.joinToString(","))
            val keys = ImageProvider.bitmapLruCache.snapshot().keys
            rec("s25_refresh_image", "copyKeysAfter=" + keys.count { it == r1.absolutePath || it == r2.absolutePath })
        }

        // s26 getImageSize
        run {
            val s1Path = File(baseDir, "images/b1-size1.png").absolutePath
            BookHelp.imageByBookSrc[bEpub.bookUrl + "|size1"] = File(s1Path)
            BitmapFactory.decodedFiles[s1Path] = intArrayOf(120, 80)
            val size = runBlocking { ImageProvider.getImageSize(bEpub, "size1", null) }
            rec("s26_get_image_size", "bounds=" + size.width + "x" + size.height)
            val s2Path = File(baseDir, "images/b1-size2.png").absolutePath
            BookHelp.imageByBookSrc[bEpub.bookUrl + "|size2"] = File(s2Path)
            SvgUtils.sizes[s2Path] = Size(64, 32)
            val svg = runBlocking { ImageProvider.getImageSize(bEpub, "size2", null) }
            rec("s26_get_image_size", "svg=" + svg.width + "x" + svg.height)
            val s3Path = File(baseDir, "images/b1-size3.png").absolutePath
            BookHelp.imageByBookSrc[bEpub.bookUrl + "|size3"] = File(s3Path)
            AppLog.messages.clear()
            val bad = runBlocking { ImageProvider.getImageSize(bEpub, "size3", null) }
            rec("s26_get_image_size", "unsupported=" + bad.width + "x" + bad.height)
            rec("s26_get_image_size", "putDebug=" + AppLog.messages.contains("debug:ImageProvider: size3 Unsupported image type"))
            ParagraphBubbleRenderer.bubbleSrcs.add("bubs")
            ParagraphBubbleRenderer.sizeBySrc["bubs"] = Size(5, 6)
            val bub = runBlocking { ImageProvider.getImageSize(bEpub, "bubs", null) }
            rec("s26_get_image_size", "bubble=" + bub.width + "x" + bub.height)
        }

        // s27 getImage
        run {
            otherGateway.currentSettings.replaceEnableDefault = false
            val bReplace = Book(bookUrl = "file:///books/rep.txt", originName = "rep.txt", useReplaceRule = true)
            ToastLog.toasts.clear()
            val img = ImageProvider.getImage(bReplace, "  ", 10, null)
            rec("s27_get_image", "toastCount=" + ToastLog.toasts.size)
            rec("s27_get_image", "toastId=" + (ToastLog.toasts.firstOrNull() ?: -1))
            rec("s27_get_image", "useReplaceAfter=" + bReplace.getUseReplaceRule(false))
            rec("s27_get_image", "blankErrorSize=" + img.width + "x" + img.height)
            rec("s27_get_image", "blankSameAsError=" + ImageProvider.isErrorBitmap(img))
        }
        run {
            ParagraphBubbleRenderer.bubbleSrcs.add("bub1")
            ParagraphBubbleRenderer.rendered.clear()
            val a = ImageProvider.getImage(bTxt, "bub1", 100, 50)
            val b = ImageProvider.getImage(bTxt, "bub1", 100, 50)
            rec("s27_get_image", "bubble=" + a.width + "x" + a.height + "/" + b.width + "x" + b.height)
            rec("s27_get_image", "bubbleRenderCalls=" + ParagraphBubbleRenderer.rendered.size)
        }
        run {
            val i1Path = File(baseDir, "images/b1-img1.png").absolutePath
            BookHelp.imageByBookSrc[bEpub.bookUrl + "|img1"] = File(i1Path)
            File(i1Path).parentFile?.mkdirs()
            File(i1Path).writeText("raw")
            BitmapUtils.decodeCalls.clear()
            BitmapUtils.decodeResults[i1Path] = Bitmap(120, 80)
            val a = ImageProvider.getImage(bEpub, "img1", 60, null)
            val b = ImageProvider.getImage(bEpub, "img1", 60, null)
            rec("s27_get_image", "decoded=" + a.width + "x" + a.height + "/" + b.width + "x" + b.height)
            rec("s27_get_image", "decodedCalls=" + BitmapUtils.decodeCalls.size)
        }
        run {
            val i2Path = File(baseDir, "images/b1-img2.png").absolutePath
            BookHelp.imageByBookSrc[bEpub.bookUrl + "|img2"] = File(i2Path)
            File(i2Path).parentFile?.mkdirs()
            File(i2Path).writeText("raw")
            BitmapUtils.decodeCalls.clear()
            BitmapUtils.decodeResults[i2Path] = null
            SvgUtils.bitmaps[i2Path] = null
            val a = ImageProvider.getImage(bEpub, "img2", 60, null)
            val b = ImageProvider.getImage(bEpub, "img2", 60, null)
            rec("s27_get_image", "failSame=" + (ImageProvider.isErrorBitmap(a) && ImageProvider.isErrorBitmap(b)))
            rec("s27_get_image", "failDecodeCalls=" + BitmapUtils.decodeCalls.size)
            val cached = ImageProvider.bitmapLruCache[i2Path]
            rec("s27_get_image", "cachedError=" + (cached != null && ImageProvider.isErrorBitmap(cached)))
        }
        run {
            val i3Path = File(baseDir, "images/b1-img3.png").absolutePath
            BookHelp.imageByBookSrc[bEpub.bookUrl + "|img3"] = File(i3Path)
            File(i3Path).parentFile?.mkdirs()
            File(i3Path).writeText("raw")
            BitmapUtils.decodeResults[i3Path] = null
            SvgUtils.bitmaps[i3Path] = Bitmap(30, 40)
            val a = ImageProvider.getImage(bEpub, "img3", 60, null)
            rec("s27_get_image", "svgFallback=" + a.width + "x" + a.height)
        }
        run {
            ParagraphBubbleRenderer.bubbleSrcs.add("bubf")
            ParagraphBubbleRenderer.renderFail = true
            val a = ImageProvider.getImage(bTxt, "bubf", 10, null)
            ParagraphBubbleRenderer.renderFail = false
            rec("s27_get_image", "bubbleFailSame=" + ImageProvider.isErrorBitmap(a))
            val eb = ImageProvider.getImage(bTxt, "no-such-src", 1, null)
            rec("s27_get_image", "isError=" + ImageProvider.isErrorBitmap(eb) + "/" + ImageProvider.isErrorBitmap(Bitmap(1, 1)))
        }

        // s28 clear
        run {
            runBlocking { ImageProvider.clear() }
            rec("s28_clear", "sizeAfterClear=" + ImageProvider.bitmapLruCache.size())
        }

        print(render())
    }
}
