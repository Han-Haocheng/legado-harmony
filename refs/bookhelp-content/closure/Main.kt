package io.legado.app.help.book

import io.legado.app.constant.AppLog
import io.legado.app.constant.BookType
import io.legado.app.data.appDb
import io.legado.app.data.entities.Book
import io.legado.app.data.entities.BookChapter
import io.legado.app.data.entities.BookSource
import io.legado.app.domain.gateway.DownloadCacheSettingsGateway
import io.legado.app.domain.gateway.ReadSettingsGateway
import io.legado.app.domain.gateway.StubDownloadCacheSettingsGateway
import io.legado.app.domain.gateway.StubReadSettingsGateway
import io.legado.app.model.analyzeRule.AnalyzeUrlFixtures
import io.legado.app.model.localBook.LocalBook
import io.legado.app.model.localBook.TextFile
import io.legado.app.utils.EventLog
import io.legado.app.utils.HtmlFormatter
import io.legado.app.utils.ImageUtils
import io.legado.app.utils.MD5Utils
import io.legado.app.utils.StringUtils
import io.legado.app.utils.stubWifiConnect
import kotlinx.coroutines.flow.toList
import kotlinx.coroutines.runBlocking
import org.koin.core.context.GlobalContext
import splitties.init.appCtx
import java.io.File
import java.util.Base64

/**
 * 闭包内 harness：驱动 BookHelp 内容/图片缓存批（上游 BookHelp.kt:229-985 逐字抽取片段）跑确定性场景。
 * 边界替身由 manual-extractions.json 注入；与产品重放树同形。
 */
object Main {
    private val scenarios = LinkedHashMap<String, MutableList<String>>()
    private val root: File = File("out/bookhelp-content-fs").absoluteFile
    private val readGw = StubReadSettingsGateway()
    private val cacheGw = StubDownloadCacheSettingsGateway()
    private val source = BookSource("https://src.example.com", "测试源")

    private fun rec(scenario: String, row: String) {
        scenarios.getOrPut(scenario) { mutableListOf() }.add(row)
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

    private fun rel(f: File): String {
        val base = root.absolutePath + File.separator
        return if (f.absolutePath.startsWith(base)) f.absolutePath.substring(base.length) else f.absolutePath
    }

    private fun rel(f: String): String = rel(File(f))

    private fun reset() {
        root.deleteRecursively()
        root.mkdirs()
        appCtx.externalFilesDir = root
        appCtx.filesDir = root
        readGw.currentSettings.tocCountWords = true
        readGw.currentSettings.preDownloadNum = 3
        cacheGw.currentSettings.threadCount = 4
        cacheGw.currentSettings.imageRetainNum = 0
        appDb.bookChapterDao.updates.clear()
        appDb.bookChapterDao.offsetUpdates.clear()
        appDb.bookChapterDao.chaptersByBook = { emptyList() }
        ContentProcessor.invalidations.clear()
        EventLog.events.clear()
        LocalBook.calls.clear()
        LocalBook.contentProvider = { _, _ -> null }
        TextFile.clearCount = 0
        AppLog.errors.clear()
        AnalyzeUrlFixtures.reset()
        ImageUtils.skipDecodeProvider = { _, _ -> false }
        ImageUtils.decodeProvider = { _, bytes, _, _, _ -> bytes }
        stubWifiConnect = false
    }

    private fun mkBook(url: String, name: String, type: Int = BookType.text): Book {
        return Book(bookUrl = url, name = name, origin = "https://src.example.com", originName = "", type = type)
    }

    private fun mkChapter(index: Int, bookUrl: String, title: String, url: String): BookChapter {
        return BookChapter(url = url, title = title, bookUrl = bookUrl, index = index)
    }

    private fun b64(s: String): String =
        Base64.getEncoder().encodeToString(s.toByteArray(Charsets.UTF_8))

    private fun bmp(w: Int, h: Int): ByteArray = "BMP:${w}x${h}".toByteArray(Charsets.UTF_8)

    private fun invalText(): String = ContentProcessor.invalidations.joinToString(",")
    private fun offsetsText(): String = appDb.bookChapterDao.offsetUpdates.joinToString(",")
    private fun offsetsFor(book: Book): String = offsetsText().replace(book.bookUrl, "BOOK")
    private fun eventsText(): String = EventLog.events.joinToString(",")
    private fun updatesCount(): Int = appDb.bookChapterDao.updates.size

    private fun writeRaw(file: File, text: String) {
        file.parentFile?.mkdirs()
        file.writeText(text)
    }

    private fun run() {
        reset()

        // s01_save_content_basic
        run {
            reset()
            readGw.currentSettings.tocCountWords = true
            val book = mkBook("https://example.com/s01", "书一:名/字?")
            val ch = mkChapter(3, book.bookUrl, "第三章 测试", "https://example.com/s01/c3")
            val content = "第一段 &amp; 正文\n<img src=\"https://img.example.com/a.png\">\n第二段"
            val file = BookHelp.getChapterContentFile(book, ch)
            BookHelp.saveContent(source, book, ch, content)
            rec("s01_save_content_basic", "file=" + rel(file))
            rec("s01_save_content_basic", "exists=" + file.isFile + "|readBack=" + (file.readText() == content))
            rec("s01_save_content_basic", "updates=" + updatesCount() + "|wordCount=" + ch.wordCount)
            rec("s01_save_content_basic", "offsets=0|invalidations=" + invalText() + "|events=" + eventsText())
            rec("s01_save_content_basic", "expectedWc=" + StringUtils.wordCountFormat(HtmlFormatter.countReadableTextLength(content)))
        }

        // s02_save_text_empty_noop
        run {
            reset()
            val book = mkBook("https://example.com/s02", "空")
            val ch = mkChapter(2, book.bookUrl, "第二章", "https://example.com/s02/c2")
            val file = BookHelp.getChapterContentFile(book, ch)
            BookHelp.saveContent(source, book, ch, "")
            rec("s02_save_text_empty_noop", "emptyContentFile=" + file.isFile)
            rec("s02_save_text_empty_noop", "updates=" + updatesCount() + "|invalidations=" + invalText() + "|events=" + eventsText())
            BookHelp.saveText(book, ch, "   ", false, true)
            rec("s02_save_text_empty_noop", "blankContentFile=" + file.isFile + "|blankFileContent=[" + file.readText() + "]")
        }

        // s03_save_text_notify_false_and_toc_off
        run {
            reset()
            readGw.currentSettings.tocCountWords = true
            val book = mkBook("https://example.com/s03", "通知")
            val ch = mkChapter(0, book.bookUrl, "第零章", "https://example.com/s03/c0")
            BookHelp.saveText(book, ch, "正文 &lt;b&gt;abc&lt;/b&gt;", false, false)
            val file = BookHelp.getChapterContentFile(book, ch)
            rec("s03_save_text_notify_false_and_toc_off", "notifyFalse=file:" + file.isFile + "|updates:" + updatesCount()
                + "|inval:" + ContentProcessor.invalidations.size + "|wc:" + ch.wordCount)
            reset()
            readGw.currentSettings.tocCountWords = false
            val book2 = mkBook("https://example.com/s03b", "通知2")
            val ch2 = mkChapter(0, book2.bookUrl, "第零章", "https://example.com/s03b/c0")
            BookHelp.saveText(book2, ch2, "abc", false, true)
            val file2 = BookHelp.getChapterContentFile(book2, ch2)
            rec("s03_save_text_notify_false_and_toc_off", "tocOff=file:" + file2.isFile + "|updates:" + updatesCount()
                + "|inval:" + ContentProcessor.invalidations.size)
            reset()
            readGw.currentSettings.tocCountWords = true
            val book3 = mkBook("https://example.com/s03c", "图书", BookType.image)
            val ch3 = mkChapter(0, book3.bookUrl, "图章", "https://example.com/s03c/c0")
            BookHelp.saveText(book3, ch3, "abc", false, true)
            val file3 = BookHelp.getChapterContentFile(book3, ch3)
            rec("s03_save_text_notify_false_and_toc_off", "imageBook=file:" + file3.isFile + "|updates:" + updatesCount()
                + "|inval:" + ContentProcessor.invalidations.size)
        }

        // s04_readable_text_length_matrix
        run {
            reset()
            readGw.currentSettings.tocCountWords = true
            val book = mkBook("https://example.com/s04", "字数")
            val contents = listOf(
                "纯文本ABC123",
                "中文 &amp; 符号",
                "<img src=\"data:image/png;base64,QUJDREVGRw==\">有效文字",
                "<svg width=\"10\" height=\"10\"><path d=\"M0 0\"/></svg>abc",
                "abc<svg>unclosed",
                "<script>var x=1;</script>ok",
                "![alt](https://img.example.com/x.png)图",
                "<?xml version=\"1.0\"?><!doctype html>正文",
                "a&#20013;b",
                "　全角空格\t换行\n结束",
                "<p>一段</p><br/>二段",
                "x".repeat(10005),
                "x".repeat(12500),
            )
            val parts = ArrayList<String>()
            contents.forEachIndexed { i, content ->
                val ch = mkChapter(i, book.bookUrl, "T" + i, "https://example.com/s04/c" + i)
                BookHelp.saveText(book, ch, content, false, false)
                parts.add("c" + i + "=" + ch.wordCount)
            }
            rec("s04_readable_text_length_matrix", parts.joinToString("|"))
        }

        // s05_path_helpers
        run {
            reset()
            val book = mkBook("https://example.com/s05", "路径测试")
            val ch = mkChapter(7, book.bookUrl, "第七章", "https://example.com/s05/c7")
            rec("s05_path_helpers", "content=" + rel(BookHelp.getChapterContentFile(book, ch)))
            rec("s05_path_helpers", "contentNr=" + rel(BookHelp.getChapterContentFile(book, ch, "nr")))
            val srcs = listOf(
                "https://x/a.png", "https://x/a.JPEG", "https://x/a.webp?k=1", "https://x/a.badtoolongext",
                "https://x/noext", "https://x/a.png#frag", "https://x/a.123", "https://x/a_png",
            )
            rec("s05_path_helpers", "suffixes=" + srcs.map { BookHelp.getImageSuffix(it) }.joinToString("|"))
            val pngSrc = "https://img.example.com/s05-x.png"
            BookHelp.writeImage(book, pngSrc, bmp(2, 2))
            val imageFile = BookHelp.getImage(book, pngSrc)
            rec("s05_path_helpers", "writeImage=" + rel(imageFile) + "|exists=" + imageFile.isFile)
            val ySrc = "https://img.example.com/s05-y.png"
            BookHelp.writeImage(book, ch, ySrc, bmp(3, 3))
            val chapterImage = BookHelp.getImage(book, ch, ySrc)
            rec("s05_path_helpers", "writeChapterImage=" + rel(chapterImage) + "|exists=" + chapterImage.isFile)
            val zSrc = "https://img.example.com/s05-z.png"
            val current = BookHelp.getImage(book, ch, zSrc)
            val legacy = File(File(root, "book_cache/" + book.getFolderName() + "/images"),
                MD5Utils.md5Encode16(zSrc) + "." + BookHelp.getImageSuffix(zSrc))
            writeRaw(legacy, "BMP:1x1")
            val fallback = BookHelp.getImage(book, ch, zSrc)
            val viaBook = BookHelp.getImage(book, zSrc)
            rec("s05_path_helpers", "imgCurrent=" + rel(current) + "|legacy=" + rel(legacy)
                + "|fallback=" + rel(fallback) + "|viaBook=" + rel(viaBook))
        }

        // s06_has_content_variants
        run {
            reset()
            val book = mkBook("https://example.com/s06", "变体")
            val ch = mkChapter(0, book.bookUrl, "第零章", "https://example.com/s06/c0")
            rec("s06_has_content_variants",
                "onlineEmpty=content:" + BookHelp.hasContent(book, ch)
                    + "|imageFiles:" + BookHelp.hasImageFilesCached(book, ch)
                    + "|imageContent:" + BookHelp.hasImageContent(book, ch)
                    + "|complete:" + BookHelp.isChapterCacheComplete(book, ch)
                    + "|getContent:" + BookHelp.getContent(book, ch)
                    + "|len:" + BookHelp.getCachedContentLength(book, ch)
                    + "|info:" + BookHelp.getCachedContentInfo(book, ch))
            val localBook = mkBook("file:///tmp/s06.txt", "本地书", BookType.local or BookType.text)
            localBook.origin = BookType.localTag
            localBook.originName = "a.txt"
            val localCh = mkChapter(0, localBook.bookUrl, "本地章", "https://example.com/s06/l0")
            rec("s06_has_content_variants",
                "localTxt=content:" + BookHelp.hasContent(localBook, localCh)
                    + "|complete:" + BookHelp.isChapterCacheComplete(localBook, localCh)
                    + "|chapterFiles:[" + BookHelp.getChapterFiles(localBook).sorted().joinToString(",") + "]")
            val volumeCh = mkChapter(5, book.bookUrl, "第五卷", "第五卷-卷一")
            volumeCh.isVolume = true
            rec("s06_has_content_variants", "volume=content:" + BookHelp.hasContent(book, volumeCh))
            BookHelp.saveText(book, ch, "正文6", false, false)
            rec("s06_has_content_variants",
                "afterSave=content:" + BookHelp.hasContent(book, ch) + "|getContent:" + BookHelp.getContent(book, ch))
        }

        // s07_get_content_cache_and_del
        run {
            reset()
            val book = mkBook("https://example.com/s07", "缓存读删")
            val ch = mkChapter(0, book.bookUrl, "T7", "https://example.com/s07/c7")
            val file = BookHelp.getChapterContentFile(book, ch)
            writeRaw(file, "")
            val gotEmpty = BookHelp.getContent(book, ch)
            rec("s07_get_content_cache_and_del", "emptyCache=getContent:" + gotEmpty + "|existsAfter:" + file.exists())
            val big = "A".repeat(1500)
            BookHelp.saveText(book, ch, big, false, false)
            val info = BookHelp.getCachedContentInfo(book, ch)
            val got = BookHelp.getContent(book, ch)
            rec("s07_get_content_cache_and_del", "cached=len:" + BookHelp.getCachedContentLength(book, ch)
                + "|infoLen:" + info?.contentLength + "|prefixLen:" + info?.prefix?.length
                + "|getContentLen:" + got?.length)
            val beforeDel = ContentProcessor.invalidations.size
            BookHelp.delContent(book, ch)
            rec("s07_get_content_cache_and_del", "afterDel=exists:" + file.exists() + "|dirExists:" + file.parentFile!!.exists()
                + "|invalAdded:" + (ContentProcessor.invalidations.size - beforeDel)
                + "|lastInval:" + ContentProcessor.invalidations.last())
            writeRaw(file, "回")
            writeRaw(File(file.parentFile, "keep.png"), "BMP:1x1")
            BookHelp.delContent(book, ch)
            rec("s07_get_content_cache_and_del", "delWithImage=contentExists:" + file.exists()
                + "|dirExists:" + file.parentFile!!.exists()
                + "|invalAdded:" + (ContentProcessor.invalidations.size - beforeDel - 1))
            val legacy = File(File(root, "book_cache/" + book.getFolderName()), ch.getFileName())
            writeRaw(legacy, "LEGACY")
            val legacyGot = BookHelp.getContent(book, ch)
            val legacyLen = BookHelp.getCachedContentLength(book, ch)
            BookHelp.delContent(book, ch)
            rec("s07_get_content_cache_and_del", "legacy=getContent:" + legacyGot + "|len:" + legacyLen
                + "|afterDel:" + legacy.exists())
        }

        // s08_get_content_local_and_epub
        run {
            reset()
            val localTxt = mkBook("file:///tmp/b8.txt", "本地TXT", BookType.local or BookType.text)
            localTxt.origin = BookType.localTag
            localTxt.originName = "b.txt"
            val ch1 = mkChapter(0, localTxt.bookUrl, "本地章", "https://example.com/s08/l0")
            LocalBook.contentProvider = { _, _ -> "本地TXT正文" }
            val c1 = BookHelp.getContent(localTxt, ch1)
            val f1 = BookHelp.getChapterContentFile(localTxt, ch1)
            rec("s08_get_content_local_and_epub", "localTxt=content:" + c1 + "|file:" + f1.exists()
                + "|calls:" + LocalBook.calls.size)
            LocalBook.contentProvider = { _, _ -> "EPUB正文" }
            val localEpub = mkBook("file:///tmp/b8.epub", "本地EPUB", BookType.local or BookType.text)
            localEpub.origin = BookType.localTag
            localEpub.originName = "c.epub"
            val ch2 = mkChapter(0, localEpub.bookUrl, "本地章2", "https://example.com/s08/l1")
            val f2 = BookHelp.getChapterContentFile(localEpub, ch2)
            val c2 = BookHelp.getContent(localEpub, ch2)
            rec("s08_get_content_local_and_epub", "localEpub=content:" + c2 + "|file:" + f2.exists()
                + "|cache:" + (if (f2.exists()) f2.readText() else "null")
                + "|inval:" + ContentProcessor.invalidations.size + "|updates:" + updatesCount()
                + "|calls:" + LocalBook.calls.size)
            LocalBook.contentProvider = { _, _ -> null }
            val localNull = mkBook("file:///tmp/b8n.txt", "本地空", BookType.local or BookType.text)
            localNull.origin = BookType.localTag
            localNull.originName = "n.txt"
            val ch3 = mkChapter(0, localNull.bookUrl, "空章", "https://example.com/s08/l2")
            val c3 = BookHelp.getContent(localNull, ch3)
            val f3 = BookHelp.getChapterContentFile(localNull, ch3)
            rec("s08_get_content_local_and_epub", "localNull=content:" + c3 + "|file:" + f3.exists())
            LocalBook.contentProvider = { _, _ -> "本地TXT正文" }
            val localStale = mkBook("file:///tmp/b8s.txt", "本地脏", BookType.local or BookType.text)
            localStale.origin = BookType.localTag
            localStale.originName = "s.txt"
            val ch4 = mkChapter(0, localStale.bookUrl, "脏章", "https://example.com/s08/l3")
            val f4 = BookHelp.getChapterContentFile(localStale, ch4)
            writeRaw(f4, "")
            val c4 = BookHelp.getContent(localStale, ch4)
            rec("s08_get_content_local_and_epub", "staleEmpty=content:" + c4 + "|file:" + f4.exists())
        }

        // s09_flow_and_count_images
        run {
            reset()
            val book = mkBook("https://example.com/s09", "图片流")
            val ch = mkChapter(0, book.bookUrl, "T9", "https://example.com/a/b/c.html")
            val content = "x<img src=\"https://img.example.com/1.png\">y<img src=\"rel/2.jpg\">z<img src=\"\">w<img src=\"data:image/png;base64,QUJD\">t"
            val flow = runBlocking { BookHelp.flowImages(ch, content).toList() }
            rec("s09_flow_and_count_images", "flow=" + flow.joinToString("|"))
            rec("s09_flow_and_count_images", "count=" + BookHelp.countImagesInContent(ch, content))
        }

        // s10_has_image_content_and_files_cached
        run {
            reset()
            val book = mkBook("https://example.com/s10", "图片判定")
            val ch = mkChapter(0, book.bookUrl, "T10", "https://example.com/s10/c10")
            val png = "https://img.example.com/p.png"
            val svg = "https://img.example.com/q.svg"
            val content = "正文<img src=\"${png}\"><img src=\"${svg}\">"
            rec("s10_has_image_content_and_files_cached", "noContent=files:" + BookHelp.hasImageFilesCached(book, ch)
                + "|images:" + BookHelp.hasImageContent(book, ch))
            BookHelp.saveText(book, ch, content, false, false)
            rec("s10_has_image_content_and_files_cached", "contentOnly=files:" + BookHelp.hasImageFilesCached(book, ch)
                + "|images:" + BookHelp.hasImageContent(book, ch))
            BookHelp.writeImage(book, ch, png, bmp(2, 3))
            rec("s10_has_image_content_and_files_cached", "oneImage=files:" + BookHelp.hasImageFilesCached(book, ch)
                + "|images:" + BookHelp.hasImageContent(book, ch))
            BookHelp.writeImage(book, ch, svg, "<svg width=\"10\" height=\"20\"></svg>".toByteArray())
            rec("s10_has_image_content_and_files_cached", "allValid=files:" + BookHelp.hasImageFilesCached(book, ch)
                + "|images:" + BookHelp.hasImageContent(book, ch)
                + "|complete:" + BookHelp.isChapterCacheComplete(book, ch)
                + "|explicit:" + BookHelp.hasExplicitImageContent(book, ch))
            writeRaw(BookHelp.getImage(book, ch, svg), "notimg")
            rec("s10_has_image_content_and_files_cached", "qInvalid=files:" + BookHelp.hasImageFilesCached(book, ch)
                + "|images:" + BookHelp.hasImageContent(book, ch)
                + "|complete:" + BookHelp.isChapterCacheComplete(book, ch))
            BookHelp.writeImage(book, ch, svg, "<svg viewBox=\"0 0 30 40\"></svg>".toByteArray())
            rec("s10_has_image_content_and_files_cached", "qSvgViewBox=images:" + BookHelp.hasImageContent(book, ch))
            val localBook = mkBook("file:///tmp/s10.txt", "本地图", BookType.local or BookType.text)
            localBook.origin = BookType.localTag
            localBook.originName = "a.txt"
            val localCh = mkChapter(0, localBook.bookUrl, "本地章", "https://example.com/s10/l0")
            rec("s10_has_image_content_and_files_cached", "localComplete=" + BookHelp.isChapterCacheComplete(localBook, localCh))
        }

        // s11_save_images_data_uri_and_reuse
        run {
            reset()
            val book = mkBook("https://example.com/s11", "数据图")
            val ch = mkChapter(0, book.bookUrl, "T11", "https://example.com/s11/c0")
            val u1 = "data:image/png;base64," + b64("BMP:2x2")
            val u2 = "data:image/png;base64," + b64("BAD")
            val u3 = "data:image/svg+xml;base64," + b64("<svg width=\"5\" height=\"6\"></svg>")
            val content = "<img src=\"${u1}\"><img src=\"${u2}\"><img src=\"${u3}\">"
            BookHelp.saveText(book, ch, content, false, false)
            val progress = ArrayList<String>()
            val failures = runBlocking {
                BookHelp.saveImages(source, book, ch, content, 2, { completed: Int, total: Int ->
                    progress.add("$completed/$total")
                }, false)
            }
            val f1 = BookHelp.getImage(book, ch, u1)
            val f2 = BookHelp.getImage(book, ch, u2)
            val f3 = BookHelp.getImage(book, ch, u3)
            rec("s11_save_images_data_uri_and_reuse", "first=failures:" + failures + "|progress:" + progress.joinToString(",")
                + "|files:" + f1.isFile + "," + f2.isFile + "," + f3.isFile
                + "|fetches:" + AnalyzeUrlFixtures.networkFetches)
            val progress2 = ArrayList<String>()
            val failures2 = runBlocking {
                BookHelp.saveImages(source, book, ch, content, 2, { completed: Int, total: Int ->
                    progress2.add("$completed/$total")
                }, false)
            }
            rec("s11_save_images_data_uri_and_reuse", "reuse=failures:" + failures2 + "|progress:" + progress2.joinToString(",")
                + "|fetches:" + AnalyzeUrlFixtures.networkFetches
                + "|explicit:" + BookHelp.hasExplicitImageContent(book, ch))
            val u4 = "data:image/png;base64," + b64("BMP:4x4")
            val content4 = "<img src=\"${u4}\">"
            BookHelp.saveText(book, ch, content4, false, false)
            val progress3 = ArrayList<String>()
            val failures3 = runBlocking {
                BookHelp.saveImages(source, book, ch, content4, 2, { completed: Int, total: Int ->
                    progress3.add("$completed/$total")
                }, true)
            }
            val f4 = BookHelp.getImage(book, ch, u4)
            val index4 = File(f4.parentFile, ".downloads/" + f4.name)
            rec("s11_save_images_data_uri_and_reuse", "explicit=failures:" + failures3 + "|progress:" + progress3.joinToString(",")
                + "|file:" + f4.isFile + "|index:" + index4.isFile
                + "|explicitNow:" + BookHelp.hasExplicitImageContent(book, ch)
                + "|indexText:" + (if (index4.isFile) index4.readLines().filter { !it.startsWith("#") && it.isNotEmpty() }.sorted().joinToString("|") else "null"))
        }

        // s12_save_image_http_decode_matrix
        run {
            reset()
            val book = mkBook("https://example.com/s12", "网络图")
            val ch = mkChapter(0, book.bookUrl, "T12", "https://example.com/s12/c0")
            val src1 = "https://img.example.com/1.png"
            val src2 = "https://img.example.com/2.png"
            AnalyzeUrlFixtures.networkBodies[src1] = bmp(3, 3)
            AnalyzeUrlFixtures.networkBodies[src2] = bmp(5, 5)
            ImageUtils.decodeProvider = { _, _, _, _, _ -> "BMP:7x7".toByteArray() }
            val content = "<img src=\"${src1}\"><img src=\"${src2}\">"
            val progress = ArrayList<String>()
            val failures = runBlocking {
                BookHelp.saveImages(source, book, ch, content, 2, { completed: Int, total: Int ->
                    progress.add("$completed/$total")
                }, false)
            }
            val f1 = BookHelp.getImage(book, ch, src1)
            val f2 = BookHelp.getImage(book, ch, src2)
            rec("s12_save_image_http_decode_matrix", "decodeCourse=failures:" + failures + "|progress:" + progress.joinToString(",")
                + "|fetches:" + AnalyzeUrlFixtures.networkFetches
                + "|f1:" + (if (f1.isFile) f1.readText() else "missing")
                + "|f2:" + (if (f2.isFile) f2.readText() else "missing"))
            val progressReuse = ArrayList<String>()
            val failuresReuse = runBlocking {
                BookHelp.saveImages(source, book, ch, content, 2, { completed: Int, total: Int ->
                    progressReuse.add("$completed/$total")
                }, false)
            }
            var onDownload = 0
            val retReuse = runBlocking {
                BookHelp.saveImage(source, book, src1, ch, false, false, { onDownload++ }, null)
            }
            rec("s12_save_image_http_decode_matrix", "reuse=failures:" + failuresReuse + "|fetches:" + AnalyzeUrlFixtures.networkFetches
                + "|ret:" + retReuse + "|onDownload:" + onDownload)
            val src3 = "https://img.example.com/3.png"
            AnalyzeUrlFixtures.networkBodies[src3] = bmp(2, 2)
            ImageUtils.skipDecodeProvider = { _, _ -> true }
            ImageUtils.decodeProvider = { _, _, _, _, _ -> null }
            val retSkip = runBlocking {
                BookHelp.saveImage(source, book, src3, ch, false, false, { onDownload++ }, null)
            }
            val f3 = BookHelp.getImage(book, ch, src3)
            rec("s12_save_image_http_decode_matrix", "skipDecode=ret:" + retSkip + "|content:"
                + (if (f3.isFile) f3.readText() else "missing")
                + "|fetches:" + AnalyzeUrlFixtures.networkFetches + "|onDownload:" + onDownload)
            ImageUtils.skipDecodeProvider = { _, _ -> false }
            val src4 = "https://img.example.com/4.png"
            AnalyzeUrlFixtures.networkBodies[src4] = bmp(2, 2)
            val retNull = runBlocking {
                BookHelp.saveImage(source, book, src4, ch, false, false, { onDownload++ }, null)
            }
            val f4 = BookHelp.getImage(book, ch, src4)
            rec("s12_save_image_http_decode_matrix", "decodeNull=ret:" + retNull + "|exists:" + f4.isFile
                + "|fetches:" + AnalyzeUrlFixtures.networkFetches + "|onDownload:" + onDownload)
            val src5 = "https://img.example.com/5.png"
            AnalyzeUrlFixtures.networkBodies[src5] = bmp(2, 2)
            ImageUtils.decodeProvider = { _, _, _, _, _ -> "bad".toByteArray() }
            val retBad = runBlocking {
                BookHelp.saveImage(source, book, src5, ch, false, false, { onDownload++ }, null)
            }
            val f5 = BookHelp.getImage(book, ch, src5)
            rec("s12_save_image_http_decode_matrix", "writeInvalid=ret:" + retBad + "|exists:" + f5.isFile
                + "|fetches:" + AnalyzeUrlFixtures.networkFetches + "|onDownload:" + onDownload)
        }

        // s13_save_image_online_only_wifi
        run {
            reset()
            val book = mkBook("https://example.com/s13", "在线图")
            val ch = mkChapter(0, book.bookUrl, "T13", "https://example.com/s13/c0")
            val src1 = "https://img.example.com/13.png"
            AnalyzeUrlFixtures.networkBodies[src1] = bmp(6, 6)
            var onDownload = 0
            stubWifiConnect = false
            val retWifiOff = runBlocking {
                BookHelp.saveImage(source, book, src1, ch, true, true, { onDownload++ }, null)
            }
            val f1 = BookHelp.getImage(book, ch, src1)
            val m1 = File(f1.parentFile, ".online/" + f1.name)
            rec("s13_save_image_online_only_wifi", "wifiOff=ret:" + retWifiOff + "|onDownload:" + onDownload
                + "|fetches:" + AnalyzeUrlFixtures.networkFetches + "|exists:" + f1.isFile + "|online:" + m1.isFile)
            stubWifiConnect = true
            val retWifiOn = runBlocking {
                BookHelp.saveImage(source, book, src1, ch, true, true, { onDownload++ }, null)
            }
            rec("s13_save_image_online_only_wifi", "wifiOn=ret:" + retWifiOn + "|fetches:" + AnalyzeUrlFixtures.networkFetches
                + "|exists:" + f1.isFile + "|online:" + m1.isFile
                + "|content:" + (if (f1.isFile) f1.readText() else "missing"))
            stubWifiConnect = false
            val dataSrc = "data:image/png;base64," + b64("BMP:1x1")
            val retData = runBlocking {
                BookHelp.saveImage(source, book, dataSrc, ch, true, true, { onDownload++ }, null)
            }
            val f2 = BookHelp.getImage(book, ch, dataSrc)
            val m2 = File(f2.parentFile, ".online/" + f2.name)
            rec("s13_save_image_online_only_wifi", "dataUri=ret:" + retData + "|fetches:" + AnalyzeUrlFixtures.networkFetches
                + "|exists:" + f2.isFile + "|online:" + m2.isFile)
            val retOnlineReuse = runBlocking {
                BookHelp.saveImage(source, book, src1, ch, true, true, { onDownload++ }, null)
            }
            rec("s13_save_image_online_only_wifi", "onlineReuse=ret:" + retOnlineReuse
                + "|fetches:" + AnalyzeUrlFixtures.networkFetches + "|onDownload:" + onDownload + "|online:" + m1.isFile)
            val retPlainReuse = runBlocking {
                BookHelp.saveImage(source, book, src1, ch, false, false, { onDownload++ }, null)
            }
            rec("s13_save_image_online_only_wifi", "plainReuse=ret:" + retPlainReuse + "|online:" + m1.isFile)
        }

        // s14_is_chapter_image_cache_complete
        run {
            reset()
            val matrix = listOf(listOf(0, 1), listOf(0, 0), listOf(1, 1), listOf(2, 0)).map { p ->
                BookHelp.isChapterImageCacheComplete(p[0], p[1] == 1).toString()
            }
            val book = mkBook("https://example.com/s14", "完成")
            val ch = mkChapter(0, book.bookUrl, "T14", "https://example.com/s14/c0")
            val src = "https://img.example.com/14.png"
            BookHelp.saveText(book, ch, "<img src=\"${src}\">", false, false)
            BookHelp.writeImage(book, ch, src, bmp(1, 1))
            val valid = BookHelp.isChapterImageCacheComplete(book, ch, 0).toString()
            val fail1 = BookHelp.isChapterImageCacheComplete(book, ch, 1).toString()
            val book2 = mkBook("https://example.com/s14b", "完成2")
            val ch2 = mkChapter(0, book2.bookUrl, "T14b", "https://example.com/s14b/c0")
            val noContent = BookHelp.isChapterImageCacheComplete(book2, ch2, 0).toString()
            rec("s14_is_chapter_image_cache_complete", "pure=" + matrix.joinToString(","))
            rec("s14_is_chapter_image_cache_complete", "chapter=valid:" + valid + "|fail1:" + fail1 + "|nocontent:" + noContent)
        }

        // s15_get_chapter_files_and_count_cached
        run {
            reset()
            val book = mkBook("https://example.com/s15", "计数测试")
            val folder = File(root, "book_cache/" + book.getFolderName())
            writeRaw(File(folder, "000-aaaa.nb"), "x")
            writeRaw(File(folder, "001-bbbb/001-bbbb.nb"), "y")
            writeRaw(File(folder, "001-bbbb/x.png"), "z")
            writeRaw(File(folder, "002-cccc/images/z.png"), "w")
            rec("s15_get_chapter_files_and_count_cached", "files=" + BookHelp.getChapterFiles(book).sorted().joinToString("|"))
            val localBook = mkBook("file:///tmp/s15.txt", "本地计数", BookType.local or BookType.text)
            localBook.origin = BookType.localTag
            localBook.originName = "a.txt"
            rec("s15_get_chapter_files_and_count_cached", "localFiles=" + BookHelp.getChapterFiles(localBook).sorted().joinToString("|"))
            val vol = mkChapter(0, book.bookUrl, "卷一", "卷一")
            vol.isVolume = true
            val ch0 = mkChapter(1, book.bookUrl, "C0", "https://example.com/s15/c0")
            val ch1 = mkChapter(2, book.bookUrl, "C1", "https://example.com/s15/c1")
            BookHelp.saveText(book, ch0, "内容15", false, false)
            appDb.bookChapterDao.chaptersByBook = { listOf(vol, ch0, ch1) }
            val count = runBlocking { BookHelp.countCachedChapters(book) }
            rec("s15_get_chapter_files_and_count_cached", "count=" + count)
        }

        // s16_legacy_and_located_image
        run {
            reset()
            val book = mkBook("https://example.com/s16", "历史图")
            val ch = mkChapter(0, book.bookUrl, "T16", "https://example.com/s16/c0")
            val src = "https://img.example.com/16.png"
            val legacy = BookHelp.getImage(book, src)
            val bookImageDir = File(root, "book_cache/" + book.getFolderName() + "/images")
            rec("s16_legacy_and_located_image", "emptyFallback=" + rel(legacy)
                + "|isLegacy=" + (legacy.parentFile == bookImageDir))
            val chapterImage = BookHelp.getImage(book, ch, src)
            writeRaw(chapterImage, "BMP:1x1")
            val located = BookHelp.getImage(book, src)
            rec("s16_legacy_and_located_image", "located=" + rel(located)
                + "|equalsChapter=" + (located.absolutePath == chapterImage.absolutePath))
            val book2 = mkBook("https://example.com/s16b", "历史图2")
            val ch2 = mkChapter(0, book2.bookUrl, "T16b", "https://example.com/s16b/c0")
            val src2 = "https://img.example.com/16b.png"
            val legacy2 = BookHelp.getImage(book2, src2)
            writeRaw(legacy2, "BMP:1x1")
            val fallback2 = BookHelp.getImage(book2, ch2, src2)
            rec("s16_legacy_and_located_image", "legacyFallback=" + rel(fallback2)
                + "|fromBookImageDir=" + (fallback2.absolutePath == legacy2.absolutePath)
                + "|existChapter=" + BookHelp.isImageExist(book2, ch2, src2)
                + "|existBook=" + BookHelp.isImageExist(book2, src2))
        }

        // s17_save_to_local_txt
        run {
            reset()
            val localFile = File(root, "local/local.txt")
            val raw1 = "旧章名\n旧正文AAA\n第二章\n新正文BBB\n"
            writeRaw(localFile, raw1)
            val book = Book(bookUrl = "file://" + localFile.absolutePath, name = "本地TXT", origin = "loc_book",
                originName = "local.txt", type = BookType.local or BookType.text)
            val ch = mkChapter(1, book.bookUrl, "旧章名", "https://example.com/s17/c1")
            val start = "旧章名\n".toByteArray(Charsets.UTF_8).size.toLong()
            val end = start + "旧正文AAA".toByteArray(Charsets.UTF_8).size.toLong()
            ch.start = start
            ch.end = end
            BookHelp.saveText(book, ch, "新正文CCC", true, false)
            val nb = BookHelp.getChapterContentFile(book, ch)
            rec("s17_save_to_local_txt", "replace=file:" + localFile.readText().replace("\n", "\\n")
                + "|diff:" + (ch.end!! - end) + "|end:" + ch.end
                + "|offsets:" + offsetsFor(book) + "|updates:" + updatesCount()
                + "|nb:" + nb.isFile)
            val raw2 = "T\nOLD\n\nnext"
            writeRaw(localFile, raw2)
            val ch2 = mkChapter(2, book.bookUrl, "T", "https://example.com/s17/c2")
            ch2.start = 2L
            ch2.end = 7L
            appDb.bookChapterDao.updates.clear()
            appDb.bookChapterDao.offsetUpdates.clear()
            TextFile.clearCount = 0
            BookHelp.saveText(book, ch2, "XY", true, false)
            rec("s17_save_to_local_txt", "gap=file:" + localFile.readText().replace("\n", "\\n")
                + "|diff:" + (ch2.end!! - 7L) + "|end:" + ch2.end
                + "|offsets:" + offsetsFor(book) + "|updates:" + updatesCount()
                + "|nb:" + BookHelp.getChapterContentFile(book, ch2).isFile)
            writeRaw(localFile, raw2)
            val ch3 = mkChapter(3, book.bookUrl, "T", "https://example.com/s17/c3")
            ch3.start = null
            ch3.end = null
            appDb.bookChapterDao.updates.clear()
            appDb.bookChapterDao.offsetUpdates.clear()
            TextFile.clearCount = 0
            BookHelp.saveText(book, ch3, "XY", true, false)
            rec("s17_save_to_local_txt", "nullOffsets=file:" + localFile.readText().replace("\n", "\\n")
                + "|offsets:" + offsetsFor(book) + "|updates:" + updatesCount()
                + "|nb:" + BookHelp.getChapterContentFile(book, ch3).isFile)
        }
    }

    @JvmStatic
    fun main(args: Array<String>) {
        GlobalContext.get().register(ReadSettingsGateway::class.java, readGw)
        GlobalContext.get().register(DownloadCacheSettingsGateway::class.java, cacheGw)
        run()
        println(render())
    }
}
