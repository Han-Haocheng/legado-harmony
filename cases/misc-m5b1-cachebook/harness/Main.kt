package io.legado.app

import android.content.Context
import android.content.Intent
import io.legado.app.constant.IntentAction
import io.legado.app.data.appDb
import io.legado.app.data.entities.Book
import io.legado.app.data.entities.BookSource
import io.legado.app.domain.gateway.DownloadCacheSettings
import io.legado.app.domain.gateway.DownloadCacheSettingsGateway
import io.legado.app.model.CacheBook
import io.legado.app.model.CacheBookModel
import io.legado.app.model.cache.CacheDownloadRequest
import io.legado.app.model.cache.CacheDownloadSource
import io.legado.app.model.cache.ChapterSelection
import io.legado.app.model.webBook.WebBook
import io.legado.app.service.CacheBookService
import io.legado.app.domain.model.CacheableBook
import io.legado.app.data.entities.BookChapter
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.TestScheduler
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import org.koin.core.context.GlobalContext
import probe.Probe

/**
 * cases/misc-m5b1-cachebook/harness/Main.kt —— 其余逻辑根批 M-5b-1（#757）：
 * CacheBook（855 行协调器）+ CacheBookService（636 行前台服务）。
 *
 * golden 由 pin 2e2c63c3 的 2 个目标 Kotlin 文件 + 6 个纯 Kotlin 依赖真身经 kotlinc 编译执行产出；
 * 平台边界（android Service/Intent/Notification、Koin、splitties、协程/Flow、appDb、CacheBookModel、
 * WebBook、BaseService、日志/资源串）只经 manual-extractions 的桩；与产品 src/scenarios.ts 逐场景同构。
 */
object Main {
    private val scenarios = LinkedHashMap<String, MutableList<String>>()
    private var currentService: CacheBookService? = null
    private var jobScope: CoroutineScope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    private fun launchJob(block: suspend CoroutineScope.() -> Unit): Job = jobScope.launch(block = block)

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

    private class FakeGateway(var threadCount: Int = 8) : DownloadCacheSettingsGateway {
        override val currentSettings: DownloadCacheSettings = DownloadCacheSettings(threadCount)
    }

    private class RecordingContext : Context() {
        var deliver: ((Intent) -> Unit)? = null
        var throwError: Boolean = false

        override fun startForegroundService(intent: Intent) {
            Probe.record("ctx.startForegroundService:" + intent.describe())
            if (throwError) throw RuntimeException("no service")
            deliver?.invoke(intent)
        }
    }

    private fun resetAll() {
        currentService?.onDestroy()
        currentService = null
        CacheBook.close(true)
        jobScope.cancel()
        jobScope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
        TestScheduler.reset()
        Probe.reset()
        appDb.reset()
        WebBook.reset()
        GlobalContext.get().clear()
    }

    private fun flush(s: String) {
        for (e in Probe.events) rec(s, e)
        Probe.events.clear()
    }

    private fun selectionText(sel: ChapterSelection): String = when (sel) {
        is ChapterSelection.Range -> "Range(" + sel.start + ".." + sel.end + ")"
        is ChapterSelection.Indices -> "Indices([" + sel.values.sorted().joinToString(",") + "])"
        is ChapterSelection.Single -> "Single(" + sel.index + ")"
    }

    private fun addBook(
        url: String,
        origin: String = "srcA",
        name: String = "Book-" + url,
        tocUrl: String = "toc-" + url,
        total: Int = 3,
        chapterCount: Int = 3,
    ): Book {
        val book = Book(bookUrl = url, name = name, origin = origin, tocUrl = tocUrl, totalChapterNum = total)
        appDb.bookDao.books[url] = book
        appDb.bookSourceDao.sources[origin] = BookSource(bookSourceUrl = origin, bookSourceName = "Source-" + origin)
        appDb.bookChapterDao.chapterCounts[url] = chapterCount
        return book
    }

    private fun newService(gateway: FakeGateway, threadCount: Int = 8): CacheBookService {
        gateway.currentSettings.cacheBookThreadCount = threadCount
        GlobalContext.get().register(DownloadCacheSettingsGateway::class, gateway)
        val service = CacheBookService()
        currentService = service
        service.onCreate()
        TestScheduler.advance(0)
        return service
    }

    private fun startIntent(
        bookUrl: String? = null,
        source: String? = null,
        start: Int? = null,
        end: Int? = null,
        indices: IntArray? = null,
    ): Intent {
        val intent = Intent()
        intent.action = IntentAction.start
        if (bookUrl != null) intent.putExtra("bookUrl", bookUrl)
        if (source != null) intent.putExtra("source", source)
        if (start != null) intent.putExtra("start", start)
        if (end != null) intent.putExtra("end", end)
        if (indices != null) intent.putExtra("indices", indices)
        return intent
    }

    private fun stateLine(bookUrl: String): String {
        val st = CacheBook.downloadStateFlow.value.books[bookUrl] ?: return bookUrl + ":<none>"
        return bookUrl + ":waiting=" + st.waitingCount +
            ",running=[" + st.runningIndices.sorted().joinToString(",") + "]" +
            ",paused=[" + st.pausedIndices.sorted().joinToString(",") + "]" +
            ",failed=[" + st.failedIndices.sorted().joinToString(",") + "]" +
            ",success=" + st.successCount + ",message=" + (st.failureMessage ?: "null")
    }

    private fun s01() {
        val s = "s01_service_intent_rebuild"
        resetAll()
        val gw = FakeGateway()
        addBook("bookA", chapterCount = 2)
        addBook("bookB", chapterCount = 1)
        addBook("bookC", chapterCount = 0)
        addBook("bookD", chapterCount = 0)
        val svc = newService(gw)
        flush(s)
        Probe.record("r1=" + svc.onStartCommand(Intent().apply { action = IntentAction.start }, 0, 1))
        TestScheduler.advance(0)
        flush(s)
        Probe.record("r2=" + svc.onStartCommand(startIntent(bookUrl = "bookA", source = "Batch", indices = intArrayOf(3, 1)), 0, 2))
        TestScheduler.advance(0)
        flush(s)
        Probe.record("r3=" + svc.onStartCommand(startIntent(bookUrl = "bookB", source = "ReadPreload", start = 2, end = 4), 0, 3))
        TestScheduler.advance(0)
        flush(s)
        Probe.record("r4=" + svc.onStartCommand(startIntent(bookUrl = "bookA", source = "Unknown"), 0, 4))
        TestScheduler.advance(0)
        flush(s)
        Probe.record("r5=" + svc.onStartCommand(startIntent(bookUrl = "bookA", source = "Manual", start = 5, end = 2), 0, 5))
        TestScheduler.advance(0)
        flush(s)
        Probe.record("r6=" + svc.onStartCommand(startIntent(bookUrl = "bookB", source = "Manual", indices = intArrayOf(), start = 0, end = 1), 0, 6))
        TestScheduler.advance(0)
        flush(s)
        rec(s, "explicitOrder=" + CacheBook.explicitDownloadOrder().joinToString(","))
        rec(s, "cacheBookMap=" + CacheBook.cacheBookMap.keys.joinToString(","))
        rec(s, "summary=" + CacheBook.downloadSummary)
        rec(s, "state.isRunning=" + CacheBook.downloadStateFlow.value.isRunning)
        rec(s, "state.totalWaiting=" + CacheBook.downloadStateFlow.value.totalWaiting)
        rec(s, "pending=" + CacheBook.pendingAdmissionFlow.value.entries.joinToString(",") { it.key + "=" + it.value })
        rec(s, "stateA=" + stateLine("bookA"))
        flush(s)
        TestScheduler.advance(1000)
        flush(s)
        rec(s, "summaryAfter=" + CacheBook.downloadSummary)
        rec(s, "state.totalSuccess=" + CacheBook.downloadStateFlow.value.totalSuccess)
        rec(s, "cacheBookMapAfter=" + CacheBook.cacheBookMap.keys.joinToString(","))
        rec(s, "stateA2=" + stateLine("bookA"))
        rec(s, "stateB2=" + stateLine("bookB"))
        flush(s)
    }


    private fun s02() {
        val s = "s02_service_stop_remove_actions"
        resetAll()
        addBook("bookA", chapterCount = 3)
        addBook("bookB", chapterCount = 2)
        val svc = newService(FakeGateway())
        flush(s)
        Probe.record("startA=" + svc.onStartCommand(startIntent("bookA", "Manual", 0, 2), 0, 1))
        TestScheduler.advance(0)
        flush(s)
        Probe.record("stop=" + svc.onStartCommand(Intent().apply { action = IntentAction.stop }, 0, 2))
        TestScheduler.advance(0)
        flush(s)
        Probe.record("startA2=" + svc.onStartCommand(startIntent("bookA", "Manual", 0, 2), 0, 3))
        TestScheduler.advance(0)
        flush(s)
        val ri = Intent()
        ri.action = IntentAction.remove
        ri.putExtra("bookUrl", "bookA")
        ri.putExtra("removeRequestId", 7L)
        Probe.record("removeA=" + svc.onStartCommand(ri, 0, 4))
        TestScheduler.runCurrent()
        rec(s, "afterRemoveA.map=" + CacheBook.cacheBookMap.keys.joinToString(","))
        flush(s)
        val ri2 = Intent()
        ri2.action = IntentAction.remove
        ri2.putExtra("bookUrl", "bookZ")
        Probe.record("removeZ=" + svc.onStartCommand(ri2, 0, 5))
        TestScheduler.runCurrent()
        flush(s)
        val ctx = RecordingContext()
        ctx.deliver = { svc.onStartCommand(it, 0, 9) }
        Probe.record("startA3=" + svc.onStartCommand(startIntent("bookA", "Manual", 0, 2), 0, 7))
        TestScheduler.runCurrent()
        Probe.record("removeAwaitA=" + runBlocking { CacheBook.removeAwait(ctx, "bookA") })
        TestScheduler.runCurrent()
        flush(s)
        Probe.record("removeAwaitZ=" + runBlocking { CacheBook.removeAwait(ctx, "bookZ") })
        TestScheduler.runCurrent()
        flush(s)
        rec(s, "map=" + CacheBook.cacheBookMap.keys.joinToString(","))
        rec(s, "summary=" + CacheBook.downloadSummary)
        flush(s)
    }

    private fun s03() {
        val s = "s03_service_pause_resume_continue"
        resetAll()
        addBook("bookA", chapterCount = 4)
        addBook("bookB", chapterCount = 2)
        val svc = newService(FakeGateway())
        flush(s)
        svc.onStartCommand(startIntent("bookA", "Manual", 0, 3), 0, 1)
        svc.onStartCommand(startIntent("bookB", "Manual", 0, 1), 0, 2)
        TestScheduler.advance(0)
        flush(s)
        val pauseRv = svc.onStartCommand(Intent().apply { action = IntentAction.pause }, 0, 3)
        TestScheduler.advance(0)
        flush(s)
        rec(s, "pause=" + pauseRv)
        rec(s, "paused.summary=" + CacheBook.downloadSummary)
        rec(s, "paused.flags=" + CacheBook.isGloballyPaused + "," + CacheBook.hasPausedDownloads + "," + CacheBook.hasQueuedDownloads + "," + CacheBook.isRun)
        val resumeRv = svc.onStartCommand(Intent().apply { action = IntentAction.resume }, 0, 4)
        TestScheduler.advance(0)
        flush(s)
        rec(s, "resume=" + resumeRv)
        rec(s, "resumed.flags=" + CacheBook.isGloballyPaused + "," + CacheBook.hasPausedDownloads + "," + CacheBook.hasQueuedDownloads + "," + CacheBook.isRun)
        val pause2Rv = svc.onStartCommand(Intent().apply { action = IntentAction.pause }, 0, 5)
        TestScheduler.advance(0)
        flush(s)
        rec(s, "pause2=" + pause2Rv)
        val continueRv = svc.onStartCommand(Intent().apply { action = IntentAction.continueDownload }, 0, 6)
        TestScheduler.advance(0)
        flush(s)
        rec(s, "continue=" + continueRv)
        TestScheduler.advance(1000)
        flush(s)
        rec(s, "summary2=" + CacheBook.downloadSummary)
        rec(s, "stateA=" + stateLine("bookA"))
        rec(s, "stateB=" + stateLine("bookB"))
        flush(s)
    }

    private fun s04() {
        val s = "s04_cachebook_start_requests"
        resetAll()
        addBook("bookA", chapterCount = 3)
        addBook("localBook", origin = "loc_book", chapterCount = 2)
        addBook("bookB", chapterCount = 2)
        GlobalContext.get().register(DownloadCacheSettingsGateway::class, FakeGateway())
        val ctx = RecordingContext()
        CacheBook.start(ctx, CacheDownloadRequest("bookA", ChapterSelection.Range(0, 2)), false)
        flush(s)
        CacheBook.start(ctx, CacheDownloadRequest("bookA", ChapterSelection.Range(0, 2)), true)
        flush(s)
        CacheBook.start(ctx, CacheDownloadRequest("bookA", ChapterSelection.Range(5, 2)), false)
        CacheBook.start(ctx, CacheDownloadRequest("bookA", ChapterSelection.Indices(emptySet())), false)
        CacheBook.start(ctx, CacheDownloadRequest("bookA", ChapterSelection.Single(1)), false)
        flush(s)
        runBlocking { CacheBook.start(ctx, appDb.bookDao.books["bookA"]!!, 0, 1) }
        flush(s)
        runBlocking { CacheBook.start(ctx, appDb.bookDao.books["bookB"]!!, listOf(2, 1)) }
        flush(s)
        runBlocking { CacheBook.start(ctx, appDb.bookDao.books["localBook"]!!, 0, 1) }
        flush(s)
        appDb.bookDao.cacheable.add(CacheableBook("localBook", true, false, false, 0, 1))
        runBlocking {
            CacheBook.start(
                ctx,
                listOf(
                    CacheDownloadRequest("bookA", ChapterSelection.Range(0, 1)),
                    CacheDownloadRequest("localBook", ChapterSelection.Range(0, 1)),
                    CacheDownloadRequest("bookB", ChapterSelection.Indices(setOf(0))),
                )
            )
        }
        flush(s)
        runBlocking { CacheBook.start(ctx, listOf(CacheDownloadRequest("bookA", ChapterSelection.Range(9, 1)))) }
        flush(s)
    }

    private fun s05() {
        val s = "s05_flows_pending_summary"
        resetAll()
        addBook("bookA", chapterCount = 3)
        addBook("bookB", chapterCount = 2)
        CacheBook.addPendingAdmissions(
            listOf(
                CacheDownloadRequest("bookA", ChapterSelection.Range(0, 2)),
                CacheDownloadRequest("bookA", ChapterSelection.Single(1)),
                CacheDownloadRequest("bookB", ChapterSelection.Indices(setOf(0, 1))),
            )
        )
        rec(s, "pending1=" + CacheBook.pendingAdmissionFlow.value.entries.joinToString(",") { it.key + "=" + it.value })
        CacheBook.removePendingAdmission(CacheDownloadRequest("bookA", ChapterSelection.Single(1)))
        rec(s, "pending2=" + CacheBook.pendingAdmissionFlow.value.entries.joinToString(",") { it.key + "=" + it.value })
        CacheBook.removePendingAdmission("bookA")
        rec(s, "pending3=" + CacheBook.pendingAdmissionFlow.value.entries.joinToString(",") { it.key + "=" + it.value })
        CacheBook.removePendingAdmission("bookX")
        CacheBook.addPendingAdmissions(listOf(CacheDownloadRequest("bookX", ChapterSelection.Range(5, 2))))
        rec(s, "pending4=" + CacheBook.pendingAdmissionFlow.value.entries.joinToString(",") { it.key + "=" + it.value })
        val mA = runBlocking { CacheBook.getOrCreate("bookA") }!!
        val mA2 = CacheBook.getOrCreate(appDb.bookSourceDao.sources["srcA"]!!, appDb.bookDao.books["bookA"]!!)
        rec(s, "sameModel=" + (mA === mA2))
        rec(s, "map=" + CacheBook.cacheBookMap.keys.joinToString(","))
        CacheBook.markBookFailed("bookB", "boom")
        rec(s, "failedB=" + stateLine("bookB"))
        rec(s, "errorIndicesB=" + CacheBook.errorIndices("bookB").sorted().joinToString(","))
        val d1 = CacheBook.diagnostics()
        rec(s, "diag1=" + d1.activeBookCount + "," + d1.waitingChapterCount + "," + d1.runningChapterCount + "," + d1.trackedChapterTaskCount + "," + d1.loadingBookCount + "," + d1.retryingBookCount)
        mA.addRequest(CacheDownloadRequest("bookA", ChapterSelection.Range(0, 2)))
        rec(s, "summary1=" + CacheBook.downloadSummary)
        rec(s, "counts1=" + CacheBook.totalCount + "," + CacheBook.completedCount + "," + CacheBook.isRun + "," + CacheBook.hasQueuedDownloads + "," + CacheBook.hasPausedDownloads + "," + CacheBook.isGloballyPaused)
        rec(s, "pauseA=" + CacheBook.pauseBook(RecordingContext(), "bookA"))
        rec(s, "summary2=" + CacheBook.downloadSummary)
        rec(s, "flags2=" + CacheBook.isRun + "," + CacheBook.hasQueuedDownloads + "," + CacheBook.hasPausedDownloads + "," + CacheBook.isGloballyPaused)
        rec(s, "resumeA=" + CacheBook.resumeBook(RecordingContext(), "bookA"))
        rec(s, "resumeA2=" + CacheBook.resumeBook(RecordingContext(), "bookA"))
        rec(s, "summary3=" + CacheBook.downloadSummary)
        rec(s, "removeChapter1=" + CacheBook.removeChapter("bookA", 1))
        rec(s, "removeChapter9=" + CacheBook.removeChapter("bookA", 9))
        rec(s, "pauseChapter3=" + CacheBook.pauseChapter("bookA", 3))
        rec(s, "resumeChapter3=" + CacheBook.resumeChapter(RecordingContext(), "bookA", 3))
        rec(s, "resumeChapter3b=" + CacheBook.resumeChapter(RecordingContext(), "bookA", 3))
        flush(s)
    }

    private fun s06() {
        val s = "s06_coordinator_fifo_parallel"
        resetAll()
        addBook("bookA", chapterCount = 20)
        addBook("bookB", chapterCount = 4)
        addBook("bookC", chapterCount = 2)
        GlobalContext.get().register(DownloadCacheSettingsGateway::class, FakeGateway(8))
        val mA = runBlocking { CacheBook.getOrCreate("bookA") }!!
        val mB = runBlocking { CacheBook.getOrCreate("bookB") }!!
        val mC = runBlocking { CacheBook.getOrCreate("bookC") }!!
        CacheBook.ensureExplicitFifo("bookA")
        CacheBook.ensureExplicitFifo("bookB")
        mA.addRequest(CacheDownloadRequest("bookA", ChapterSelection.Range(0, 19)))
        mB.addRequest(CacheDownloadRequest("bookB", ChapterSelection.Range(0, 3)))
        mC.addRequest(CacheDownloadRequest("bookC", ChapterSelection.Range(0, 1)))
        rec(s, "order=" + CacheBook.explicitDownloadOrder().joinToString(","))
        rec(s, "before=" + CacheBook.totalCount + "," + CacheBook.isRun + "," + CacheBook.downloadSummary)
        flush(s)
        val job = launchJob { CacheBook.startProcessJob(Dispatchers.IO) }
        TestScheduler.runCurrent()
        rec(s, "jobActive=" + job.isActive)
        rec(s, "after=" + CacheBook.totalCount + "," + CacheBook.completedCount + "," + CacheBook.downloadSummary)
        rec(s, "stateA=" + stateLine("bookA"))
        rec(s, "stateB=" + stateLine("bookB"))
        rec(s, "stateC=" + stateLine("bookC"))
        rec(s, "map=" + CacheBook.cacheBookMap.keys.joinToString(","))
        flush(s)
    }

    private fun s07() {
        val s = "s07_coordinator_wait_and_working_state"
        resetAll()
        addBook("bookA", chapterCount = 1)
        GlobalContext.get().register(DownloadCacheSettingsGateway::class, FakeGateway(2))
        val mA = runBlocking { CacheBook.getOrCreate("bookA") }!!
        mA.waitingRetry = true
        CacheBook.ensureExplicitFifo("bookA")
        CacheBook.setWorkingState(false)
        val job = launchJob { CacheBook.startProcessJob(Dispatchers.IO) }
        TestScheduler.advance(100)
        rec(s, "atWait.active=" + job.isActive)
        rec(s, "atWait.flags=" + CacheBook.isRun + "," + CacheBook.hasQueuedDownloads + "," + CacheBook.downloadSummary)
        CacheBook.setWorkingState(true)
        TestScheduler.advance(0)
        rec(s, "afterResume.active=" + job.isActive)
        mA.waitingRetry = false
        TestScheduler.advance(800)
        rec(s, "after800.active=" + job.isActive)
        val mB = runBlocking { CacheBook.getOrCreate("bookB") } ?: addBookAndGet("bookB")
        mB.setLoading()
        CacheBook.ensureExplicitFifo("bookB")
        val job2 = launchJob { CacheBook.startProcessJob(Dispatchers.IO) }
        TestScheduler.runCurrent()
        rec(s, "loadingJob.active=" + job2.isActive)
        rec(s, "loadingDiag=" + CacheBook.diagnostics().loadingBookCount + "," + CacheBook.diagnostics().waitingChapterCount)
        rec(s, "summary=" + CacheBook.downloadSummary)
        flush(s)
    }

    private fun addBookAndGet(url: String): CacheBookModel {
        addBook(url, chapterCount = 1)
        return runBlocking { CacheBook.getOrCreate(url) }!!
    }

    private fun s08() {
        val s = "s08_pause_resume_fifo_reposition"
        resetAll()
        addBook("bookA", chapterCount = 4)
        addBook("bookB", chapterCount = 4)
        addBook("bookC", chapterCount = 2)
        GlobalContext.get().register(DownloadCacheSettingsGateway::class, FakeGateway())
        val ctx = RecordingContext()
        val mA = runBlocking { CacheBook.getOrCreate("bookA") }!!
        val mB = runBlocking { CacheBook.getOrCreate("bookB") }!!
        val mC = runBlocking { CacheBook.getOrCreate("bookC") }!!
        CacheBook.ensureExplicitFifo("bookA")
        CacheBook.ensureExplicitFifo("bookB")
        mA.addRequest(CacheDownloadRequest("bookA", ChapterSelection.Range(0, 3)))
        mB.addRequest(CacheDownloadRequest("bookB", ChapterSelection.Range(0, 3)))
        mC.addRequest(CacheDownloadRequest("bookC", ChapterSelection.Range(0, 1)))
        rec(s, "order0=" + CacheBook.explicitDownloadOrder().joinToString(","))
        Probe.record("pauseBookA=" + CacheBook.pauseBook(ctx, "bookA"))
        rec(s, "order1=" + CacheBook.explicitDownloadOrder().joinToString(","))
        rec(s, "pausedA=" + mA.isPaused())
        mB.inFlight.add(0)
        Probe.record("resumeBookA=" + CacheBook.resumeBook(ctx, "bookA"))
        rec(s, "order2=" + CacheBook.explicitDownloadOrder().joinToString(","))
        rec(s, "pausedA2=" + mA.isPaused())
        mB.inFlight.clear()
        Probe.record("pauseBookA2=" + CacheBook.pauseBook(ctx, "bookA"))
        Probe.record("resumeBookA2=" + CacheBook.resumeBook(ctx, "bookA"))
        rec(s, "order3=" + CacheBook.explicitDownloadOrder().joinToString(","))
        Probe.record("pauseChapter=" + CacheBook.pauseChapter("bookA", 1))
        rec(s, "pausedIndicesA=" + mA.pausedIndices().sorted().joinToString(","))
        Probe.record("resumeChapter=" + CacheBook.resumeChapter(ctx, "bookA", 1))
        rec(s, "pausedIndicesA2=" + mA.pausedIndices().sorted().joinToString(","))
        Probe.record("pauseAll=" + CacheBook.pauseAllFromService())
        rec(s, "globalPaused=" + CacheBook.isGloballyPaused + "," + CacheBook.hasPausedDownloads + "," + CacheBook.isRun)
        Probe.record("pauseAll2=" + CacheBook.pauseAllFromService())
        CacheBook.resumeFromService()
        rec(s, "afterResumeFromService=" + CacheBook.isGloballyPaused + "," + mA.isPaused() + "," + mB.isPaused())
        CacheBook.pauseAllFromService()
        CacheBook.clearGlobalPauseFromService()
        rec(s, "afterClearGlobal=" + CacheBook.isGloballyPaused + "," + mA.isPaused() + "," + mB.isPaused())
        CacheBook.pause(ctx)
        rec(s, "pauseCtx=void")
        rec(s, "resumeCtx=" + CacheBook.resume(ctx))
        rec(s, "summary=" + CacheBook.downloadSummary)
        flush(s)
    }

    private fun s09() {
        val s = "s09_remove_and_shutdown"
        resetAll()
        addBook("bookA", chapterCount = 4)
        addBook("bookB", chapterCount = 2)
        GlobalContext.get().register(DownloadCacheSettingsGateway::class, FakeGateway())
        val ctx = RecordingContext()
        val mA = runBlocking { CacheBook.getOrCreate("bookA") }!!
        val mB = runBlocking { CacheBook.getOrCreate("bookB") }!!
        CacheBook.ensureExplicitFifo("bookA")
        CacheBook.ensureExplicitFifo("bookB")
        mA.addRequest(CacheDownloadRequest("bookA", ChapterSelection.Range(0, 3)))
        mB.addRequest(CacheDownloadRequest("bookB", ChapterSelection.Range(0, 1)))
        rec(s, "removeChapter1=" + CacheBook.removeChapter("bookA", 1))
        rec(s, "removeChapter9=" + CacheBook.removeChapter("bookA", 9))
        CacheBook.markBookFailed("bookB", "failed-msg")
        rec(s, "failedB=" + stateLine("bookB"))
        runBlocking { mA.download(jobScope, Dispatchers.IO) }
        rec(s, "counts=" + CacheBook.totalCount + "," + CacheBook.completedCount + "," + CacheBook.downloadSummary)
        CacheBook.remove(ctx, "bookA")
        rec(s, "afterRemoveA=" + CacheBook.cacheBookMap.keys.joinToString(",") + "|" + CacheBook.explicitDownloadOrder().joinToString(",") + "|" + CacheBook.downloadSummary)
        CacheBook.remove(ctx, "bookZ")
        rec(s, "removeModelTrue=" + CacheBook.removeModelFromService("bookB", mB))
        rec(s, "removeModelAgain=" + CacheBook.removeModelFromService("bookB", mB))
        rec(s, "afterRemoveB=" + CacheBook.cacheBookMap.keys.joinToString(",") + "|" + CacheBook.explicitDownloadOrder().joinToString(","))
        val mC = addBookAndGet("bookC")
        CacheBook.ensureExplicitFifo("bookC")
        val mD = addBookAndGet("bookD")
        CacheBook.ensureExplicitFifo("bookD")
        mC.addRequest(CacheDownloadRequest("bookC", ChapterSelection.Range(0, 0)))
        CacheBook.pauseBook(ctx, "bookD")
        rec(s, "beforeShutdown=" + CacheBook.cacheBookMap.keys.joinToString(",") + "|" + CacheBook.explicitDownloadOrder().joinToString(","))
        CacheBook.shutdownPreservingPaused()
        rec(s, "afterShutdown=" + CacheBook.cacheBookMap.keys.joinToString(",") + "|" + CacheBook.explicitDownloadOrder().joinToString(",") + "|" + CacheBook.downloadSummary)
        CacheBook.close(false)
        rec(s, "afterClose=" + CacheBook.cacheBookMap.size + "|" + CacheBook.explicitDownloadOrder().size + "|" + CacheBook.downloadSummary + "|" + CacheBook.completedCount)
        val mE = addBookAndGet("bookE")
        mE.addRequest(CacheDownloadRequest("bookE", ChapterSelection.Range(0, 1)))
        CacheBook.close(true)
        rec(s, "afterCloseTrue=" + CacheBook.cacheBookMap.size + "|" + CacheBook.downloadStateFlow.value.books.size + "|" + CacheBook.downloadSummary)
        flush(s)
    }

    private fun s10() {
        val s = "s10_notification_diagnostics"
        resetAll()
        addBook("bookA", chapterCount = 12)
        addBook("bookB", chapterCount = 2)
        val svc = newService(FakeGateway(8), 8)
        flush(s)
        val mA = runBlocking { CacheBook.getOrCreate("bookA") }!!
        mA.addRequest(CacheDownloadRequest("bookA", ChapterSelection.Range(0, 11)))
        mA.setLoading()
        mA.loading = true
        mA.waitingRetry = true
        val mB = runBlocking { CacheBook.getOrCreate("bookB") }!!
        CacheBook.markBookFailed("bookB", "fail-msg")
        val d = CacheBook.diagnostics()
        rec(s, "diag=" + d.activeBookCount + "," + d.waitingChapterCount + "," + d.runningChapterCount + "," + d.trackedChapterTaskCount + "," + d.loadingBookCount + "," + d.retryingBookCount)
        rec(s, "summary=" + CacheBook.downloadSummary)
        rec(s, "counts=" + CacheBook.totalCount + "," + CacheBook.completedCount)
        TestScheduler.advance(1000)
        flush(s)
        TestScheduler.advance(1000)
        flush(s)
        TestScheduler.advance(3000)
        flush(s)
        TestScheduler.advance(1000)
        flush(s)
        rec(s, "summary2=" + CacheBook.downloadSummary)
        rec(s, "map=" + CacheBook.cacheBookMap.keys.joinToString(","))
    }

    private fun s11() {
        val s = "s11_model_admission_loading_paths"
        resetAll()
        addBook("bookA", tocUrl = "", total = 2, chapterCount = 0)
        val svc = newService(FakeGateway())
        flush(s)
        WebBook.infoBehavior = "fail"
        svc.onStartCommand(startIntent("bookA", "Manual", 0, 1), 0, 1)
        TestScheduler.advance(0)
        flush(s)
        rec(s, "failInfo.state=" + stateLine("bookA"))
        rec(s, "failInfo.map=" + CacheBook.cacheBookMap.keys.joinToString(","))
        rec(s, "failInfo.summary=" + CacheBook.downloadSummary)
        WebBook.infoBehavior = "ok"
        WebBook.chapterBehavior = "fail"
        svc.onStartCommand(startIntent("bookA", "Manual", 0, 1), 0, 2)
        TestScheduler.advance(0)
        flush(s)
        rec(s, "failChapters.state=" + stateLine("bookA"))
        rec(s, "failChapters.map=" + CacheBook.cacheBookMap.keys.joinToString(","))
        rec(s, "failChapters.total=" + appDb.bookDao.books["bookA"]!!.totalChapterNum)
        WebBook.chapterBehavior = "ok"
        WebBook.chapters = listOf(BookChapter("bookA", 0, "c0"), BookChapter("bookA", 1, "c1"))
        appDb.bookChapterDao.chapterCounts["bookA"] = 2
        svc.onStartCommand(startIntent("bookA", "Manual", 0, 1), 0, 3)
        TestScheduler.advance(0)
        flush(s)
        rec(s, "ok.map=" + CacheBook.cacheBookMap.keys.joinToString(","))
        rec(s, "ok.explicit=" + CacheBook.explicitDownloadOrder().joinToString(","))
        TestScheduler.advance(1000)
        flush(s)
        rec(s, "ok.state=" + stateLine("bookA"))
        rec(s, "ok.summary=" + CacheBook.downloadSummary)
        addBook("bookB", chapterCount = 1)
        svc.onStartCommand(startIntent("bookB", "Batch", 0, 0), 0, 4)
        TestScheduler.advance(0)
        flush(s)
        rec(s, "batch.explicit=" + CacheBook.explicitDownloadOrder().joinToString(","))
        rec(s, "batch.map=" + CacheBook.cacheBookMap.keys.joinToString(","))
        rec(s, "batch.state=" + stateLine("bookB"))
    }

    private fun s12() {
        val s = "s12_admission_generation_flush"
        resetAll()
        addBook("bookA", chapterCount = 3)
        addBook("bookB", chapterCount = 2)
        val svc = newService(FakeGateway())
        flush(s)
        svc.onStartCommand(startIntent("bookA", "Manual", 0, 2), 0, 1)
        svc.onStartCommand(startIntent("bookB", "Manual", 0, 1), 0, 2)
        val pauseRv = svc.onStartCommand(Intent().apply { action = IntentAction.pause }, 0, 3)
        flush(s)
        rec(s, "pause=" + pauseRv)
        rec(s, "afterPause.map=" + CacheBook.cacheBookMap.keys.joinToString(","))
        rec(s, "afterPause.explicit=" + CacheBook.explicitDownloadOrder().joinToString(","))
        rec(s, "afterPause.stateA=" + stateLine("bookA"))
        rec(s, "afterPause.stateB=" + stateLine("bookB"))
        TestScheduler.runCurrent()
        flush(s)
        rec(s, "afterJobs.map=" + CacheBook.cacheBookMap.keys.joinToString(","))
        rec(s, "afterJobs.summary=" + CacheBook.downloadSummary)
        val resumeRv = svc.onStartCommand(Intent().apply { action = IntentAction.resume }, 0, 4)
        TestScheduler.advance(0)
        flush(s)
        rec(s, "resume=" + resumeRv)
        TestScheduler.advance(1000)
        flush(s)
        rec(s, "resumed.stateA=" + stateLine("bookA"))
        rec(s, "resumed.stateB=" + stateLine("bookB"))
        rec(s, "resumed.summary=" + CacheBook.downloadSummary)
        addBook("bookC", chapterCount = 2)
        svc.onStartCommand(startIntent("bookC", "Manual", 0, 1), 0, 5)
        val ri = Intent()
        ri.action = IntentAction.remove
        ri.putExtra("bookUrl", "bookC")
        ri.putExtra("removeRequestId", 9L)
        val removeRv = svc.onStartCommand(ri, 0, 6)
        TestScheduler.runCurrent()
        flush(s)
        rec(s, "remove=" + removeRv)
        rec(s, "removePart.map=" + CacheBook.cacheBookMap.keys.joinToString(","))
        rec(s, "removePart.summary=" + CacheBook.downloadSummary)
        flush(s)
    }

    @JvmStatic
    fun main(args: Array<String>) {
        val which = if (args.isNotEmpty()) args[0] else "all"
        if (which == "all" || which == "s01") s01()
        if (which == "all" || which == "s02") s02()
        if (which == "all" || which == "s03") s03()
        if (which == "all" || which == "s04") s04()
        if (which == "all" || which == "s05") s05()
        if (which == "all" || which == "s06") s06()
        if (which == "all" || which == "s07") s07()
        if (which == "all" || which == "s08") s08()
        if (which == "all" || which == "s09") s09()
        if (which == "all" || which == "s10") s10()
        if (which == "all" || which == "s11") s11()
        if (which == "all" || which == "s12") s12()
        System.out.print(render())
    }
}
