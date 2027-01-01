package m5case

import io.legado.app.constant.AppLog
import io.legado.app.data.entities.Book
import io.legado.app.data.entities.BookChapter
import io.legado.app.data.entities.BookSource
import io.legado.app.domain.gateway.OtherSettings
import io.legado.app.domain.gateway.OtherSettingsGateway
import io.legado.app.exception.ConcurrentException
import io.legado.app.help.book.BookHelp
import io.legado.app.help.book.BookUpdateTracker
import io.legado.app.help.config.BubbleSettings
import io.legado.app.help.coroutine.FakeScheduler
import io.legado.app.lib.webdav.Authorization
import io.legado.app.lib.webdav.WebDavFile
import io.legado.app.lib.webdav.WebDavStubState
import io.legado.app.model.CacheBookModel
import io.legado.app.model.ParagraphBubbleSource
import io.legado.app.model.ReadBook
import io.legado.app.model.cache.CacheDownloadRequest
import io.legado.app.model.cache.CacheDownloadSource
import io.legado.app.model.cache.CacheDownloadStateStore
import io.legado.app.model.cache.CacheDownloadState
import io.legado.app.model.cache.ChapterSelection
import io.legado.app.model.cache.CacheDownloadRepository
import io.legado.app.model.cache.FakePlan
import io.legado.app.model.cache.FakeRepoState
import io.legado.app.model.localBook.LocalBook
import io.legado.app.model.remote.RemoteBook
import io.legado.app.model.remote.RemoteBookManager
import io.legado.app.model.remote.RemoteBookWebDav
import io.legado.app.utils.NetworkUtils
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.sync.Semaphore
import org.koin.core.context.GlobalContext
import java.lang.reflect.Modifier
import java.util.Base64
import java.util.concurrent.ConcurrentHashMap

class TestHost : CacheBookModel.Host {
    override val stateStore: CacheDownloadStateStore = CacheDownloadStateStore()
    override val cacheBookMap: ConcurrentHashMap<String, CacheBookModel> = ConcurrentHashMap()
    val successCalls: MutableList<String> = mutableListOf()
    val queueEvents: MutableList<String> = mutableListOf()
    val removedEvents: MutableList<String> = mutableListOf()
    val explicitEvents: MutableList<String> = mutableListOf()
    val downloadingEvents: MutableList<String> = mutableListOf()
    val errorEvents: MutableList<String> = mutableListOf()
    val cachedChapters: MutableList<Int> = mutableListOf()
    override fun incrementSuccessCount(bookUrl: String, chapterIndex: Int): Int {
        successCalls.add(bookUrl + ":" + chapterIndex)
        return successCalls.size
    }
    override fun onTaskQueuesChanged(bookUrl: String) { queueEvents.add(bookUrl) }
    override fun onTaskRemoved(bookUrl: String, clearState: Boolean) { removedEvents.add(bookUrl + ":" + clearState) }
    override fun onExplicitBookQueued(bookUrl: String) { explicitEvents.add(bookUrl) }
    override fun emitDownloadingIndices(bookUrl: String, indices: Set<Int>) {
        downloadingEvents.add(indices.sorted().joinToString(","))
    }
    override fun emitDownloadError(bookUrl: String, indices: Set<Int>) {
        errorEvents.add(indices.sorted().joinToString(","))
    }
    override fun emitChapterCached(chapter: BookChapter) { cachedChapters.add(chapter.index) }
    override fun errorIndices(bookUrl: String): Set<Int> = stateStore.bookState(bookUrl)?.failedIndices ?: emptySet()
}

object Main {
    private val scenarios = LinkedHashMap<String, MutableList<String>>()
    private val scope: CoroutineScope = object : CoroutineScope {}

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

    private fun resetAll() {
        FakeScheduler.clear()
        FakeRepoState.reset()
        WebDavStubState.reset()
        LocalBook.reset()
        BookUpdateTracker.reset()
        AppLog.clear()
        ReadBook.reset()
        BookHelp.reset()
        BubbleSettings.forceSoftwareParagraphBubble = false
        NetworkUtils.available = true
        GlobalContext.registry[OtherSettingsGateway::class.java] = object : OtherSettingsGateway {
            override val currentSettings: OtherSettings = OtherSettings()
        }
    }

    private fun diagBrief(d: CacheBookModel.Diagnostics): String =
        "w=" + d.waitingChapterCount + "|r=" + d.runningChapterCount + "|t=" + d.trackedChapterTaskCount +
            "|loading=" + d.isLoading + "|retry=" + d.waitingRetry

    private fun countsBrief(model: CacheBookModel): String {
        val c = model.queueCounts()
        return c.first.toString() + "," + c.second.toString()
    }

    private fun bookStateBrief(host: TestHost, bookUrl: String): String {
        val s = host.stateStore.bookState(bookUrl) ?: return "null"
        return "waiting=" + s.waitingCount + "|running=" + s.runningIndices.sorted().joinToString(",") +
            "|paused=" + s.pausedIndices.sorted().joinToString(",") +
            "|failed=" + s.failedIndices.sorted().joinToString(",") +
            "|ok=" + s.successCount + "|msg=" + (s.failureMessage ?: "null") +
            "|progress=" + s.chapterProgress.size
    }

    private fun stateSummary(s: CacheDownloadState): String =
        "run=" + s.isRunning + "|w=" + s.totalWaiting + "|r=" + s.totalRunning + "|p=" + s.totalPaused +
            "|f=" + s.totalFailure + "|s=" + s.totalSuccess + "|books=" + s.books.size

    private fun specBrief(spec: ParagraphBubbleSource.Spec?): String {
        if (spec == null) return "null"
        return spec.displayText + "|" + spec.status + "|" + (spec.displayColor ?: "null")
    }

    private fun mkChapter(bookUrl: String, index: Int, title: String, isVolume: Boolean = false): BookChapter {
        val ch = BookChapter(index, title, isVolume, bookUrl)
        FakeRepoState.chapters[FakeRepoState.key(bookUrl, index)] = ch
        return ch
    }

    private fun newModel(host: TestHost, book: Book): CacheBookModel {
        return CacheBookModel(BookSource("source://s"), book, host)
    }

    private fun b64(text: String): String =
        Base64.getEncoder().encodeToString(text.toByteArray(Charsets.UTF_8))

    @JvmStatic
    fun main(args: Array<String>) {
        // ---------- s01 RemoteBook ----------
        resetAll()
        run {
            val dir = RemoteBook("folderA", "dav://root/folderA/", 0L, 1000L)
            rec("s01_remote_book", "dir=" + dir.filename + "|" + dir.path + "|" + dir.size + "|" +
                dir.lastModify + "|" + dir.contentType + "|" + dir.isOnBookShelf + "|" + dir.isDir)
            val file = RemoteBook("x.txt", "dav://root/x.txt", 10L, 20L, "txt", true)
            rec("s01_remote_book", "file=" + file.filename + "|" + file.contentType + "|" + file.isOnBookShelf + "|" + file.isDir)
            val dirFile = WebDavFile("sub", "dav://root/sub/", 0L, 500L, true)
            val fromDir = RemoteBook(dirFile)
            rec("s01_remote_book", "fromDir=" + fromDir.filename + "|" + fromDir.contentType + "|" + fromDir.isOnBookShelf + "|" + fromDir.isDir)
            LocalBook.onShelf.add("a.epub")
            LocalBook.onShelf.add("b.epub")
            val fromFile = RemoteBook(WebDavFile("a.epub", "dav://root/a.epub", 123L, 999L, false))
            rec("s01_remote_book", "fromFile=" + fromFile.filename + "|" + fromFile.path + "|" + fromFile.size + "|" +
                fromFile.lastModify + "|" + fromFile.contentType + "|" + fromFile.isOnBookShelf + "|" + fromFile.isDir)
            val noDot = RemoteBook(WebDavFile("README", "dav://root/README", 70L, 800L, false))
            rec("s01_remote_book", "noDot=" + noDot.contentType + "|" + noDot.isOnBookShelf)
            val multiDot = RemoteBook(WebDavFile("b.tar.gz", "dav://root/b.tar.gz", 5L, 6L, false))
            rec("s01_remote_book", "multiDot=" + multiDot.contentType)
        }

        // ---------- s02 RemoteBookManager 方法形状 ----------
        run {
            val methods = RemoteBookManager::class.java.declaredMethods
                .filter { Modifier.isAbstract(it.modifiers) }
                .map {
                    val params = if (it.parameterTypes.lastOrNull()?.name == "kotlin.coroutines.Continuation") it.parameterCount - 1 else it.parameterCount
                    it.name + "|" + params
                }
                .sorted()
            for (m in methods) rec("s02_remote_manager_shape", m)
        }

        // ---------- s03 RemoteBookWebDav 列目录 ----------
        resetAll()
        run {
            val files = listOf(
                WebDavFile("sub", "dav://root/books/sub/", 0L, 100L, true),
                WebDavFile("a.txt", "dav://root/books/a.txt", 10L, 200L, false),
                WebDavFile("b.epub", "dav://root/books/b.epub", 20L, 300L, false),
                WebDavFile("c.azw3", "dav://root/books/c.azw3", 30L, 400L, false),
                WebDavFile("d.zip", "dav://root/books/d.zip", 40L, 500L, false),
                WebDavFile("e.cbz", "dav://root/books/e.cbz", 50L, 600L, false),
                WebDavFile("f.jpg", "dav://root/books/f.jpg", 60L, 700L, false),
                WebDavFile("noext", "dav://root/books/noext", 70L, 800L, false),
            )
            WebDavStubState.listFilesByPath["dav://root/books/"] = files
            LocalBook.onShelf.add("a.txt")
            LocalBook.onShelf.add("b.epub")
            NetworkUtils.available = true
            val manager = RemoteBookWebDav("dav://root/", Authorization("u", "p"))
            rec("s03_webdav_list", "makeAsDir=" + WebDavStubState.makeAsDirCalls.joinToString(","))
            val books = runBlocking { manager.getRemoteBookList("dav://root/books/") }
            rec("s03_webdav_list", "count=" + books.size)
            for (b in books) {
                rec("s03_webdav_list", "item=" + b.filename + "|" + b.contentType + "|" + b.isDir + "|" + b.isOnBookShelf)
            }
            NetworkUtils.available = false
            val err = runCatching { runBlocking { manager.getRemoteBookList("dav://root/books/") } }.exceptionOrNull()
            rec("s03_webdav_list", "networkErr=" + (err?.message ?: "none"))
        }

        // ---------- s04 RemoteBookWebDav 取单书 ----------
        resetAll()
        run {
            val path = "dav://root/books/b.epub"
            WebDavStubState.fileByPath[path] = WebDavFile("b.epub", path, 20L, 300L, false)
            LocalBook.onShelf.add("b.epub")
            val manager = RemoteBookWebDav("dav://root/", Authorization("u", "p"))
            val book = runBlocking { manager.getRemoteBook(path) }
            rec("s04_webdav_get_book", "found=" + (if (book == null) "null" else
                book.filename + "|" + book.path + "|" + book.contentType + "|" + book.isOnBookShelf))
            val missing = runBlocking { manager.getRemoteBook("dav://root/books/missing.epub") }
            rec("s04_webdav_get_book", "missing=" + (missing?.filename ?: "null"))
            NetworkUtils.available = false
            val err = runCatching { runBlocking { manager.getRemoteBook(path) } }.exceptionOrNull()
            rec("s04_webdav_get_book", "networkErr=" + (err?.message ?: "none"))
        }

        // ---------- s05 RemoteBookWebDav 下载 ----------
        resetAll()
        run {
            val path = "dav://root/books/a.txt"
            WebDavStubState.downloadBytesByPath[path] = "HELLO".toByteArray()
            val manager = RemoteBookWebDav("dav://root/", Authorization("u", "p"))
            val rb = RemoteBook("a.txt", path, 5L, 1L, "txt", false)
            NetworkUtils.available = false
            val err1 = runCatching { runBlocking { manager.downloadRemoteBook(rb) } }.exceptionOrNull()
            rec("s05_webdav_download", "noTree=" + (err1?.message ?: "none") + "|saved=" + LocalBook.savedFiles.size)
            GlobalContext.registry[OtherSettingsGateway::class.java] = object : OtherSettingsGateway {
                override val currentSettings: OtherSettings = OtherSettings("content://tree")
            }
            val err2 = runCatching { runBlocking { manager.downloadRemoteBook(rb) } }.exceptionOrNull()
            rec("s05_webdav_download", "noNet=" + (err2?.message ?: "none"))
            NetworkUtils.available = true
            val uri = runBlocking { manager.downloadRemoteBook(rb) }
            rec("s05_webdav_download", "uri=" + uri)
            rec("s05_webdav_download", "saved=" + LocalBook.savedFiles.joinToString(";"))
        }

        // ---------- s06 RemoteBookWebDav 上传 ----------
        resetAll()
        run {
            WebDavStubState.contentBytesByUri["content://local/book.epub"] = "CON".toByteArray()
            val manager = RemoteBookWebDav("dav://root/books/", Authorization("u", "p"), 42L)
            val book = Book(bookUrl = "content://local/book.epub", name = "n", originName = "book.epub", origin = "old")
            runBlocking { manager.upload(book) }
            rec("s06_webdav_upload", "contentUpload=" + WebDavStubState.uploadContent.joinToString(";"))
            rec("s06_webdav_upload", "contentOrigin=" + book.origin)
            rec("s06_webdav_upload", "contentUpdates=" + BookUpdateTracker.calls + "|" + BookUpdateTracker.lastOrigin)
            val manager2 = RemoteBookWebDav("dav://root/books/", Authorization("u", "p"), null)
            val book2 = Book(bookUrl = "file:///storage/books/b.epub", name = "n2", originName = "b.epub", origin = "old2")
            runBlocking { manager2.upload(book2) }
            rec("s06_webdav_upload", "fileUploads=" + WebDavStubState.uploadFiles.joinToString(";"))
            rec("s06_webdav_upload", "fileOrigin=" + book2.origin)
            rec("s06_webdav_upload", "fileUpdates=" + BookUpdateTracker.calls + "|" + BookUpdateTracker.lastOrigin)
            NetworkUtils.available = false
            val err = runCatching { runBlocking { manager.upload(book2) } }.exceptionOrNull()
            rec("s06_webdav_upload", "netErr=" + (err?.message ?: "none"))
        }

        // ---------- s07 RemoteBookWebDav 删除 ----------
        resetAll()
        run {
            val manager = RemoteBookWebDav("dav://root/books/", Authorization("u", "p"))
            runBlocking { manager.delete("dav://root/books/a.txt") }
            rec("s07_webdav_delete", "deleted=" + WebDavStubState.deleteCalls.joinToString(";"))
            NetworkUtils.available = false
            val err = runCatching { runBlocking { manager.delete("dav://root/books/a.txt") } }.exceptionOrNull()
            rec("s07_webdav_delete", "netErr=" + (err?.message ?: "none"))
        }

        // ---------- s08 ParagraphBubbleSource 原生气泡 ----------
        resetAll()
        run {
            rec("s08_paragraph_native", "p1=" + specBrief(ParagraphBubbleSource.parse("dp:12")))
            rec("s08_paragraph_native", "p2=" + specBrief(ParagraphBubbleSource.parse("""dp:3,{"displayText":"标题","status":"emphasis","displayColor":"#ff0000"}""")))
            rec("s08_paragraph_native", "p3=" + specBrief(ParagraphBubbleSource.parse("""dp:5,{"num":"7","count":"8","text":"9","label":"10"}""")))
            rec("s08_paragraph_native", "p4=" + specBrief(ParagraphBubbleSource.parse("""dp:5,{"count":"8","text":"9"}""")))
            rec("s08_paragraph_native", "p5=" + specBrief(ParagraphBubbleSource.parse("""dp:5,{"text":"9","label":"10"}""")))
            rec("s08_paragraph_native", "p6=" + specBrief(ParagraphBubbleSource.parse("""dp:5,{"label":"10"}""")))
            rec("s08_paragraph_native", "p7=" + specBrief(ParagraphBubbleSource.parse("""dp:4,{"color":"#123"}""")))
            rec("s08_paragraph_native", "p8=" + specBrief(ParagraphBubbleSource.parse("""dp:6,{"displayText":"","num":"2"}""")))
            rec("s08_paragraph_native", "p9=" + specBrief(ParagraphBubbleSource.parse("   ")))
            rec("s08_paragraph_native", "p10=" + specBrief(ParagraphBubbleSource.parse("dp:")))
            rec("s08_paragraph_native", "p11=" + specBrief(ParagraphBubbleSource.parse("DP:8")))
            rec("s08_paragraph_native", "c1=" + ParagraphBubbleSource.isParagraphComment("dp:12"))
            rec("s08_paragraph_native", "c2=" + ParagraphBubbleSource.isParagraphComment("""dp:3,{"type":"cmt"}"""))
            rec("s08_paragraph_native", "c3=" + ParagraphBubbleSource.isParagraphComment("""https://x/y.jpg,{"click":"showCmt(1)"}"""))
            rec("s08_paragraph_native", "c4=" + ParagraphBubbleSource.isParagraphComment("""https://x/y.jpg,{"pclick":"showComment(1)"}"""))
            rec("s08_paragraph_native", "c5=" + ParagraphBubbleSource.isParagraphComment("""https://x/y.jpg,{"click":"paragraph"}"""))
            rec("s08_paragraph_native", "c6=" + ParagraphBubbleSource.isParagraphComment("https://x/y.jpg"))
            rec("s08_paragraph_native", "c7=" + ParagraphBubbleSource.isParagraphComment("""https://x/y.jpg,{"type":"review"}"""))
            rec("s08_paragraph_native", "c8=" + ParagraphBubbleSource.isParagraphComment("""https://x/y.jpg,{"type":"nope"}"""))
        }

        // ---------- s09 ParagraphBubbleSource bubble:// 方案 ----------
        resetAll()
        run {
            rec("s09_paragraph_scheme", "s1=" + specBrief(ParagraphBubbleSource.parse("bubble://paragraph?displayText=%E7%AC%AC%201&status=emphasis&displayColor=%23abc")))
            rec("s09_paragraph_scheme", "s2=" + specBrief(ParagraphBubbleSource.parse("bubble://paragraph?num=3")))
            rec("s09_paragraph_scheme", "s3=" + specBrief(ParagraphBubbleSource.parse("bubble://paragraph?displayText=&num=4")))
            rec("s09_paragraph_scheme", "s4=" + specBrief(ParagraphBubbleSource.parse("bubble://paragraph?color=%23123")))
            rec("s09_paragraph_scheme", "s5=" + specBrief(ParagraphBubbleSource.parse("bubble://paragraph?DisplayText=Hi&STATUS=warn")))
            rec("s09_paragraph_scheme", "s6=" + specBrief(ParagraphBubbleSource.parse("bubble://paragraph?displayText=a+b")))
            rec("s09_paragraph_scheme", "s7=" + specBrief(ParagraphBubbleSource.parse("bubble://paragraph")))
            rec("s09_paragraph_scheme", "s8=" + specBrief(ParagraphBubbleSource.parse("bubble://paragraph?displayText=")))
            rec("s09_paragraph_scheme", "c1=" + ParagraphBubbleSource.isParagraphComment("bubble://paragraph"))
            rec("s09_paragraph_scheme", "c2=" + ParagraphBubbleSource.isParagraphComment("bubble://paragraph?x=1"))
        }

        // ---------- s10 ParagraphBubbleSource 强制软件气泡 ----------
        resetAll()
        run {
            BubbleSettings.forceSoftwareParagraphBubble = true
            val svgSrc = "data:image/svg+xml;base64," + b64("<svg><text>3</text></svg>") + """,{"style":"TEXT","type":"cmt"}""".trimStart()
            rec("s10_paragraph_forced", "svgBase64=" + specBrief(ParagraphBubbleSource.parse(svgSrc)))
            val plainSrc = """data:image/svg+xml,%3Csvg%3E%3Ctext%3E9%3C%2Ftext%3E%3C%2Fsvg%3E,{"style":"TEXT","type":"comment"}"""
            rec("s10_paragraph_forced", "svgPlain=" + specBrief(ParagraphBubbleSource.parse(plainSrc)))
            rec("s10_paragraph_forced", "textParam=" + specBrief(ParagraphBubbleSource.parse("""https://img/x.png?displayText=7,{"style":"TEXT","pclick":"showComment(1)"}""")))
            rec("s10_paragraph_forced", "colorParam=" + specBrief(ParagraphBubbleSource.parse("""https://img/x.png?displayText=Lo&color=%23f00,{"style":"TEXT","click":"showCmt(1)"}""")))
            rec("s10_paragraph_forced", "styleRow=" + specBrief(ParagraphBubbleSource.parse("""https://img/x.png,{"style":"ROW","type":"cmt","displayText":"X"}""")))
            rec("s10_paragraph_forced", "noText=" + specBrief(ParagraphBubbleSource.parse("""https://img/x.png,{"style":"TEXT","type":"foo","click":"bar"}""")))
            rec("s10_paragraph_forced", "commentSvg=" + ParagraphBubbleSource.isParagraphComment(svgSrc))
            BubbleSettings.forceSoftwareParagraphBubble = false
            rec("s10_paragraph_forced", "forceOff=" + specBrief(ParagraphBubbleSource.parse(svgSrc)))
        }

        // ---------- s11 CacheBookModel 基础状态 ----------
        resetAll()
        run {
            val host = TestHost()
            val book = Book(bookUrl = "book://b1", name = "Book1")
            val model = newModel(host, book)
            rec("s11_cachebook_basic", "init=" + diagBrief(model.diagnostics()) + "|run=" + model.isRun() +
                "|stop=" + model.isStop() + "|queued=" + model.hasQueuedDownloads() +
                "|runnable=" + model.hasRunnableDownloads() + "|launchable=" + model.hasLaunchableChapters() +
                "|paused=" + model.isPaused() + "|pausedCount=" + model.pausedCount())
            model.addDownload(1, 3)
            rec("s11_cachebook_basic", "add=" + countsBrief(model) + "|explicit=" + host.explicitEvents.size +
                "|queueEvents=" + host.queueEvents.size + "|inMap=" + (host.cacheBookMap[book.bookUrl] === model))
            model.setLoading()
            rec("s11_cachebook_basic", "loading=" + diagBrief(model.diagnostics()) + "|run=" + model.isRun() +
                "|runnable=" + model.hasRunnableDownloads() + "|launchable=" + model.hasLaunchableChapters() +
                "|queueEvents=" + host.queueEvents.size)
            rec("s11_cachebook_basic", "flags=wait2:" + model.isWaiting(2) + "|down2:" + model.isDownloading(2) +
                "|pausedCount:" + model.pausedCount() + "|pausedIndices:" + model.pausedIndices().sorted().joinToString(","))
            model.addDownload(5)
            rec("s11_cachebook_basic", "addSingle=" + countsBrief(model))
            model.addRequest(CacheDownloadRequest(book.bookUrl, ChapterSelection.Single(7), CacheDownloadSource.Manual))
            rec("s11_cachebook_basic", "addManual=" + countsBrief(model) + "|explicit=" +
                host.explicitEvents.joinToString(",") + "|waiting7=" + model.isWaiting(7) +
                "|diag=" + diagBrief(model.diagnostics()))
            rec("s11_cachebook_basic", "remove2=" + model.removeDownload(2) + "|" + bookStateBrief(host, book.bookUrl))
            rec("s11_cachebook_basic", "remove99=" + model.removeDownload(99))
            model.stop()
            rec("s11_cachebook_basic", "stop=" + diagBrief(model.diagnostics()) + "|run=" + model.isRun() +
                "|stop=" + model.isStop() + "|queued=" + model.hasQueuedDownloads() +
                "|state=" + bookStateBrief(host, book.bookUrl) + "|removed=" + host.removedEvents.joinToString(","))
            rec("s11_cachebook_basic", "noops=pause:" + model.pause() + "|resume:" + model.resume() +
                "|pauseDl0:" + model.pauseDownload(0) + "|resumeDl0:" + model.resumeDownload(0) +
                "|remove0:" + model.removeDownload(0))
            rec("s11_cachebook_basic", "events=queue:" + host.queueEvents.size + "|lastDownloading=" +
                (host.downloadingEvents.lastOrNull() ?: "none") + "|errors=" + host.errorEvents.joinToString(";"))
        }

        // ---------- s12 CacheBookModel 下载成功 ----------
        resetAll()
        run {
            val host = TestHost()
            val book = Book(bookUrl = "book://b1", name = "Book1")
            val model = newModel(host, book)
            mkChapter(book.bookUrl, 0, "T0")
            mkChapter(book.bookUrl, 1, "T1")
            FakeRepoState.enqueue(FakeRepoState.cacheContentPlans, 0, FakePlan.Success("C0"))
            FakeRepoState.enqueue(FakeRepoState.cacheContentPlans, 1, FakePlan.Success("C1"))
            FakeRepoState.calls.clear()
            model.addDownload(0, 1)
            model.download(scope, Dispatchers.IO)
            FakeScheduler.drain()
            rec("s12_cachebook_success", "after1=" + bookStateBrief(host, book.bookUrl) + "|counts=" + countsBrief(model) +
                "|diag=" + diagBrief(model.diagnostics()) + "|hostOk=" + host.successCalls.joinToString(",") +
                "|cached=" + host.cachedChapters.joinToString(",") + "|removed=" + host.removedEvents.joinToString(","))
            model.download(scope, Dispatchers.IO)
            FakeScheduler.drain()
            rec("s12_cachebook_success", "after2=" + bookStateBrief(host, book.bookUrl) + "|counts=" + countsBrief(model) +
                "|diag=" + diagBrief(model.diagnostics()) + "|hostOk=" + host.successCalls.joinToString(",") +
                "|cached=" + host.cachedChapters.joinToString(",") + "|removed=" + host.removedEvents.joinToString(","))
            rec("s12_cachebook_success", "final=run:" + model.isRun() + "|stop:" + model.isStop() +
                "|state=" + stateSummary(host.stateStore.state) + "|calls=" + FakeRepoState.calls.joinToString(","))
        }

        // ---------- s13 CacheBookModel 跳过路径 ----------
        run {
            resetAll()
            val host = TestHost()
            val book = Book(bookUrl = "book://b2", name = "Book2")
            val model = newModel(host, book)
            model.addDownload(0)
            model.download(scope, Dispatchers.IO)
            FakeScheduler.drain()
            rec("s13_cachebook_skips", "missing=" + diagBrief(model.diagnostics()) + "|" + bookStateBrief(host, book.bookUrl) +
                "|removed=" + host.removedEvents.joinToString(",") + "|cached=" + host.cachedChapters.joinToString(",") +
                "|ok=" + host.successCalls.size + "|calls=" + FakeRepoState.calls.joinToString(","))

            resetAll()
            val hostV = TestHost()
            val bookV = Book(bookUrl = "book://b3", name = "Book3")
            val modelV = newModel(hostV, bookV)
            mkChapter(bookV.bookUrl, 0, "V", true)
            modelV.addDownload(0)
            modelV.download(scope, Dispatchers.IO)
            FakeScheduler.drain()
            rec("s13_cachebook_skips", "volume=" + diagBrief(modelV.diagnostics()) + "|" + bookStateBrief(hostV, bookV.bookUrl) +
                "|cached=" + hostV.cachedChapters.joinToString(",") + "|calls=" + FakeRepoState.calls.joinToString(","))

            resetAll()
            val hostI = TestHost()
            val bookI = Book(bookUrl = "book://b4", name = "Book4")
            val modelI = newModel(hostI, bookI)
            mkChapter(bookI.bookUrl, 0, "I0")
            FakeRepoState.hasImage.add(FakeRepoState.key(bookI.bookUrl, 0))
            modelI.addDownload(0)
            modelI.download(scope, Dispatchers.IO)
            FakeScheduler.drain()
            rec("s13_cachebook_skips", "hasImage=" + bookStateBrief(hostI, bookI.bookUrl) +
                "|removed=" + hostI.removedEvents.joinToString(",") + "|calls=" + FakeRepoState.calls.joinToString(","))

            resetAll()
            val hostC = TestHost()
            val bookC = Book(bookUrl = "book://b5", name = "Book5")
            val modelC = newModel(hostC, bookC)
            mkChapter(bookC.bookUrl, 0, "C0")
            FakeRepoState.hasContent.add(FakeRepoState.key(bookC.bookUrl, 0))
            BookHelp.contents[FakeRepoState.key(bookC.bookUrl, 0)] = "<img src=1><img src=2>"
            FakeRepoState.enqueue(FakeRepoState.imageTaskPlans, 0, FakePlan.Success(Unit))
            modelC.addDownload(0)
            modelC.download(scope, Dispatchers.IO)
            FakeScheduler.drain()
            rec("s13_cachebook_skips", "hasContent=" + bookStateBrief(hostC, bookC.bookUrl) +
                "|ok=" + hostC.successCalls.joinToString(",") + "|cached=" + hostC.cachedChapters.joinToString(",") +
                "|removed=" + hostC.removedEvents.joinToString(",") + "|calls=" + FakeRepoState.calls.joinToString(","))
        }

        // ---------- s14 CacheBookModel 失败重试 / 并发异常 ----------
        run {
            resetAll()
            val host = TestHost()
            val book = Book(bookUrl = "book://b6", name = "Book6")
            val model = newModel(host, book)
            mkChapter(book.bookUrl, 0, "T0")
            for (i in 1..3) {
                FakeRepoState.enqueue(FakeRepoState.cacheContentPlans, 0, FakePlan.Failure(IllegalStateException("boom")))
            }
            model.addDownload(0)
            for (i in 1..3) {
                model.download(scope, Dispatchers.IO)
                FakeScheduler.drain()
                rec("s14_cachebook_retry", "after" + i + "=" + bookStateBrief(host, book.bookUrl) +
                    "|diag=" + diagBrief(model.diagnostics()) + "|counts=" + countsBrief(model) +
                    "|calls=" + FakeRepoState.calls.size)
            }
            rec("s14_cachebook_retry", "logs=" + AppLog.logs.joinToString(";"))
            rec("s14_cachebook_retry", "removed=" + host.removedEvents.joinToString(","))

            resetAll()
            val hostC = TestHost()
            val bookC = Book(bookUrl = "book://b7", name = "Book7")
            val modelC = newModel(hostC, bookC)
            mkChapter(bookC.bookUrl, 0, "T0")
            FakeRepoState.enqueue(FakeRepoState.cacheContentPlans, 0, FakePlan.Failure(ConcurrentException("conc", 5L)))
            modelC.addDownload(0)
            modelC.download(scope, Dispatchers.IO)
            FakeScheduler.drain()
            rec("s14_cachebook_retry", "concurrent=" + bookStateBrief(hostC, bookC.bookUrl) +
                "|diag=" + diagBrief(modelC.diagnostics()) + "|calls=" + FakeRepoState.calls.size +
                "|logs=" + AppLog.logs.size)
        }

        // ---------- s15 CacheBookModel 整书暂停/恢复 + 单章暂停 ----------
        resetAll()
        run {
            val host = TestHost()
            val book = Book(bookUrl = "book://b8", name = "Book8")
            val model = newModel(host, book)
            mkChapter(book.bookUrl, 0, "T0")
            mkChapter(book.bookUrl, 1, "T1")
            mkChapter(book.bookUrl, 2, "T2")
            FakeRepoState.enqueue(FakeRepoState.cacheContentPlans, 0, FakePlan.Pending)
            model.addDownload(0, 2)
            model.download(scope, Dispatchers.IO)
            FakeScheduler.drain()
            rec("s15_cachebook_pause", "running=" + diagBrief(model.diagnostics()) + "|counts=" + countsBrief(model) +
                "|state=" + bookStateBrief(host, book.bookUrl))
            rec("s15_cachebook_pause", "pause=" + model.pause())
            FakeScheduler.drain()
            rec("s15_cachebook_pause", "paused=" + "paused:" + model.isPaused() +
                "|pausedIdx:" + model.pausedIndices().sorted().joinToString(",") +
                "|pausedCh1:" + model.isPaused(1) + "|pausedCount:" + model.pausedCount() +
                "|counts:" + countsBrief(model) + "|state:" + bookStateBrief(host, book.bookUrl) +
                "|diag:" + diagBrief(model.diagnostics()) + "|queued:" + model.hasQueuedDownloads() +
                "|runnable:" + model.hasRunnableDownloads() + "|launchable:" + model.hasLaunchableChapters())
            rec("s15_cachebook_pause", "resume=" + model.resume())
            rec("s15_cachebook_pause", "resumed=" + "paused:" + model.isPaused() +
                "|pausedIdx:" + model.pausedIndices().sorted().joinToString(",") +
                "|counts:" + countsBrief(model) + "|state:" + bookStateBrief(host, book.bookUrl) +
                "|launchable:" + model.hasLaunchableChapters())
            rec("s15_cachebook_pause", "pauseDl1=" + model.pauseDownload(1))
            rec("s15_cachebook_pause", "paused1=" + "pausedIdx:" + model.pausedIndices().sorted().joinToString(",") +
                "|pausedCh1:" + model.isPaused(1) + "|pausedCount:" + model.pausedCount() +
                "|counts:" + countsBrief(model) + "|state:" + bookStateBrief(host, book.bookUrl))
            rec("s15_cachebook_pause", "pauseDl9=" + model.pauseDownload(9))
            rec("s15_cachebook_pause", "resumeDl1=" + model.resumeDownload(1))
            rec("s15_cachebook_pause", "resumed1=" + "pausedIdx:" + model.pausedIndices().sorted().joinToString(",") +
                "|pausedCh1:" + model.isPaused(1) + "|pausedCount:" + model.pausedCount() +
                "|counts:" + countsBrief(model) + "|state:" + bookStateBrief(host, book.bookUrl))
            rec("s15_cachebook_pause", "resumeDl1Again=" + model.resumeDownload(1))
            rec("s15_cachebook_pause", "pauseDl2=" + model.pauseDownload(2))
            rec("s15_cachebook_pause", "removePaused2=" + model.removeDownload(2) + "|" + countsBrief(model) +
                "|" + bookStateBrief(host, book.bookUrl) + "|" + diagBrief(model.diagnostics()))
            model.stop()
            rec("s15_cachebook_pause", "stopped=" + "stop:" + model.isStop() + "|paused:" + model.isPaused() +
                "|counts:" + countsBrief(model) + "|state:" + bookStateBrief(host, book.bookUrl) +
                "|diag:" + diagBrief(model.diagnostics()))
        }

        // ---------- s16 CacheBookModel 阅读器下载 / downloadAwait ----------
        run {
            resetAll()
            val host = TestHost()
            val book = Book(bookUrl = "book://b9", name = "Book9")
            val model = newModel(host, book)
            val ch = mkChapter(book.bookUrl, 0, "T0")
            ReadBook.book = book
            FakeRepoState.hasImage.add(FakeRepoState.key(book.bookUrl, 0))
            FakeRepoState.enqueue(FakeRepoState.downloadTaskPlans, 0, FakePlan.Success("CONTENT9"))
            val started = model.download(scope, ch, Semaphore(2), true, true)
            FakeScheduler.drain()
            rec("s16_cachebook_reader", "dlStart=" + started + "|finish=" + ReadBook.finishCalls.joinToString(";") +
                "|downloaded=" + ReadBook.downloadedChapters.joinToString(",") +
                "|failed=" + (ReadBook.downloadFailChapters[0] ?: 0) +
                "|state=" + bookStateBrief(host, book.bookUrl) + "|hostOk=" + host.successCalls.joinToString(",") +
                "|cached=" + host.cachedChapters.joinToString(",") + "|diag=" + diagBrief(model.diagnostics()) +
                "|calls=" + FakeRepoState.calls.joinToString(","))

            resetAll()
            val hostA = TestHost()
            val bookA = Book(bookUrl = "book://b10", name = "Book10")
            val modelA = newModel(hostA, bookA)
            val chA = mkChapter(bookA.bookUrl, 0, "T0")
            FakeRepoState.hasImage.add(FakeRepoState.key(bookA.bookUrl, 0))
            FakeRepoState.enqueue(FakeRepoState.downloadAwaitPlans, 0, FakePlan.Success("AWAIT10"))
            val retA = runBlocking { modelA.downloadAwait(chA) }
            rec("s16_cachebook_reader", "awaitOk=" + esc(retA) + "|state=" + bookStateBrief(hostA, bookA.bookUrl) +
                "|downloaded=" + ReadBook.downloadedChapters.joinToString(",") + "|hostOk=" + hostA.successCalls.joinToString(",") +
                "|diag=" + diagBrief(modelA.diagnostics()) + "|calls=" + FakeRepoState.calls.joinToString(","))

            resetAll()
            val hostE = TestHost()
            val bookE = Book(bookUrl = "book://b11", name = "Book11")
            val modelE = newModel(hostE, bookE)
            val chE = mkChapter(bookE.bookUrl, 0, "T0")
            FakeRepoState.hasImage.add(FakeRepoState.key(bookE.bookUrl, 0))
            FakeRepoState.enqueue(FakeRepoState.downloadAwaitPlans, 0, FakePlan.Failure(IllegalStateException("awfail")))
            val retE = runBlocking { modelE.downloadAwait(chE) }
            rec("s16_cachebook_reader", "awaitErr=" + esc(retE) + "|state=" + bookStateBrief(hostE, bookE.bookUrl) +
                "|failedMap=" + (ReadBook.downloadFailChapters[0] ?: 0) + "|hostOk=" + hostE.successCalls.size +
                "|calls=" + FakeRepoState.calls.joinToString(","))

            resetAll()
            val hostX = TestHost()
            val bookX = Book(bookUrl = "book://b12", name = "Book12")
            val modelX = newModel(hostX, bookX)
            val chX = mkChapter(bookX.bookUrl, 0, "T0")
            FakeRepoState.hasImage.add(FakeRepoState.key(bookX.bookUrl, 0))
            FakeRepoState.enqueue(FakeRepoState.downloadAwaitPlans, 0, FakePlan.Failure(CancellationException("cancel")))
            val retX = runBlocking { modelX.downloadAwait(chX) }
            rec("s16_cachebook_reader", "awaitCancel=" + esc(retX) + "|state=" + bookStateBrief(hostX, bookX.bookUrl) +
                "|failedMap=" + (ReadBook.downloadFailChapters[0] ?: 0) + "|hostOk=" + hostX.successCalls.size +
                "|calls=" + FakeRepoState.calls.joinToString(","))

            resetAll()
            val hostF = TestHost()
            val bookF = Book(bookUrl = "book://b13", name = "Book13")
            val modelF = newModel(hostF, bookF)
            val chF = mkChapter(bookF.bookUrl, 0, "T0")
            ReadBook.book = bookF
            FakeRepoState.hasImage.add(FakeRepoState.key(bookF.bookUrl, 0))
            FakeRepoState.enqueue(FakeRepoState.downloadTaskPlans, 0, FakePlan.Failure(IllegalStateException("netfail")))
            val startedF = modelF.download(scope, chF, null, false, true)
            FakeScheduler.drain()
            rec("s16_cachebook_reader", "dlErr=" + startedF + "|finish=" + ReadBook.finishCalls.joinToString(";") +
                "|failedMap=" + (ReadBook.downloadFailChapters[0] ?: 0) +
                "|state=" + bookStateBrief(hostF, bookF.bookUrl) + "|hostOk=" + hostF.successCalls.size +
                "|diag=" + diagBrief(modelF.diagnostics()) + "|calls=" + FakeRepoState.calls.joinToString(","))
        }

        // ---------- s17 CacheBookModel pending read request ----------
        resetAll()
        run {
            val host = TestHost()
            val book = Book(bookUrl = "book://b14", name = "Book14")
            val model = newModel(host, book)
            val ch = mkChapter(book.bookUrl, 0, "T0")
            ReadBook.book = book
            FakeRepoState.hasImage.add(FakeRepoState.key(book.bookUrl, 0))
            FakeRepoState.enqueue(FakeRepoState.downloadTaskPlans, 0, FakePlan.Pending)
            val first = model.download(scope, ch, null, true, false)
            FakeScheduler.drain()
            val second = model.download(scope, ch, null, false, true)
            rec("s17_reader_pending", "first=" + first + "|second=" + second + "|callsAfterSecond=" +
                FakeRepoState.calls.joinToString(","))
            FakeRepoState.pendingDownloadTasks[0]!!.complete("RES")
            FakeScheduler.drain()
            rec("s17_reader_pending", "finish=" + ReadBook.finishCalls.joinToString(";") +
                "|state=" + bookStateBrief(host, book.bookUrl) +
                "|downloaded=" + ReadBook.downloadedChapters.joinToString(",") +
                "|hostOk=" + host.successCalls.joinToString(",") + "|diag=" + diagBrief(model.diagnostics()) +
                "|calls=" + FakeRepoState.calls.joinToString(","))
        }

        // ---------- s18 mergePendingReadRequest ----------
        run {
            val a = io.legado.app.model.mergePendingReadRequest(null, true, true)
            rec("s18_merge_pending", "a=" + a.resetPageOffset + "|" + a.preserveReadAloudPosition)
            val b = io.legado.app.model.mergePendingReadRequest(
                io.legado.app.model.PendingReadRequest(true, false), false, false)
            rec("s18_merge_pending", "b=" + b.resetPageOffset + "|" + b.preserveReadAloudPosition)
            val c = io.legado.app.model.mergePendingReadRequest(
                io.legado.app.model.PendingReadRequest(false, true), true, true)
            rec("s18_merge_pending", "c=" + c.resetPageOffset + "|" + c.preserveReadAloudPosition)
            val d = io.legado.app.model.mergePendingReadRequest(
                io.legado.app.model.PendingReadRequest(true, true), false, false)
            rec("s18_merge_pending", "d=" + d.resetPageOffset + "|" + d.preserveReadAloudPosition)
            val e = io.legado.app.model.mergePendingReadRequest(
                io.legado.app.model.PendingReadRequest(false, true), false, true)
            rec("s18_merge_pending", "e=" + e.resetPageOffset + "|" + e.preserveReadAloudPosition)
        }

        print(render())
    }
}
