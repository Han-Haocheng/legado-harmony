package io.legado.app.model

import io.legado.app.data.entities.Book
import io.legado.app.data.entities.BookChapter
import io.legado.app.data.entities.BookSource
import io.legado.app.model.cache.CacheDownloadRequest
import io.legado.app.model.cache.CacheDownloadStateStore
import io.legado.app.model.cache.ChapterSelection
import kotlinx.coroutines.CoroutineScope
import probe.Probe
import java.util.concurrent.ConcurrentHashMap
import kotlin.coroutines.CoroutineContext

/**
 * 边界替身：CacheBookModel（976 行单书执行器，自身有 model-remote-m5 golden）。
 * 本 case 观测 CacheBook/CacheBookService 的协调器与服务逻辑，故用可脚本化最小模型：
 *  - addRequest 把请求章节放进 launchable，记录 model.addRequest:<bookUrl>:<selection>:<source>；
 *  - download 每调用一次弹出一个 launchable 章节并立即完成（host 成功计数 / 章节缓存 / stateStore 标记）；
 *  - pause/resume/pauseDownload/resumeDownload/removeDownload/setLoading/stop 维护 stub 状态并记录事件。
 * 失效范围：不模拟真实章节任务并发、重试退避与图片缓存（由 model-remote-m5 覆盖）。
 */
class CacheBookModel(
    var bookSource: BookSource,
    var book: Book,
    private val host: Host,
) {
    interface Host {
        val stateStore: CacheDownloadStateStore
        val cacheBookMap: MutableMap<String, CacheBookModel>
        fun incrementSuccessCount(bookUrl: String, chapterIndex: Int): Int
        fun onTaskQueuesChanged(bookUrl: String)
        fun onTaskRemoved(bookUrl: String, clearState: Boolean)
        fun onExplicitBookQueued(bookUrl: String)
        fun emitDownloadingIndices(bookUrl: String, indices: Set<Int>)
        fun emitDownloadError(bookUrl: String, indices: Set<Int>)
        fun emitChapterCached(chapter: BookChapter)
        fun errorIndices(bookUrl: String): Set<Int>
    }

    class Diagnostics(
        val waitingChapterCount: Int,
        val runningChapterCount: Int,
        val trackedChapterTaskCount: Int,
        val isLoading: Boolean,
        val waitingRetry: Boolean,
    )

    val bookUrl: String get() = book.bookUrl
    val launchable: MutableList<Int> = mutableListOf()
    val inFlight: MutableSet<Int> = linkedSetOf()
    val pausedSet: MutableSet<Int> = linkedSetOf()
    var paused: Boolean = false
    var loading: Boolean = false
    var waitingRetry: Boolean = false
    var trackedTasks: Int = 0

    init {
        Probe.record("model.create:" + book.bookUrl)
    }

    fun addRequest(request: CacheDownloadRequest) {
        Probe.record(
            "model.addRequest:" + request.bookUrl + ":" + selectionText(request.selection) +
                ":" + request.source.name
        )
        if (request.source != io.legado.app.model.cache.CacheDownloadSource.ReadPreload) {
            host.onExplicitBookQueued(bookUrl)
        }
        if (paused && request.source != io.legado.app.model.cache.CacheDownloadSource.ReadPreload) {
            paused = false
            val restored = pausedSet.sorted()
            pausedSet.clear()
            for (idx in restored) launchable.add(idx)
        }
        addSelection(request.selection)
        loading = false
        host.cacheBookMap[bookUrl] = this
        notifyQueuesChanged()
    }

    private fun notifyQueuesChanged() {
        host.emitDownloadingIndices(bookUrl, inFlight.toSet())
        host.stateStore.updateBookQueue(bookUrl, launchable.size, inFlight.toSet(), pausedSet.toSet())
        host.onTaskQueuesChanged(bookUrl)
    }

    private fun addSelection(selection: ChapterSelection) {
        when (selection) {
            is ChapterSelection.Range -> for (i in selection.start..selection.end) launchable.add(i)
            is ChapterSelection.Indices -> selection.values.sorted().forEach { launchable.add(it) }
            is ChapterSelection.Single -> launchable.add(selection.index)
        }
    }

    fun hasLaunchableChapters(): Boolean = !paused && (launchable.isNotEmpty() || loading)
    fun hasRunnableDownloads(): Boolean =
        !paused && (launchable.isNotEmpty() || inFlight.isNotEmpty() || loading || trackedTasks > 0)

    fun hasInFlightDownloads(): Boolean =
        waitingRetry || (!paused && (inFlight.isNotEmpty() || trackedTasks > 0 || loading))

    fun hasQueuedDownloads(): Boolean =
        launchable.isNotEmpty() || inFlight.isNotEmpty() || pausedSet.isNotEmpty() || loading || trackedTasks > 0

    fun isLoading(): Boolean = loading
    fun isWaitingRetry(): Boolean = waitingRetry
    fun isPaused(): Boolean = paused
    fun isPaused(chapterIndex: Int): Boolean =
        pausedSet.contains(chapterIndex) || (paused && launchable.contains(chapterIndex))
    fun pausedIndices(): Set<Int> = pausedSet.toSet()
    fun pausedCount(): Int = pausedSet.size + if (paused) launchable.size + inFlight.size else 0
    fun queueCounts(): Pair<Int, Int> = Pair(launchable.size, inFlight.size)
    fun downloadingIndices(): Set<Int> = inFlight.toSet()
    fun diagnostics(): Diagnostics = Diagnostics(launchable.size, inFlight.size, trackedTasks, loading, waitingRetry)

    fun setLoading() {
        loading = true
        Probe.record("model.setLoading:" + bookUrl)
        host.onTaskQueuesChanged(bookUrl)
    }

    fun pause(): Boolean {
        if (!hasQueuedDownloads()) {
            Probe.record("model.pause:" + bookUrl + ":false")
            return false
        }
        paused = true
        loading = false
        waitingRetry = false
        for (idx in launchable) pausedSet.add(idx)
        launchable.clear()
        for (idx in inFlight) pausedSet.add(idx)
        inFlight.clear()
        Probe.record("model.pause:" + bookUrl + ":true")
        host.onTaskQueuesChanged(bookUrl)
        return true
    }

    fun resume(): Boolean {
        if (!paused && pausedSet.isEmpty()) {
            Probe.record("model.resume:" + bookUrl + ":false")
            return false
        }
        paused = false
        val restored = pausedSet.sorted()
        pausedSet.clear()
        for (idx in restored) launchable.add(idx)
        Probe.record("model.resume:" + bookUrl + ":true")
        host.onTaskQueuesChanged(bookUrl)
        return true
    }

    fun pauseDownload(chapterIndex: Int): Boolean {
        val inQueue = launchable.remove(chapterIndex)
        val wasPaused = pausedSet.contains(chapterIndex)
        val running = inFlight.remove(chapterIndex)
        if (inQueue || running || wasPaused) {
            pausedSet.add(chapterIndex)
            Probe.record("model.pauseDownload:" + bookUrl + ":" + chapterIndex + ":true")
            host.onTaskQueuesChanged(bookUrl)
            return true
        }
        Probe.record("model.pauseDownload:" + bookUrl + ":" + chapterIndex + ":false")
        return false
    }

    fun resumeDownload(chapterIndex: Int): Boolean {
        if (!pausedSet.remove(chapterIndex)) {
            Probe.record("model.resumeDownload:" + bookUrl + ":" + chapterIndex + ":false")
            return false
        }
        launchable.add(chapterIndex)
        Probe.record("model.resumeDownload:" + bookUrl + ":" + chapterIndex + ":true")
        host.onTaskQueuesChanged(bookUrl)
        return true
    }

    fun removeDownload(chapterIndex: Int): Boolean {
        val removed = launchable.remove(chapterIndex) || inFlight.remove(chapterIndex) ||
            pausedSet.remove(chapterIndex)
        Probe.record("model.removeDownload:" + bookUrl + ":" + chapterIndex + ":" + removed)
        if (removed) host.onTaskQueuesChanged(bookUrl)
        return removed
    }

    fun stop() {
        paused = true
        loading = false
        waitingRetry = false
        launchable.clear()
        inFlight.clear()
        pausedSet.clear()
        trackedTasks = 0
        Probe.record("model.stop:" + bookUrl)
    }

    suspend fun download(scope: CoroutineScope, context: CoroutineContext) {
        Probe.record("model.download:" + bookUrl)
        if (launchable.isEmpty()) {
            if (loading) {
                loading = false
                host.onTaskQueuesChanged(bookUrl)
            }
            return
        }
        val idx = launchable.removeAt(0)
        inFlight.add(idx)
        host.emitDownloadingIndices(bookUrl, inFlight.toSet())
        host.stateStore.updateBookQueue(bookUrl, launchable.size, inFlight.toSet(), pausedSet.toSet())
        host.onTaskQueuesChanged(bookUrl)
        Probe.record("model.chapterDone:" + bookUrl + ":" + idx)
        val chapter = BookChapter(bookUrl, idx, "Chapter " + idx)
        host.incrementSuccessCount(bookUrl, idx)
        host.emitChapterCached(chapter)
        inFlight.remove(idx)
        host.stateStore.markSuccess(bookUrl, idx)
        host.onTaskQueuesChanged(bookUrl)
    }

    private fun selectionText(selection: ChapterSelection): String {
        return when (selection) {
            is ChapterSelection.Range -> "Range(" + selection.start + ".." + selection.end + ")"
            is ChapterSelection.Indices -> "Indices([" + selection.values.sorted().joinToString(",") + "])"
            is ChapterSelection.Single -> "Single(" + selection.index + ")"
        }
    }
}
