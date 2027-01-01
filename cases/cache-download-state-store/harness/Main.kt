package io.legado.app.model.cache

import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import java.util.Locale

object Main {
    private val scenarios = LinkedHashMap<String, MutableList<String>>()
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

    private fun CacheDownloadState.brief(): String =
        "run=" + isRunning + "|w=" + totalWaiting + "|r=" + totalRunning + "|p=" + totalPaused +
            "|f=" + totalFailure + "|s=" + totalSuccess + "|books=" + books.size

    private fun bookBrief(b: CacheBookDownloadState): String =
        "url=" + b.bookUrl + "|w=" + b.waitingCount + "|r=" + b.runningIndices.size + "|p=" + b.pausedIndices.size +
            "|f=" + b.failedIndices.size + "|ok=" + b.successCount + "|msg=" + (b.failureMessage ?: "null") +
            "|prog=" + b.chapterProgress.size

    private fun fmtFraction(f: Float): String = "%.4f".format(Locale.ROOT, f)

    private fun intList(xs: List<Int>): String = xs.joinToString(",", "[", "]")

    private fun candidateStr(c: CacheDownloadCandidate?): String =
        if (c == null) "null" else c.bookUrl + ":" + c.chapterIndex

    private fun reqBook(r: CacheDownloadRequest?): String = if (r == null) "null" else r.bookUrl

    private fun strOrNull(s: String?): String = if (s == null) "null" else s

    @JvmStatic
    fun main(args: Array<String>) {
        val store = CacheDownloadStateStore()

        // s1 入队：waiting/running 汇总 + 清空 failureMessage
        store.updateBookQueue("b1", waitingCount = 2, runningIndices = setOf(1))
        rec("s1_enqueue", store.state.brief())
        rec("s1_enqueue", "b1=" + store.bookState("b1")!!.waitingCount + "/" + store.bookState("b1")!!.runningIndices)

        // s2 成功：running 清零、success+1
        store.markSuccess("b1", 1)
        val b1AfterOk = store.bookState("b1")!!
        rec("s2_success", "run=" + b1AfterOk.runningIndices + "|ok=" + b1AfterOk.successCount + "|total=" + store.state.totalSuccess)

        // s3 失败：failedIndices 入集、总数 +1
        store.markFailed("b1", 2)
        rec("s3_failed", "failed=" + store.bookState("b1")!!.failedIndices + "|totalFailure=" + store.state.totalFailure)

        // s4 markBookFailed 后，空队列更新不覆盖 failureMessage
        store.markBookFailed("b1", "boom")
        store.updateBookQueue("b1", waitingCount = 0, runningIndices = emptySet(), pausedIndices = emptySet())
        rec("s4_message_kept", "msg=" + store.bookState("b1")!!.failureMessage + "|totalFailure=" + store.state.totalFailure)

        // s5 clearFailure：failedIndices 移除
        store.clearFailure("b1", 2)
        rec("s5_clear_failure", "failed=" + store.bookState("b1")!!.failedIndices + "|totalFailure=" + store.state.totalFailure)

        // s6 章节进度：fraction 与 progress 表
        store.updateChapterProgress("b1", 0, CacheChapterProgress(CacheChapterProgressPhase.CONTENT, 1, 4))
        val prog = store.bookState("b1")!!.chapterProgress[0]!!
        rec("s6_progress", "phase=" + prog.phase + "|fraction=" + prog.fraction + "|size=" + store.bookState("b1")!!.chapterProgress.size)

        // s7 第二本书：跨书汇总
        store.updateBookQueue("b2", waitingCount = 3, runningIndices = setOf(5, 6))
        rec("s7_two_books", store.state.brief())

        // s8 clearRuntimeState：只保留有 paused/failed/message 的书
        store.markBookFailed("b1", "kept")
        store.clearRuntimeState()
        rec("s8_clear_runtime", "books=" + store.state.books.keys + "|" + store.state.brief())

        // s9 removeBook：移除后重算
        store.removeBook("b1")
        rec("s9_remove_book", "books=" + store.state.books.keys + "|" + store.state.brief())

        // s10 clear：空状态
        store.clear()
        rec("s10_clear", store.state.brief())

        // s11 CacheDownloadModels：常量 / 退避 / 默认值 / 枚举名 / fraction / 默认数据类
        rec("s11_models", "retryLimit=" + CACHE_DOWNLOAD_RETRY_LIMIT)
        rec("s11_models", "backoff=" + listOf(1, 2, 3, 0).joinToString(",") { cacheRetryBackoffMs(it).toString() })
        val reqDefault = CacheDownloadRequest("b1", ChapterSelection.Range(2, 4))
        val defaultRange = reqDefault.selection as ChapterSelection.Range
        rec("s11_models", "reqDefault=book:" + reqDefault.bookUrl + "|source:" + reqDefault.source + "|selection:" + defaultRange.start + "," + defaultRange.end)
        val reqBatch = CacheDownloadRequest("b2", ChapterSelection.Single(7), CacheDownloadSource.Batch)
        rec("s11_models", "reqBatch=book:" + reqBatch.bookUrl + "|source:" + reqBatch.source + "|single:" + (reqBatch.selection as ChapterSelection.Single).index)
        val reqIndices = CacheDownloadRequest("b3", ChapterSelection.Indices(linkedSetOf(2, 9, 4)), CacheDownloadSource.ReadPreload)
        rec("s11_models", "reqIndices=source:" + reqIndices.source + "|values:" + (reqIndices.selection as ChapterSelection.Indices).values.joinToString(","))
        rec("s11_models", "candidate=" + candidateStr(CacheDownloadCandidate("b1", 5)))
        rec("s11_models", "snapshot=" + CacheDownloadQueueSnapshot(4).waitingCount)
        rec("s11_models", "phaseContent=" + CacheChapterProgressPhase.CONTENT + "|phaseImages=" + CacheChapterProgressPhase.IMAGES)
        rec("s11_models", "fraction=" + fmtFraction(CacheChapterProgress(CacheChapterProgressPhase.CONTENT, 1, 4).fraction) + "," +
            fmtFraction(CacheChapterProgress(CacheChapterProgressPhase.IMAGES, 3, 4).fraction) + "," +
            fmtFraction(CacheChapterProgress(CacheChapterProgressPhase.CONTENT, 2, 0).fraction) + "," +
            fmtFraction(CacheChapterProgress(CacheChapterProgressPhase.CONTENT, 2, -3).fraction))
        rec("s11_models", "stateDefault=" + CacheDownloadState().brief())
        rec("s11_models", "bookDefault=" + bookBrief(CacheBookDownloadState("b9")))

        // s12 CacheDownloadQueue：Range 入队 / 取队 / 等待计数 / 耗尽
        run {
            val q = CacheDownloadQueue()
            q.enqueue(ChapterSelection.Range(2, 5))
            rec("s12_queue_range", "waiting=" + q.waitingCount())
            rec("s12_queue_range", "indices=" + intList(q.waitingIndices()))
            rec("s12_queue_range", "snapshot=" + q.snapshot().waitingCount)
            rec("s12_queue_range", "next1=" + candidateStr(q.next("b", emptySet())))
            rec("s12_queue_range", "waitingAfter=" + q.waitingCount())
            rec("s12_queue_range", "indicesAfter=" + intList(q.waitingIndices()))
            rec("s12_queue_range", "isWaiting=" + q.isWaiting(2) + "," + q.isWaiting(3) + "," + q.isWaiting(6))
            rec("s12_queue_range", "hasLaunchable=" + q.hasLaunchableChapter(emptySet()))
            val rest = mutableListOf<String>()
            while (true) {
                val c = q.next("b", emptySet()) ?: break
                rest.add(c.chapterIndex.toString())
            }
            rec("s12_queue_range", "drained=" + rest.joinToString(","))
            rec("s12_queue_range", "afterDrain=" + q.waitingCount() + "|" + q.waitingIndices().size + "|" + q.hasLaunchableChapter(emptySet()))
        }

        // s13 CacheDownloadQueue：显式 indices / Single / 请求来源对 explicitIndices 的影响
        run {
            val q = CacheDownloadQueue()
            q.enqueue(ChapterSelection.Indices(linkedSetOf(7, 3, 5)))
            rec("s13_queue_explicit", "waiting=" + q.waitingCount())
            rec("s13_queue_explicit", "indices=" + intList(q.waitingIndices()))
            rec("s13_queue_explicit", "explicitIndices=" + listOf(3, 5, 7, 9).joinToString(",") { q.isExplicitDownload(it).toString() })
            rec("s13_queue_explicit", "next1=" + candidateStr(q.next("b", emptySet())))
            rec("s13_queue_explicit", "next2=" + candidateStr(q.next("b", emptySet())))
            rec("s13_queue_explicit", "next3=" + candidateStr(q.next("b", emptySet())))
            rec("s13_queue_explicit", "next4=" + candidateStr(q.next("b", emptySet())))
            val q2 = CacheDownloadQueue()
            q2.enqueue(CacheDownloadRequest("b", ChapterSelection.Range(1, 2), CacheDownloadSource.Batch))
            q2.enqueue(CacheDownloadRequest("b", ChapterSelection.Single(5), CacheDownloadSource.ReadPreload))
            q2.enqueue(CacheDownloadRequest("b", ChapterSelection.Range(9, 10)))
            rec("s13_queue_explicit", "q2explicit=" + listOf(1, 2, 5, 9, 10).joinToString(",") { q2.isExplicitDownload(it).toString() })
            rec("s13_queue_explicit", "q2waiting=" + q2.waitingCount() + "|" + intList(q2.waitingIndices()))
        }

        // s14 CacheDownloadQueue：removeChapter 打孔与计数
        run {
            val q = CacheDownloadQueue()
            q.enqueue(ChapterSelection.Range(1, 6))
            rec("s14_queue_remove", "next1=" + candidateStr(q.next("b", emptySet())))
            rec("s14_queue_remove", "next2=" + candidateStr(q.next("b", emptySet())))
            rec("s14_queue_remove", "remove4=" + q.removeChapter(4))
            rec("s14_queue_remove", "remove1=" + q.removeChapter(1))
            rec("s14_queue_remove", "remove9=" + q.removeChapter(9))
            rec("s14_queue_remove", "waiting=" + q.waitingCount() + "|" + intList(q.waitingIndices()))
            rec("s14_queue_remove", "isWaiting=" + q.isWaiting(1) + "," + q.isWaiting(4) + "," + q.isWaiting(5) + "," + q.isWaiting(9))
            val rest = mutableListOf<String>()
            while (true) {
                val c = q.next("b", emptySet()) ?: break
                rest.add(c.chapterIndex.toString())
            }
            rec("s14_queue_remove", "drained=" + rest.joinToString(","))
        }

        // s15 CacheDownloadQueue：running 章节被挤到 indices 等待复核，再次请求已下发章节
        run {
            val q = CacheDownloadQueue()
            q.enqueue(ChapterSelection.Range(1, 4))
            rec("s15_queue_running", "next1=" + candidateStr(q.next("b", setOf(1))))
            rec("s15_queue_running", "waitingAfter1=" + q.waitingCount() + "|" + intList(q.waitingIndices()))
            rec("s15_queue_running", "next2=" + candidateStr(q.next("b", setOf(1))))
            rec("s15_queue_running", "next3=" + candidateStr(q.next("b", setOf(1))))
            rec("s15_queue_running", "next4=" + candidateStr(q.next("b", setOf(1))))
            rec("s15_queue_running", "launch=" + q.hasLaunchableChapter(setOf(1)) + "," + q.hasLaunchableChapter(setOf(1, 9)) + "," + q.hasLaunchableChapter(emptySet()))
            rec("s15_queue_running", "next5=" + candidateStr(q.next("b", emptySet())))
            rec("s15_queue_running", "waitingEnd=" + q.waitingCount() + "|" + intList(q.waitingIndices()))
            q.enqueue(ChapterSelection.Single(2))
            rec("s15_queue_running", "reenqueueEmitted=waiting:" + q.waitingCount() + "|" + intList(q.waitingIndices()) + "|next:" + candidateStr(q.next("b", emptySet())))
        }

        // s16 CacheDownloadQueue：prioritize 从 range 挖孔提到队首
        run {
            val q = CacheDownloadQueue()
            q.enqueue(ChapterSelection.Range(1, 5))
            rec("s16_queue_prioritize", "next1=" + candidateStr(q.next("b", emptySet())))
            q.prioritize(4)
            rec("s16_queue_prioritize", "afterPrioritize=" + intList(q.waitingIndices()) + "|waiting:" + q.waitingCount())
            rec("s16_queue_prioritize", "next2=" + candidateStr(q.next("b", emptySet())))
            rec("s16_queue_prioritize", "next3=" + candidateStr(q.next("b", emptySet())))
            rec("s16_queue_prioritize", "remaining=" + intList(q.waitingIndices()) + "|waiting:" + q.waitingCount())
            q.prioritize(1)
            rec("s16_queue_prioritize", "rePrioritizeEmitted=waiting:" + q.waitingCount() + "|" + intList(q.waitingIndices()) + "|next:" + candidateStr(q.next("b", emptySet())))
        }

        // s17 CacheDownloadQueue：clear 清全部状态；非法区间（end < start）不入队
        run {
            val q = CacheDownloadQueue()
            q.enqueue(CacheDownloadRequest("b", ChapterSelection.Range(2, 4), CacheDownloadSource.Manual))
            q.enqueue(ChapterSelection.Single(9))
            rec("s17_queue_clear", "before=" + q.waitingCount() + "|" + intList(q.waitingIndices()))
            q.clear()
            rec("s17_queue_clear", "afterClear=" + q.waitingCount() + "|" + intList(q.waitingIndices()) + "|next:" + candidateStr(q.next("b", emptySet())) + "|explicit:" + q.isExplicitDownload(2) + "|launch:" + q.hasLaunchableChapter(emptySet()))
            q.enqueue(ChapterSelection.Range(5, 4))
            rec("s17_queue_clear", "invalidRange=" + q.waitingCount() + "|" + q.snapshot().waitingCount + "|" + q.waitingIndices().size)
        }

        // s18 CacheDownloadQueue：多 Range 游标 FIFO 与 mergedPendingRanges 计数
        run {
            val q = CacheDownloadQueue()
            q.enqueue(ChapterSelection.Range(10, 12))
            q.enqueue(ChapterSelection.Range(1, 3))
            rec("s18_queue_multi_range", "waiting=" + q.waitingCount() + "|" + intList(q.waitingIndices()))
            rec("s18_queue_multi_range", "next1=" + candidateStr(q.next("b", emptySet())))
            rec("s18_queue_multi_range", "after1=waiting:" + q.waitingCount() + "|" + intList(q.waitingIndices()))
            rec("s18_queue_multi_range", "next2=" + candidateStr(q.next("b", emptySet())))
            rec("s18_queue_multi_range", "next3=" + candidateStr(q.next("b", emptySet())))
            rec("s18_queue_multi_range", "after3=waiting:" + q.waitingCount() + "|" + intList(q.waitingIndices()))
            rec("s18_queue_multi_range", "next4=" + candidateStr(q.next("b", emptySet())))
        }

        // s19 CacheDownloadAdmissionQueue：shouldQueue 判据
        run {
            val q = CacheDownloadAdmissionQueue(2)
            val rA = CacheDownloadRequest("a", ChapterSelection.Single(1))
            val rX = CacheDownloadRequest("x", ChapterSelection.Single(1))
            rec("s19_admission_should_queue", "empty=" + q.shouldQueue(rA, emptySet()))
            rec("s19_admission_should_queue", "below=" + q.shouldQueue(rA, setOf("x")))
            rec("s19_admission_should_queue", "fullOther=" + q.shouldQueue(rA, linkedSetOf("x", "y")))
            rec("s19_admission_should_queue", "fullActive=" + q.shouldQueue(rX, linkedSetOf("x", "y")))
            val q0 = CacheDownloadAdmissionQueue(0)
            rec("s19_admission_should_queue", "maxZero=" + q0.shouldQueue(rA, emptySet()))
            rec("s19_admission_should_queue", "size=" + q.size + "|empty:" + q.isEmpty())
        }

        // s20 CacheDownloadAdmissionQueue：pollReady 优先取 active 书、容量满返回 null、否则 FIFO
        run {
            val q = CacheDownloadAdmissionQueue(2)
            rec("s20_admission_poll_ready", "empty=" + reqBook(q.pollReady(emptySet())))
            q.add(CacheDownloadRequest("a", ChapterSelection.Single(1)))
            q.add(CacheDownloadRequest("b", ChapterSelection.Single(2)))
            q.add(CacheDownloadRequest("c", ChapterSelection.Single(3)))
            rec("s20_admission_poll_ready", "priority=" + reqBook(q.pollReady(setOf("b"))) + "|size:" + q.size)
            rec("s20_admission_poll_ready", "blockedByCapacity=" + reqBook(q.pollReady(linkedSetOf("x", "y"))) + "|size:" + q.size)
            rec("s20_admission_poll_ready", "fifo=" + reqBook(q.pollReady(setOf("x"))) + "|size:" + q.size)
            rec("s20_admission_poll_ready", "last=" + reqBook(q.pollReady(emptySet())) + "|size:" + q.size + "|empty:" + q.isEmpty())
            rec("s20_admission_poll_ready", "drained=" + reqBook(q.pollReady(emptySet())))
        }

        // s21 CacheDownloadAdmissionQueue：removeBook 全删、drainAll 取空、clear
        run {
            val q = CacheDownloadAdmissionQueue(3)
            q.add(CacheDownloadRequest("a", ChapterSelection.Single(1)))
            q.add(CacheDownloadRequest("b", ChapterSelection.Single(2)))
            q.add(CacheDownloadRequest("a", ChapterSelection.Single(3)))
            q.add(CacheDownloadRequest("c", ChapterSelection.Single(4)))
            rec("s21_admission_remove_drain", "removeA=" + q.removeBook("a") + "|size:" + q.size)
            rec("s21_admission_remove_drain", "removeZ=" + q.removeBook("zz") + "|size:" + q.size)
            val drained = q.drainAll()
            rec("s21_admission_remove_drain", "drained=" + drained.joinToString(",") { it.bookUrl + ":" + ((it.selection as ChapterSelection.Single).index) } + "|size:" + q.size + "|empty:" + q.isEmpty())
            rec("s21_admission_remove_drain", "drainAgain=" + q.drainAll().size)
            q.add(CacheDownloadRequest("d", ChapterSelection.Single(5)))
            q.clear()
            rec("s21_admission_remove_drain", "afterClear=size:" + q.size + "|empty:" + q.isEmpty())
        }

        // s22 ExplicitCacheBookFifo：ensure 去重 + moveToHead/moveToTail + 缺失书不改变顺序
        run {
            val f = ExplicitCacheBookFifo()
            rec("s22_fifo_ensure_move", "empty=size:" + f.size + "|empty:" + f.isEmpty() + "|head:" + strOrNull(f.headWhere { true }))
            f.ensure("a")
            f.ensure("b")
            f.ensure("a")
            rec("s22_fifo_ensure_move", "ensure=" + f.snapshot().joinToString(",") + "|size:" + f.size + "|contains:" + f.contains("a") + "," + f.contains("z"))
            f.ensure("c")
            f.moveToHead("c")
            rec("s22_fifo_ensure_move", "moveToHead=" + f.snapshot().joinToString(","))
            f.moveToTail("c")
            rec("s22_fifo_ensure_move", "moveToTail=" + f.snapshot().joinToString(","))
            f.moveToHead("zz")
            f.moveToTail("zz")
            rec("s22_fifo_ensure_move", "absent=" + f.snapshot().joinToString(","))
        }

        // s23 ExplicitCacheBookFifo：headWhere 谓词 + remove 返回值
        run {
            val f = ExplicitCacheBookFifo()
            f.ensure("a")
            f.ensure("b")
            f.ensure("c")
            rec("s23_fifo_head_where_remove", "headB=" + strOrNull(f.headWhere { it == "b" }))
            rec("s23_fifo_head_where_remove", "headNone=" + strOrNull(f.headWhere { it == "z" }))
            rec("s23_fifo_head_where_remove", "headFirst=" + strOrNull(f.headWhere { true }))
            rec("s23_fifo_head_where_remove", "removeB=" + f.remove("b") + "|removeBAgain=" + f.remove("b") + "|snapshot:" + f.snapshot().joinToString(","))
            rec("s23_fifo_head_where_remove", "removeAbsent=" + f.remove("zz") + "|size:" + f.size)
        }

        // s24 ExplicitCacheBookFifo：urlsBesides / snapshot 副本 / clear
        run {
            val f = ExplicitCacheBookFifo()
            f.ensure("a")
            f.ensure("b")
            f.ensure("c")
            rec("s24_fifo_urls_besides_clear", "besidesB=" + f.urlsBesides("b").joinToString(","))
            rec("s24_fifo_urls_besides_clear", "besidesZ=" + f.urlsBesides("zz").joinToString(","))
            rec("s24_fifo_urls_besides_clear", "snapshotCopy=" + f.snapshot().joinToString(","))
            f.clear()
            rec("s24_fifo_urls_besides_clear", "cleared=size:" + f.size + "|empty:" + f.isEmpty() + "|contains:" + f.contains("a") + "|snapshot:" + f.snapshot().size)
        }

        println(render())
    }
}
