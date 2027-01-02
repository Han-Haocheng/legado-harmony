package io.legado.app

import android.content.Intent
import io.legado.app.constant.BookType
import io.legado.app.constant.EventBus
import io.legado.app.constant.IntentAction
import io.legado.app.data.appDb
import io.legado.app.data.entities.Book
import io.legado.app.data.entities.BookChapter
import io.legado.app.domain.gateway.BookExportSettingsGateway
import io.legado.app.domain.gateway.MangaExportGateway
import io.legado.app.domain.gateway.OtherSettingsGateway
import io.legado.app.domain.gateway.ReadSettingsGateway
import io.legado.app.domain.gateway.StubCacheFile
import io.legado.app.domain.gateway.TranslationCacheGateway
import io.legado.app.domain.gateway.TranslationSettingsGateway
import io.legado.app.domain.model.manga.MangaExportFormat
import io.legado.app.domain.model.settings.BookExportSettings
import io.legado.app.domain.model.settings.OtherSettings
import io.legado.app.domain.model.settings.ReadSettings
import io.legado.app.domain.model.settings.TranslationSettings
import io.legado.app.help.book.BookHelp
import io.legado.app.help.book.ContentProcessor
import io.legado.app.help.book.getExportFileName
import io.legado.app.model.localBook.LocalBook
import io.legado.app.service.ExportBookService
import io.legado.app.utils.StubFs
import com.bumptech.glide.ProbeCover
import kotlinx.coroutines.TestScheduler
import me.ag2s.epublib.epub.EpubHarness
import org.koin.core.context.GlobalContext
import probe.Probe

private class StubBookExportGateway(override var currentSettings: BookExportSettings) : BookExportSettingsGateway
private class StubTranslationSettingsGateway(override var currentSettings: TranslationSettings) : TranslationSettingsGateway
private class StubOtherSettingsGateway(override var currentSettings: OtherSettings) : OtherSettingsGateway
private class StubReadSettingsGateway(override var currentSettings: ReadSettings) : ReadSettingsGateway

private class StubTranslationCache : TranslationCacheGateway {
    val existsMap: LinkedHashMap<String, Boolean> = LinkedHashMap()
    val translationMap: LinkedHashMap<String, String?> = LinkedHashMap()

    private fun key(book: Book, chapter: BookChapter, lang: String): String =
        book.bookUrl + "#" + chapter.index + "@" + lang

    override fun getCacheFile(book: Book, bookChapter: BookChapter, targetLanguage: String): StubCacheFile {
        val k = key(book, bookChapter, targetLanguage)
        val e = existsMap[k] ?: false
        Probe.record("translation.exists:" + k + ":" + e)
        return StubCacheFile(e)
    }

    override suspend fun readTranslation(book: Book, bookChapter: BookChapter, targetLanguage: String): String? {
        val k = key(book, bookChapter, targetLanguage)
        Probe.record("translation.read:" + k)
        return translationMap[k]
    }
}

private class StubManga : MangaExportGateway {
    override suspend fun export(
        bookUrl: String,
        destination: String,
        format: MangaExportFormat,
        fileNameTemplate: String?,
        onProgress: (completed: Int, total: Int) -> Unit,
    ): String {
        Probe.record("manga.export:" + bookUrl + "|" + destination + "|" + format.toString() + "|" + (fileNameTemplate ?: "null"))
        onProgress(1, 3)
        Probe.record("manga.cb:progress=" + (ExportBookService.exportProgress[bookUrl] ?: -1) +
            ",msg=" + Probe.esc(ExportBookService.exportMsg[bookUrl] ?: "null"))
        onProgress(3, 3)
        Probe.record("manga.cb:progress=" + (ExportBookService.exportProgress[bookUrl] ?: -1) +
            ",msg=" + Probe.esc(ExportBookService.exportMsg[bookUrl] ?: "null"))
        return "manga-ok"
    }
}

private class Env {
    val exportGateway = StubBookExportGateway(defaultSettings())
    val translationSettings = StubTranslationSettingsGateway(TranslationSettings("zh"))
    val otherSettings = StubOtherSettingsGateway(OtherSettings(true))
    val readSettings = StubReadSettingsGateway(ReadSettings(0))
    val translationCache = StubTranslationCache()
    val manga = StubManga()
}

private fun defaultSettings(): BookExportSettings {
    val s = BookExportSettings()
    s.bookExportFileName = null
    s.episodeExportFileName = ""
    s.exportCharset = "UTF-8"
    s.exportUseReplace = true
    s.exportToWebDav = false
    s.exportNoChapterName = false
    s.enableCustomExport = false
    s.exportType = 0
    s.exportPictureFile = false
    s.parallelExportBook = false
    s.mangaExportFormat = MangaExportFormat("cbz")
    return s
}

private fun resetAll() {
    Probe.reset()
    appDb.reset()
    LocalBook.reset()
    BookHelp.reset()
    ContentProcessor.reset()
    StubFs.reset()
    ProbeCover.reset()
    GlobalContext.get().clear()
    ExportBookService.exportProgress.clear()
    ExportBookService.exportMsg.clear()
    TestScheduler.reset()
    EpubHarness.currentBookUrl = ""
}

private fun register(env: Env): ExportBookService {
    GlobalContext.get().register(BookExportSettingsGateway::class, env.exportGateway)
    GlobalContext.get().register(TranslationSettingsGateway::class, env.translationSettings)
    GlobalContext.get().register(OtherSettingsGateway::class, env.otherSettings)
    GlobalContext.get().register(ReadSettingsGateway::class, env.readSettings)
    GlobalContext.get().register(TranslationCacheGateway::class, env.translationCache)
    GlobalContext.get().register(MangaExportGateway::class, env.manga)
    val service = ExportBookService()
    service.onCreate()
    return service
}

private fun mkBook(
    url: String,
    name: String,
    author: String,
    origin: String = "src",
    originName: String = "源",
    type: Int = BookType.text,
    intro: String? = null,
    kind: String? = null,
    wordCount: String? = null,
    remark: String? = null,
    group: Int = 0,
    coverUrl: String? = null,
    totalChapterNum: Int = 0,
    latestChapterTime: Long = 0L,
): Book {
    val b = Book(bookUrl = url, name = name, author = author, origin = origin, originName = originName, type = type)
    b.intro = intro
    b.kind = kind
    b.wordCount = wordCount
    b.remark = remark
    b.group = group
    b.coverUrl = coverUrl
    b.totalChapterNum = totalChapterNum
    b.latestChapterTime = latestChapterTime
    appDb.bookDao.books[url] = b
    return b
}

private fun defChapter(
    bookUrl: String,
    index: Int,
    title: String,
    urlStr: String = "",
    isVolume: Boolean = false,
    isVip: Boolean = false,
    content: String? = null,
): BookChapter {
    val c = BookChapter(bookUrl = bookUrl, index = index, title = title, url = urlStr, isVolume = isVolume, isVip = isVip)
    BookHelp.contents[bookUrl + "#" + index] = content
    return c
}

private fun addChapters(bookUrl: String, vararg chapters: BookChapter) {
    appDb.bookChapterDao.chapters[bookUrl] = chapters.toMutableList()
    appDb.bookChapterDao.chapterCounts[bookUrl] = chapters.size
}

private fun startIntent(
    bookUrl: String?,
    path: String? = "/export",
    type: String? = "txt",
    epubSize: Int = 1,
    epubScope: String? = null,
): Intent {
    val intent = Intent(IntentAction.start)
    if (bookUrl != null) intent.putExtra("bookUrl", bookUrl)
    if (path != null) intent.putExtra("exportPath", path)
    if (type != null) intent.putExtra("exportType", type)
    intent.putExtra("epubSize", epubSize)
    if (epubScope != null) intent.putExtra("epubScope", epubScope)
    return intent
}

private fun mapStr(m: Map<String, *>): String =
    m.entries.joinToString(",", "[", "]") { it.key + "=" + it.value }

object Main {
    private val scenarios = LinkedHashMap<String, MutableList<String>>()

    private fun rec(scenario: String, s: String) {
        scenarios.getOrPut(scenario) { mutableListOf() }.add(s)
    }

    private fun flush(s: String) {
        for (e in Probe.events) rec(s, e)
        Probe.events.clear()
    }

    private fun dumpState(s: String) {
        rec(s, "state.progress=" + mapStr(ExportBookService.exportProgress))
        rec(s, "state.msg=" + mapStr(ExportBookService.exportMsg))
    }

    private fun dumpFs(s: String, root: String) {
        for (line in StubFs.dump(root)) rec(s, "fs:" + line)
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

    private fun s01() {
        val s = "s01_queue_txt_basic"
        resetAll()
        val env = Env()
        val service = register(env)
        flush(s)
        mkBook("b1", "书一", "作者：张三", origin = "srcA", originName = "源A", kind = "玄幻",
            intro = "<b>简介</b>", remark = "备注A", group = 3, totalChapterNum = 2)
        val c0 = defChapter("b1", 0, "第一章 <b>标题</b>", urlStr = "http://x/1", isVip = true, content = "正文<b>一</b>")
        val c1 = defChapter("b1", 1, "第二章", urlStr = "http://x/2", isVolume = true, content = null)
        addChapters("b1", c0, c1)
        StubFs.addFile("/export/书一 作者：张三.txt", "OLD")
        val rc = service.onStartCommand(startIntent("b1"), 0, 1)
        rec(s, "onStartCommand=" + rc)
        flush(s)
        dumpState(s)
        dumpFs(s, "/export")
    }

    private fun s02() {
        val s = "s02_multi_book_fifo_and_finish"
        resetAll()
        val env = Env()
        env.exportGateway.currentSettings = defaultSettings().apply {
            exportNoChapterName = true
            bookExportFileName = "{name}|{author}|{source}|{remark}|{group}|{unknown}|tail"
        }
        val service = register(env)
        flush(s)
        mkBook("b21", "书二", "作者：李四", origin = "srcB", originName = "源B", remark = "提示B", group = 7, totalChapterNum = 1)
        val a0 = defChapter("b21", 0, "第二章 标题", content = "甲乙", isVip = true)
        addChapters("b21", a0)
        mkBook("b22", "书三", "作者：李四", origin = "srcC", originName = "源C", remark = null, group = 0, totalChapterNum = 2)
        val b0 = defChapter("b22", 0, "空章", content = null)
        val b1 = defChapter("b22", 1, "终章", content = "尾")
        addChapters("b22", b0, b1)
        val rc1 = service.onStartCommand(startIntent("b21"), 0, 1)
        rec(s, "rc1=" + rc1)
        flush(s)
        dumpState(s)
        dumpFs(s, "/export")
        val rc2 = service.onStartCommand(startIntent("b22"), 0, 1)
        rec(s, "rc2=" + rc2)
        flush(s)
        dumpState(s)
        dumpFs(s, "/export")
    }

    private fun s03() {
        val s = "s03_translation_txt"
        resetAll()
        val env = Env()
        env.translationSettings.currentSettings = TranslationSettings("zh")
        env.translationCache.existsMap["b3#0@zh"] = false
        env.translationCache.existsMap["b3#1@zh"] = true
        env.translationCache.existsMap["b3#2@zh"] = false
        env.translationCache.translationMap["b3#0@zh"] = "译文零"
        env.translationCache.translationMap["b3#1@zh"] = "译文一"
        env.translationCache.translationMap["b3#2@zh"] = null
        val service = register(env)
        flush(s)
        mkBook("b3", "译书", "作者：王五", origin = "srcC", originName = "源D", totalChapterNum = 3)
        val c0 = defChapter("b3", 0, "甲", content = "原文0")
        val c1 = defChapter("b3", 1, "乙", content = "原文1")
        val c2 = defChapter("b3", 2, "丙", content = "原文2")
        addChapters("b3", c0, c1, c2)
        val rc = service.onStartCommand(startIntent("b3"), 0, 1)
        rec(s, "rc=" + rc)
        flush(s)
        dumpState(s)
        dumpFs(s, "/export")
    }

    private fun s04() {
        val s = "s04_epub_basic"
        resetAll()
        val env = Env()
        val service = register(env)
        flush(s)
        mkBook("b4", "电子书", "作者：赵六", origin = "srcD", originName = "源E", kind = "武侠",
            intro = "简介D", wordCount = "12", coverUrl = "http://cover/x.jpg", totalChapterNum = 2)
        val c0 = defChapter("b4", 0, "卷一\uD83D\uDD12", isVolume = true, content = null)
        val c1 = defChapter("b4", 1, "第一回", urlStr = "http://site/book/ch1", isVip = true,
            content = "有图<img src=\"img/a.png\">和<img src=\"img/a.png\">")
        addChapters("b4", c0, c1)
        BookHelp.imageExists.add("b4|http://site/book/img/a.png")
        BookHelp.imageBytes["b4|http://site/book/img/a.png"] = "IMGP"
        val rc = service.onStartCommand(startIntent("b4", "/export", "epub"), 0, 1)
        rec(s, "rc=" + rc)
        flush(s)
        dumpState(s)
        dumpFs(s, "/export")
    }

    private fun s05() {
        val s = "s05_epub_assets_external_and_cover_fail"
        resetAll()
        val env = Env()
        val service = register(env)
        flush(s)
        ProbeCover.fail = true
        mkBook("b5", "外部", "作者：甲", origin = "srcF", originName = "源F", kind = "科幻",
            intro = "简介E", wordCount = "9", remark = "备注E", group = 2, totalChapterNum = 1)
        val c0 = defChapter("b5", 0, "唯一章", content = "正文五")
        addChapters("b5", c0)
        StubFs.addFile("/export/Asset/Text/chapter.html", "TPL {{body}}")
        StubFs.addFile("/export/Asset/Text/zzz.html", "<zzz>")
        StubFs.addFile("/export/Asset/Text/aaa.xhtml", "<aaa>")
        StubFs.addFile("/export/Asset/Text/note.txt", "note")
        StubFs.addFile("/export/Asset/Text/sub/skip.html", "SKIP")
        StubFs.addFile("/export/Asset/Covers/c.jpg", "JPG")
        StubFs.addFile("/export/Asset/root.bin", "ROOT")
        val rc = service.onStartCommand(startIntent("b5", "/export", "epub"), 0, 1)
        rec(s, "rc=" + rc)
        flush(s)
        dumpState(s)
        dumpFs(s, "/export")
    }

    private fun s06() {
        val s = "s06_custom_exporter_scope_split"
        resetAll()
        val env = Env()
        env.exportGateway.currentSettings = defaultSettings().apply {
            episodeExportFileName = "epubIndex"
            exportToWebDav = true
            bookExportFileName = null
        }
        val service = register(env)
        flush(s)
        EpubHarness.currentBookUrl = "b6"
        mkBook("b6", "分割", "作者：乙", origin = "srcG", originName = "源G", totalChapterNum = 6)
        val cs = (0..5).map { i -> defChapter("b6", i, "第" + i + "章", content = "C" + i) }
        addChapters("b6", *cs.toTypedArray())
        val rc = service.onStartCommand(startIntent("b6", "/export", "epub", 2, "2-4,6,7,9-7,1"), 0, 1)
        rec(s, "rc=" + rc)
        flush(s)
        dumpState(s)
        dumpFs(s, "/export")
    }

    private fun s07() {
        val s = "s07_failure_and_rollback"
        resetAll()
        val env = Env()
        val service = register(env)
        flush(s)
        mkBook("b7", "坏书", "作者：丙", origin = "srcH", originName = "源H", totalChapterNum = 1)
        addChapters("b7", defChapter("b7", 0, "章七", content = "七"))
        StubFs.failOpen.add("/export/坏书 作者：丙.txt")
        mkBook("b8", "本地书", "作者：丁", origin = "loc_book", originName = "本地.txt",
            type = BookType.local, totalChapterNum = 1, latestChapterTime = 10L)
        addChapters("b8", defChapter("b8", 0, "旧章", content = "旧正文"))
        LocalBook.lastModified["b8"] = 20L
        val refreshed = ArrayList<BookChapter>()
        val c8 = BookChapter(bookUrl = "b8", index = 0, title = "新章")
        refreshed.add(c8)
        LocalBook.chapterLists["b8"] = refreshed
        BookHelp.contents["b8#0"] = "新章正文"
        mkBook("b9", "本地二", "作者：丁", origin = "loc_book", originName = "本地2.txt",
            type = BookType.local, totalChapterNum = 1, latestChapterTime = 10L)
        addChapters("b9", defChapter("b9", 0, "原章", content = "原正文"))
        LocalBook.lastModified["b9"] = 20L
        LocalBook.failChapterList.add("b9")

        val rc1 = service.onStartCommand(startIntent("missing"), 0, 1)
        rec(s, "rc1=" + rc1)
        flush(s)
        dumpState(s)
        val rc2 = service.onStartCommand(startIntent("b7"), 0, 1)
        rec(s, "rc2=" + rc2)
        flush(s)
        dumpState(s)
        val rc3 = service.onStartCommand(startIntent("b8"), 0, 1)
        rec(s, "rc3=" + rc3)
        flush(s)
        dumpState(s)
        val rc4 = service.onStartCommand(startIntent("b9"), 0, 1)
        rec(s, "rc4=" + rc4)
        flush(s)
        dumpState(s)
        dumpFs(s, "/export")
    }

    private fun s08() {
        val s = "s08_filename_matrix"
        resetAll()
        val env = Env()
        register(env)
        val b = mkBook("bf", "书名", "作者：作者名", origin = "o", originName = "源名", remark = "备注名", group = 5)
        val bNull = mkBook("bn", "空备注", "作者：某", origin = "o2", originName = "源二", remark = null, group = 0)
        val cases: List<Pair<String, String?>> = listOf(
            "默认(null)" to null,
            "默认(空)" to "",
            "默认(空白)" to "   ",
            "{name}" to "{name}",
            "{NAME}{Author}" to "{NAME}{Author}",
            "{author}" to "{author}",
            "{group}" to "{group}",
            "{source}" to "{source}",
            "{remark}" to "{remark}",
            "{unknown}" to "{unknown}",
            "{name}-{author}" to "{name}-{author}",
            "固定" to "固定",
            "{name}{name}" to "{name}{name}",
            "{name}{}x" to "{name}{}x",
            "未闭合" to "{name",
            "尾括号" to "name}",
            "混合" to "a{name}b{source}c",
        )
        for ((label, tpl) in cases) {
            rec(s, label + "=" + b.getExportFileName("txt", tpl))
        }
        rec(s, "epub后缀=" + b.getExportFileName("epub", "{name}"))
        rec(s, "空备注=" + bNull.getExportFileName("txt", "{remark}|{source}"))
        val epCases: List<Pair<String, String?>> = listOf(
            "blank" to "",
            "null" to null,
            "name" to "name",
            "author" to "author",
            "name+author" to "name+author",
            "idx" to "epubIndex",
            "throw" to "throw",
            "other" to "a/b:c",
        )
        for ((label, js) in epCases) {
            rec(s, "ep:" + label + "=" + b.getExportFileName("epub", 2, js))
        }
        flush(s)
        dumpState(s)
    }

    private fun s09() {
        val s = "s09_manga_export"
        resetAll()
        val env = Env()
        env.exportGateway.currentSettings = defaultSettings().apply {
            mangaExportFormat = MangaExportFormat("cbz")
            bookExportFileName = "{name}-{author}"
        }
        val service = register(env)
        flush(s)
        mkBook("b10", "漫画", "作者：丁", origin = "srcM", originName = "源M",
            type = BookType.image or BookType.local, totalChapterNum = 4, latestChapterTime = 10L)
        LocalBook.lastModified["b10"] = 20L
        val rc = service.onStartCommand(startIntent("b10", "/export", "txt"), 0, 1)
        rec(s, "rc=" + rc)
        flush(s)
        dumpState(s)
        dumpFs(s, "/export")
    }

    private fun s10() {
        val s = "s10_txt_picture_and_webdav"
        resetAll()
        val env = Env()
        env.exportGateway.currentSettings = defaultSettings().apply {
            exportPictureFile = true
            exportToWebDav = true
            bookExportFileName = null
        }
        val service = register(env)
        flush(s)
        mkBook("b11", "图文书", "作者：戊", origin = "srcP", originName = "源P", totalChapterNum = 1)
        val content = "行1<img src=\"p1.jpg\"><img src=\"p1.jpg\">行2\n无图<img src=\"p2.png\">"
        val c0 = defChapter("b11", 0, "图章", urlStr = "http://img.site/a/b/ch0", content = content)
        addChapters("b11", c0)
        BookHelp.imageExists.add("b11|http://img.site/a/b/p1.jpg")
        BookHelp.imageBytes["b11|http://img.site/a/b/p1.jpg"] = "P1DATA"
        val rc = service.onStartCommand(startIntent("b11"), 0, 1)
        rec(s, "rc=" + rc)
        flush(s)
        dumpState(s)
        dumpFs(s, "/export")
    }

    private fun s11() {
        val s = "s11_epub_translated"
        resetAll()
        val env = Env()
        env.translationSettings.currentSettings = TranslationSettings("zh")
        env.translationCache.existsMap["b12#0@zh"] = true
        env.translationCache.existsMap["b12#1@zh"] = false
        env.translationCache.translationMap["b12#0@zh"] = "译文甲"
        env.translationCache.translationMap["b12#1@zh"] = null
        val service = register(env)
        flush(s)
        mkBook("b12", "译电子", "作者：己", origin = "srcT", originName = "源T", intro = "简介T",
            coverUrl = "http://cover/y.jpg", totalChapterNum = 2)
        val c0 = defChapter("b12", 0, "甲章", content = "原文甲")
        val c1 = defChapter("b12", 1, "乙章", content = null)
        addChapters("b12", c0, c1)
        val rc = service.onStartCommand(startIntent("b12", "/export", "epub"), 0, 1)
        rec(s, "rc=" + rc)
        flush(s)
        dumpState(s)
        dumpFs(s, "/export")
    }

    @JvmStatic
    fun main(args: Array<String>) {
        s01()
        s02()
        s03()
        s04()
        s05()
        s06()
        s07()
        s08()
        s09()
        s10()
        s11()
        println(render())
    }
}