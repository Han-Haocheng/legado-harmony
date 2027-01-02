package io.legado.app

import android.app.Application
import android.content.Context
import android.content.Intent
import android.net.Uri
import io.legado.app.base.BaseRuleEvent
import io.legado.app.base.BaseRuleViewModel
import io.legado.app.constant.EventBus
import io.legado.app.data.entities.Book
import io.legado.app.data.entities.BookChapter
import io.legado.app.data.repository.UploadRepository
import io.legado.app.domain.gateway.BookSourceCheckFailure
import io.legado.app.domain.gateway.BookSourceCheckGateway
import io.legado.app.domain.gateway.BookSourceCheckResult
import io.legado.app.domain.gateway.BookSourceCheckState
import io.legado.app.domain.gateway.BookSourceCheckStatus
import io.legado.app.domain.model.PlaybackCapsuleSource
import io.legado.app.domain.model.PlaybackCapsuleState
import io.legado.app.domain.model.readaloud.ReadAloudPlaybackInfo
import io.legado.app.domain.model.readaloud.ReadAloudSessionState
import io.legado.app.domain.model.readaloud.ReadAloudSessionStatus
import io.legado.app.domain.usecase.StartBookSourceCheckUseCase
import io.legado.app.model.AudioPlay
import io.legado.app.model.ReadAloud
import io.legado.app.model.ReadAloudBookSession
import io.legado.app.model.ReadAloudSessionStore
import io.legado.app.service.AudioPlayService
import io.legado.app.service.BaseReadAloudService
import io.legado.app.service.BookSourceCheckService
import io.legado.app.service.playback.PlaybackCapsuleGatewayAdapter
import io.legado.app.ui.widget.components.importComponents.BaseImportUiState
import io.legado.app.ui.widget.components.list.ListUiState
import io.legado.app.ui.widget.components.list.SelectableItem
import com.jeremyliao.liveeventbus.LiveEventBus
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.FlowCollector
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import org.koin.core.context.GlobalContext
import probe.Probe
import java.util.Locale

/**
 * cases/misc-m5a-logic-roots/harness/Main.kt —— 其余逻辑根批 M-5a（#749）：
 * BookSourceCheckService / PlaybackCapsuleGatewayAdapter / BaseRuleViewModel。
 * 直接引用 pin commit 的上游 Kotlin 真身 + 纯 Kotlin 依赖（PlaybackCapsuleState/BookSourceCheckGateway/
 * BookSourceCheckUseCases/IntentData/ImportState/ListUiState/EventBus/Status/AppConst），
 * 平台边界只经 manual-extractions 的桩；与产品 src/scenarios.ts 逐场景同构。
 */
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

    private fun flushEvents(s: String) {
        for (e in Probe.events) rec(s, e)
        Probe.events.clear()
    }

    private fun capsuleLine(label: String, st: PlaybackCapsuleState): String {
        val source = if (st.source == null) "null" else st.source!!.name
        val cover = if (st.coverPath == null) "null" else st.coverPath
        val origin = if (st.sourceOrigin == null) "null" else st.sourceOrigin
        return label + ":source=" + source + ",bookUrl=" + st.bookUrl + ",bookName=" + st.bookName +
            ",author=" + st.author + ",coverPath=" + cover + ",sourceOrigin=" + origin +
            ",isPaused=" + st.isPaused + ",progress=" + String.format(Locale.ROOT, "%.4f", st.progress) +
            ",inBookshelf=" + st.inBookshelf + ",chapterTitle=" + st.chapterTitle +
            ",chapterIndex=" + st.chapterIndex
    }

    private class FakeGateway : BookSourceCheckGateway {
        val flow = MutableStateFlow(BookSourceCheckState())
        override val state: StateFlow<BookSourceCheckState> get() = flow
        var onCheck: () -> Unit = {}
        override suspend fun check(sourceIds: Set<String>, keyword: String) {
            Probe.record("useCase.check:ids=" + sourceIds.sorted().joinToString(",") + ",keyword=" + keyword)
            onCheck()
        }
    }

    private fun newCheckService(gateway: FakeGateway): BookSourceCheckService {
        val useCase = StartBookSourceCheckUseCase(gateway)
        GlobalContext.get().clear()
        GlobalContext.get().register(BookSourceCheckGateway::class, gateway)
        GlobalContext.get().register(StartBookSourceCheckUseCase::class, useCase)
        return BookSourceCheckService()
    }

    private class CaptureContext : Context() {
        var lastIntent: Intent? = null
        override fun startForegroundService(intent: Intent) {
            lastIntent = intent
            super.startForegroundService(intent)
        }
        override fun startService(intent: Intent) {
            lastIntent = intent
            super.startService(intent)
        }
    }

    data class RuleEntity(val id: String, val name: String, val group: String, val value: Int)

    class RuleItem(override val id: String, val entity: RuleEntity) : SelectableItem<String>

    class RuleListState(
        override val items: List<RuleItem>,
        override val selectedIds: Set<Any>,
        override val searchKey: String,
        override val isSearch: Boolean,
        override val isLoading: Boolean,
    ) : ListUiState<RuleItem>

    private class FakeRuleVm(
        private val dataFlow: MutableStateFlow<List<RuleEntity>>,
        initialState: RuleListState,
        uploadRepository: UploadRepository? = null,
    ) : BaseRuleViewModel<RuleItem, RuleEntity, String, RuleListState>(Application(), initialState, uploadRepository) {
        var oldRules: Map<String, RuleEntity> = emptyMap()
        var parseHandler: (String) -> List<RuleEntity> = { emptyList() }
        var generateHandler: (List<RuleEntity>) -> String = { entities ->
            entities.joinToString(";") { it.id + ":" + it.value }
        }
        var generateFail: Boolean = false
        var onParse: () -> Unit = {}

        override val rawDataFlow: Flow<List<RuleEntity>> get() = dataFlow

        override fun filterData(data: List<RuleEntity>, key: String): List<RuleEntity> =
            data.filter { it.name.contains(key) || it.group == key }

        override fun composeUiState(
            items: List<RuleItem>,
            selectedIds: Set<String>,
            isSearch: Boolean,
            isUploading: Boolean,
            importState: BaseImportUiState<RuleEntity>,
        ): RuleListState = RuleListState(items, selectedIds, "", isSearch, isUploading)

        override fun RuleEntity.toUiItem(): RuleItem = RuleItem(this.id, this)

        override suspend fun generateJson(entities: List<RuleEntity>): String {
            if (generateFail) throw IllegalStateException("gen boom")
            return generateHandler(entities)
        }

        override fun parseImportRules(text: String): List<RuleEntity> {
            onParse()
            return parseHandler(text)
        }

        override fun hasChanged(newRule: RuleEntity, oldRule: RuleEntity): Boolean =
            newRule.value != oldRule.value

        override suspend fun findOldRule(newRule: RuleEntity): RuleEntity? = oldRules[newRule.id]

        override fun saveImportedRules() {
        }

        override fun ruleItemToEntity(item: RuleItem): RuleEntity = item.entity

        fun uploadingProbe(): Boolean = _isUploading.value
    }

    private class FakeUploadRepo : UploadRepository {
        var fail: Boolean = false
        var result: String = "https://upload.example/abc"
        var vm: FakeRuleVm? = null
        override suspend fun upload(fileName: String, file: Any, contentType: String): String {
            Probe.record("upload:" + fileName + ":" + contentType + ":" + file.toString())
            Probe.record("duringUpload.uploading=" + vm?.uploadingProbe())
            if (fail) throw IllegalStateException("upload boom")
            return result
        }
    }

    private fun importKind(state: BaseImportUiState<*>): String = when (state) {
        is BaseImportUiState.Idle -> "Idle"
        is BaseImportUiState.Loading -> "Loading"
        is BaseImportUiState.Success -> "Success"
        is BaseImportUiState.Error -> "Error:" + state.msg
    }

    private fun ruleLine(label: String, vm: FakeRuleVm): String {
        val st = vm.uiState.value
        val selected = st.selectedIds.map { it.toString() }.sorted().joinToString(",")
        val ids = st.items.joinToString(",") { it.id }
        return label + ":items=" + ids + ",selected=" + selected + ",search=" + st.isSearch +
            ",uploading=" + st.isLoading + ",import=" + importKind(vm.importState.value)
    }

    private fun itemLines(importState: BaseImportUiState<RuleEntity>): String {
        val success = importState as? BaseImportUiState.Success<RuleEntity>
        if (success == null) return "kind=" + importKind(importState)
        val parts = mutableListOf<String>()
        for (item in success.items) {
            parts.add(
                item.data.id + ":" + item.status + ":sel=" + item.isSelected +
                    ":old=" + (item.oldData?.id ?: "null") +
                    ":oldValue=" + (item.oldData?.value?.toString() ?: "null") +
                    ":value=" + item.data.value
            )
        }
        return "kind=" + importKind(importState) + ",source=" + success.source +
            ",version=" + success.version + ",items=" + parts.joinToString("|")
    }

    private fun eventLines(vm: FakeRuleVm): String {
        val out = mutableListOf<String>()
        vm.events.collect(object : FlowCollector<BaseRuleEvent> {
            override fun emit(value: BaseRuleEvent) {
                when (value) {
                    is BaseRuleEvent.ShowSnackbar -> out.add(
                        "snackbar:" + value.message + "|action=" + (value.actionLabel ?: "null") +
                            "|url=" + (value.url ?: "null")
                    )
                }
            }
        })
        return out.joinToString("||")
    }

    private fun initialRuleState(): RuleListState =
        RuleListState(emptyList(), emptySet(), "", false, false)

    @JvmStatic
    fun main(args: Array<String>) {
        val e1 = RuleEntity("r1", "alpha", "g1", 1)
        val e2 = RuleEntity("r2", "beta", "g1", 2)
        val e3 = RuleEntity("r3", "gamma", "g2", 3)

        // ---------------- BookSourceCheckService ----------------
        run {
            val s = "s01_service_create_idle"
            Probe.reset()
            LiveEventBus.clear()
            val service = newCheckService(FakeGateway())
            service.onCreate()
            flushEvents(s)
        }
        run {
            val s = "s02_service_create_running_state"
            Probe.reset()
            LiveEventBus.clear()
            val gateway = FakeGateway()
            gateway.flow.value = BookSourceCheckState(
                isRunning = true, total = 10, completed = 3, currentSourceName = "源A"
            )
            val service = newCheckService(gateway)
            service.onCreate()
            flushEvents(s)
        }
        run {
            val s = "s03_service_start_completed"
            Probe.reset()
            LiveEventBus.clear()
            val gateway = FakeGateway()
            gateway.onCheck = {
                gateway.flow.value = BookSourceCheckState(
                    isRunning = false, total = 2, completed = 2, currentSourceName = "",
                    results = mapOf(
                        "s1" to BookSourceCheckResult(BookSourceCheckStatus.Succeeded),
                        "s2" to BookSourceCheckResult(BookSourceCheckStatus.Failed, BookSourceCheckFailure.CheckFailed),
                    ),
                )
            }
            val service = newCheckService(gateway)
            service.onCreate()
            flushEvents(s)
            val context = CaptureContext()
            BookSourceCheckService.start(context, setOf("s2", "s1"), "kw")
            flushEvents(s)
            val ret = service.onStartCommand(context.lastIntent, 0, 1)
            flushEvents(s)
            rec(s, "return=" + ret)
        }
        run {
            val s = "s04_service_start_cancelled"
            Probe.reset()
            LiveEventBus.clear()
            val gateway = FakeGateway()
            gateway.onCheck = {
                gateway.flow.value = BookSourceCheckState(
                    isRunning = false, total = 3, completed = 3,
                    results = mapOf(
                        "s1" to BookSourceCheckResult(BookSourceCheckStatus.Succeeded),
                        "s2" to BookSourceCheckResult(BookSourceCheckStatus.Succeeded),
                        "s3" to BookSourceCheckResult(BookSourceCheckStatus.Cancelled),
                    ),
                )
            }
            val service = newCheckService(gateway)
            service.onCreate()
            flushEvents(s)
            val context = CaptureContext()
            BookSourceCheckService.start(context, setOf("s1", "s2", "s3"), "a b")
            flushEvents(s)
            val ret = service.onStartCommand(context.lastIntent, 0, 1)
            flushEvents(s)
            rec(s, "return=" + ret)
        }
        run {
            val s = "s05_service_start_missing_request"
            Probe.reset()
            LiveEventBus.clear()
            val service = newCheckService(FakeGateway())
            service.onCreate()
            flushEvents(s)
            val ret1 = service.onStartCommand(Intent("start").putExtra("bookSourceCheckRequestKey", "missing-key"), 0, 1)
            flushEvents(s)
            rec(s, "missing.return=" + ret1)
            val ret2 = service.onStartCommand(null, 0, 2)
            flushEvents(s)
            rec(s, "null.return=" + ret2)
        }
        run {
            val s = "s06_service_start_ignored_when_running"
            Probe.reset()
            LiveEventBus.clear()
            val gateway = FakeGateway()
            gateway.flow.value = BookSourceCheckState(
                isRunning = true, total = 5, completed = 1, currentSourceName = "源B"
            )
            val service = newCheckService(gateway)
            service.onCreate()
            flushEvents(s)
            val context = CaptureContext()
            BookSourceCheckService.start(context, setOf("s1"), "kw")
            flushEvents(s)
            val ret = service.onStartCommand(context.lastIntent, 0, 1)
            flushEvents(s)
            rec(s, "return=" + ret)
        }
        run {
            val s = "s07_service_stop_action"
            Probe.reset()
            LiveEventBus.clear()
            val service = newCheckService(FakeGateway())
            service.onCreate()
            flushEvents(s)
            val ret1 = service.onStartCommand(Intent("stop"), 0, 1)
            flushEvents(s)
            rec(s, "stop.return=" + ret1)
            val ret2 = service.onStartCommand(Intent("unknown"), 0, 2)
            flushEvents(s)
            rec(s, "unknown.return=" + ret2)
        }
        run {
            val s = "s08_service_destroy"
            Probe.reset()
            LiveEventBus.clear()
            val service = newCheckService(FakeGateway())
            service.onCreate()
            flushEvents(s)
            service.onDestroy()
            flushEvents(s)
            val gateway2 = FakeGateway()
            gateway2.onCheck = {
                gateway2.flow.value = BookSourceCheckState(
                    isRunning = false, total = 1, completed = 1,
                    results = mapOf("a" to BookSourceCheckResult(BookSourceCheckStatus.Succeeded)),
                )
            }
            val service2 = newCheckService(gateway2)
            service2.onCreate()
            flushEvents(s)
            val context = CaptureContext()
            BookSourceCheckService.start(context, setOf("a"), "")
            flushEvents(s)
            service2.onStartCommand(context.lastIntent, 0, 1)
            flushEvents(s)
            service2.onDestroy()
            flushEvents(s)
        }

        // ---------------- PlaybackCapsuleGatewayAdapter ----------------
        run {
            val s = "s09_capsule_readaloud_projection"
            Probe.reset()
            LiveEventBus.clear()
            BaseReadAloudService.isRun = false
            BaseReadAloudService.pause = false
            AudioPlayService.isRun = false
            AudioPlay.book = null
            ReadAloud.bookSession = ReadAloudBookSession(null)
            val store = ReadAloudSessionStore()
            val adapter = PlaybackCapsuleGatewayAdapter(Application(), store)
            BaseReadAloudService.isRun = true
            ReadAloud.bookSession = ReadAloudBookSession(
                Book("ra-url", "朗读书", "作者甲", "originRA", coverUrl = "cover.png")
            )
            store.setState(
                ReadAloudSessionState(
                    status = ReadAloudSessionStatus.Paused,
                    playback = ReadAloudPlaybackInfo("第一章", 2, 50, 200),
                )
            )
            LiveEventBus.post(EventBus.ALOUD_STATE, 0)
            rec(s, capsuleLine("initial", adapter.state.value))
            store.setState(
                ReadAloudSessionState(
                    status = ReadAloudSessionStatus.Playing,
                    playback = ReadAloudPlaybackInfo("第一章", 2, 50, 200),
                )
            )
            rec(s, capsuleLine("playing", adapter.state.value))
            store.setState(
                ReadAloudSessionState(
                    status = ReadAloudSessionStatus.Paused,
                    playback = ReadAloudPlaybackInfo("第二章", 3, 300, 200),
                )
            )
            rec(s, capsuleLine("clampHigh", adapter.state.value))
            store.setState(
                ReadAloudSessionState(
                    status = ReadAloudSessionStatus.Paused,
                    playback = ReadAloudPlaybackInfo("第二章", 3, 5, 0),
                )
            )
            rec(s, capsuleLine("clampZeroLen", adapter.state.value))
            store.setState(
                ReadAloudSessionState(
                    status = ReadAloudSessionStatus.Paused,
                    playback = ReadAloudPlaybackInfo("第二章", 3, -5, 100),
                )
            )
            rec(s, capsuleLine("clampLow", adapter.state.value))
        }
        run {
            val s = "s10_capsule_audio_book_projection"
            Probe.reset()
            LiveEventBus.clear()
            BaseReadAloudService.isRun = false
            BaseReadAloudService.pause = true
            ReadAloud.bookSession = ReadAloudBookSession(null)
            AudioPlayService.isRun = false
            AudioPlay.book = Book("ab-url", "听书书", "作者乙", "originAB", coverUrl = null, customCoverUrl = "cc.png")
            AudioPlay.status = 0
            AudioPlay.durChapterPos = 50
            AudioPlay.durAudioSize = 200
            AudioPlay.inBookshelf = true
            AudioPlay.durChapter = BookChapter("ab-url", 3, "第三章")
            AudioPlay.durChapterIndex = 3
            val store = ReadAloudSessionStore()
            val adapter = PlaybackCapsuleGatewayAdapter(Application(), store)
            rec(s, capsuleLine("initial", adapter.state.value))
            adapter.prepareAudioBook("ab-url")
            rec(s, capsuleLine("prepared", adapter.state.value))
            AudioPlay.status = 1
            adapter.setSessionAvailable(PlaybackCapsuleSource.AudioBook, true)
            rec(s, capsuleLine("availablePlaying", adapter.state.value))
            AudioPlay.status = 3
            LiveEventBus.post(EventBus.AUDIO_STATE, 3)
            rec(s, capsuleLine("pausedStatus", adapter.state.value))
            AudioPlay.durChapter = BookChapter("other-url", 4, "第四章")
            AudioPlay.durChapterIndex = 4
            LiveEventBus.post(EventBus.AUDIO_STATE, 3)
            rec(s, capsuleLine("chapterMismatch", adapter.state.value))
            AudioPlay.status = 0
            adapter.setSessionAvailable(PlaybackCapsuleSource.AudioBook, false)
            rec(s, capsuleLine("unavailable", adapter.state.value))
            adapter.prepareAudioBook("ab-url")
            rec(s, capsuleLine("reprepared", adapter.state.value))
            AudioPlay.book = Book("ab3", "听书三", "作者丙", "originC", coverUrl = "plain.png", customCoverUrl = null)
            LiveEventBus.post(EventBus.AUDIO_STATE, 0)
            rec(s, capsuleLine("staleRetained", adapter.state.value))
            adapter.setSessionAvailable(PlaybackCapsuleSource.AudioBook, true)
            rec(s, capsuleLine("newBookAvailable", adapter.state.value))
            flushEvents(s)
        }
        run {
            val s = "s11_capsule_prepared_availability_flow"
            Probe.reset()
            LiveEventBus.clear()
            BaseReadAloudService.isRun = false
            ReadAloud.bookSession = ReadAloudBookSession(null)
            AudioPlayService.isRun = true
            AudioPlay.book = Book("ab-url", "听书书", "作者乙", "originAB", coverUrl = "c1.png")
            AudioPlay.status = 1
            AudioPlay.durChapterPos = 25
            AudioPlay.durAudioSize = 100
            AudioPlay.inBookshelf = false
            AudioPlay.durChapter = null
            AudioPlay.durChapterIndex = 0
            val store = ReadAloudSessionStore()
            val adapter = PlaybackCapsuleGatewayAdapter(Application(), store)
            rec(s, capsuleLine("initRunning", adapter.state.value))
            adapter.prepareAudioBook("ab-url")
            rec(s, capsuleLine("preparedSame", adapter.state.value))
            adapter.setSessionAvailable(PlaybackCapsuleSource.AudioBook, false)
            rec(s, capsuleLine("afterFalse", adapter.state.value))
            adapter.prepareAudioBook("ab-url")
            rec(s, capsuleLine("reprepare", adapter.state.value))
            adapter.setSessionAvailable(PlaybackCapsuleSource.AudioBook, true)
            rec(s, capsuleLine("available", adapter.state.value))
            AudioPlay.book = Book("ab-new", "听书新", "作者丁", "originNEW", coverUrl = "c2.png")
            adapter.setSessionAvailable(PlaybackCapsuleSource.AudioBook, true)
            rec(s, capsuleLine("noEmitStale", adapter.state.value))
            LiveEventBus.post(EventBus.AUDIO_STATE, 1)
            rec(s, capsuleLine("afterEvent", adapter.state.value))
            adapter.setSessionAvailable(PlaybackCapsuleSource.AudioBook, false)
            rec(s, capsuleLine("mismatchPrepared", adapter.state.value))
        }
        run {
            val s = "s12_capsule_select_and_fade"
            Probe.reset()
            LiveEventBus.clear()
            BaseReadAloudService.isRun = true
            BaseReadAloudService.pause = false
            AudioPlayService.isRun = true
            ReadAloud.bookSession = ReadAloudBookSession(
                Book("ra-url", "朗读书", "作者甲", "originRA", coverUrl = "ra.png")
            )
            AudioPlay.book = Book("ab-url", "听书书", "作者乙", "originAB", coverUrl = "ab.png")
            AudioPlay.status = 1
            AudioPlay.durChapterPos = 50
            AudioPlay.durAudioSize = 200
            AudioPlay.inBookshelf = true
            AudioPlay.durChapter = null
            AudioPlay.durChapterIndex = 5
            val store = ReadAloudSessionStore()
            store.setState(
                ReadAloudSessionState(
                    status = ReadAloudSessionStatus.Playing,
                    playback = ReadAloudPlaybackInfo("朗读章", 1, 25, 100),
                )
            )
            val adapter = PlaybackCapsuleGatewayAdapter(Application(), store)
            rec(s, capsuleLine("bothPlaying", adapter.state.value))
            store.setState(
                ReadAloudSessionState(
                    status = ReadAloudSessionStatus.Paused,
                    playback = ReadAloudPlaybackInfo("朗读章", 1, 25, 100),
                )
            )
            LiveEventBus.post(EventBus.AUDIO_STATE, 1)
            rec(s, capsuleLine("audioPlaying", adapter.state.value))
            AudioPlay.status = 3
            LiveEventBus.post(EventBus.AUDIO_STATE, 3)
            rec(s, capsuleLine("bothPausedKeepCurrent", adapter.state.value))
            BaseReadAloudService.isRun = false
            LiveEventBus.post(EventBus.ALOUD_STATE, 3)
            rec(s, capsuleLine("readAloudStopped", adapter.state.value))
            adapter.setSessionAvailable(PlaybackCapsuleSource.AudioBook, false)
            rec(s, capsuleLine("fadeOut", adapter.state.value))
            adapter.prepareAudioBook("ab-url")
            rec(s, capsuleLine("reprepared", adapter.state.value))
        }
        run {
            val s = "s13_capsule_toggle_and_stop"
            Probe.reset()
            LiveEventBus.clear()
            BaseReadAloudService.isRun = false
            BaseReadAloudService.pause = false
            ReadAloud.bookSession = ReadAloudBookSession(null)
            AudioPlayService.isRun = false
            AudioPlay.book = null
            val store = ReadAloudSessionStore()
            val adapter = PlaybackCapsuleGatewayAdapter(Application(), store)
            BaseReadAloudService.isRun = true
            BaseReadAloudService.pause = false
            ReadAloud.bookSession = ReadAloudBookSession(
                Book("ra-url", "朗读书", "作者甲", "originRA")
            )
            store.setState(
                ReadAloudSessionState(
                    status = ReadAloudSessionStatus.Playing,
                    playback = ReadAloudPlaybackInfo("第一章", 2, 0, 100),
                )
            )
            rec(s, capsuleLine("ra", adapter.state.value))
            adapter.togglePause(PlaybackCapsuleSource.ReadAloud)
            flushEvents(s)
            BaseReadAloudService.pause = true
            adapter.togglePause(PlaybackCapsuleSource.ReadAloud)
            flushEvents(s)
            adapter.togglePause(PlaybackCapsuleSource.AudioBook)
            rec(s, "toggleWrongSource.events=" + Probe.events.size)
            Probe.events.clear()
            adapter.stop(PlaybackCapsuleSource.AudioBook)
            rec(s, "stopWrongSource.events=" + Probe.events.size)
            Probe.events.clear()
            adapter.stop(PlaybackCapsuleSource.ReadAloud)
            flushEvents(s)

            Probe.reset()
            LiveEventBus.clear()
            BaseReadAloudService.isRun = false
            ReadAloud.bookSession = ReadAloudBookSession(null)
            AudioPlayService.isRun = false
            AudioPlay.book = Book("ab-url", "听书书", "作者乙", "originAB")
            AudioPlay.status = 1
            AudioPlay.durChapterPos = 50
            AudioPlay.durAudioSize = 200
            AudioPlay.inBookshelf = true
            AudioPlay.durChapter = null
            AudioPlay.durChapterIndex = 7
            val store2 = ReadAloudSessionStore()
            val adapter2 = PlaybackCapsuleGatewayAdapter(Application(), store2)
            adapter2.prepareAudioBook("ab-url")
            rec(s, capsuleLine("abPrepared", adapter2.state.value))
            adapter2.togglePause(PlaybackCapsuleSource.AudioBook)
            flushEvents(s)
            adapter2.setSessionAvailable(PlaybackCapsuleSource.AudioBook, true)
            rec(s, capsuleLine("abAvailable", adapter2.state.value))
            adapter2.togglePause(PlaybackCapsuleSource.AudioBook)
            flushEvents(s)
            AudioPlayService.isRun = true
            adapter2.togglePause(PlaybackCapsuleSource.AudioBook)
            flushEvents(s)
            AudioPlay.status = 3
            adapter2.togglePause(PlaybackCapsuleSource.AudioBook)
            flushEvents(s)
            AudioPlay.status = 0
            AudioPlayService.isRun = false
            adapter2.togglePause(PlaybackCapsuleSource.AudioBook)
            flushEvents(s)
            adapter2.stop(PlaybackCapsuleSource.AudioBook)
            flushEvents(s)
            rec(s, capsuleLine("abStopped", adapter2.state.value))
            adapter2.togglePause(PlaybackCapsuleSource.AudioBook)
            rec(s, "postStopToggle.events=" + Probe.events.size)
            Probe.events.clear()
        }

        // ---------------- BaseRuleViewModel ----------------
        run {
            val s = "s14_rule_ui_state_filter_search_select"
            Probe.reset()
            LiveEventBus.clear()
            val data = MutableStateFlow(listOf(e1, e2, e3))
            val vm = FakeRuleVm(data, initialRuleState())
            rec(s, ruleLine("initial", vm))
            vm.setSearchKey("alp")
            rec(s, ruleLine("search_alp", vm))
            vm.setSearchKey(null)
            rec(s, ruleLine("search_null", vm))
            vm.setGroupFilter("g2")
            rec(s, ruleLine("group_g2", vm))
            vm.setGroupFilter(null)
            rec(s, ruleLine("group_null", vm))
            vm.setSearchMode(true)
            rec(s, ruleLine("searchMode_true", vm))
            vm.setSearchKey("beta")
            rec(s, ruleLine("search_beta", vm))
            vm.setSearchMode(false)
            rec(s, ruleLine("searchMode_false_clears_key", vm))
            vm.toggleSelection("r1")
            rec(s, ruleLine("toggle_r1", vm))
            vm.toggleSelection("r2")
            rec(s, ruleLine("toggle_r2", vm))
            vm.toggleSelection("r1")
            rec(s, ruleLine("toggle_r1_again", vm))
            vm.setSelection(setOf("r3"))
            rec(s, ruleLine("setSelection_r3", vm))
            vm.moveItemInList(0, 2)
            rec(s, ruleLine("move_0_to_2", vm))
            vm.setSearchKey("ga")
            rec(s, ruleLine("search_ga_resets_local", vm))
            vm.moveItemInList(0, 1)
            rec(s, ruleLine("move_invalid_out_of_range", vm))
            vm.moveItemInList(-1, 0)
            rec(s, ruleLine("move_invalid_negative", vm))
            vm.setSearchKey(null)
            data.value = listOf(e3, e1)
            rec(s, ruleLine("data_updated", vm))
        }
        run {
            val s = "s15_rule_import_state_machine"
            Probe.reset()
            LiveEventBus.clear()
            val data = MutableStateFlow(listOf(e1, e2, e3))
            val vm = FakeRuleVm(data, initialRuleState())
            vm.oldRules = mapOf(
                "r1" to RuleEntity("r1", "alpha", "g1", 1),
                "r2" to RuleEntity("r2", "beta-old", "g1", 20),
            )
            vm.parseHandler = { _ -> listOf(e1, e2, e3) }
            vm.onParse = { rec(s, "duringParse.import=" + importKind(vm.importState.value)) }
            vm.importSource("plain-json")
            rec(s, itemLines(vm.importState.value))
            rec(s, "afterImport.ui=" + ruleLine("", vm))
            vm.toggleImportSelection(0)
            rec(s, itemLines(vm.importState.value))
            vm.toggleImportAll(false)
            rec(s, itemLines(vm.importState.value))
            vm.toggleImportAll(true)
            rec(s, itemLines(vm.importState.value))
            vm.updateImportItem(1, RuleEntity("r2", "beta", "g1", 22))
            rec(s, itemLines(vm.importState.value))
            vm.updateImportItem(5, e1)
            rec(s, itemLines(vm.importState.value))
            vm.updateImportItem(-1, e1)
            rec(s, itemLines(vm.importState.value))
            vm.cancelImport()
            rec(s, "afterCancel.import=" + importKind(vm.importState.value))
            vm.parseHandler = { _ -> throw IllegalStateException("bad json") }
            vm.importSource("  bad  ")
            rec(s, itemLines(vm.importState.value))
            vm.parseHandler = { _ -> listOf(e1) }
            vm.oldRules = emptyMap()
            Probe.events.clear()
            Probe.httpResponse = "[rules]"
            vm.importSource("https://example.com/rules.json#requestWithoutUA")
            flushEvents(s)
            rec(s, itemLines(vm.importState.value))
            Probe.events.clear()
            vm.importSource("HTTPS://example.com/plain.json")
            flushEvents(s)
            rec(s, itemLines(vm.importState.value))
            Probe.events.clear()
            Probe.uriText = "[uri-rules]"
            vm.importSource("content://rules/1")
            flushEvents(s)
            rec(s, itemLines(vm.importState.value))
            Probe.events.clear()
            Probe.uriText = "[file-rules]"
            vm.importSource("file:///tmp/rules.json")
            flushEvents(s)
            rec(s, itemLines(vm.importState.value))
        }
        run {
            val s = "s16_rule_export_upload"
            Probe.reset()
            LiveEventBus.clear()
            val data = MutableStateFlow(listOf(e1, e2, e3))
            val repo = FakeUploadRepo()
            val vm = FakeRuleVm(data, initialRuleState(), repo)
            repo.vm = vm
            vm.generateHandler = { entities -> "JSON[" + entities.joinToString(",") { it.id + ":" + it.value } + "]" }
            Probe.events.clear()
            vm.exportToUri(Uri("content://export/out"), vm.uiState.value.items, setOf("r2"))
            flushEvents(s)
            rec(s, "written=" + Probe.lastWritten)
            rec(s, "events=" + eventLines(vm))
            vm.exportToUri(Uri("content://export/out2"), vm.uiState.value.items, emptySet())
            rec(s, "emptySelection.probeEvents=" + Probe.events.size)
            Probe.events.clear()
            rec(s, "emptySelection.events=" + eventLines(vm))
            vm.exportToUri(Uri("content://export/out3"), vm.uiState.value.items, setOf("nope"))
            Probe.events.clear()
            rec(s, "unknownSelection.events=" + eventLines(vm))
            Probe.refuseOutputStream = true
            vm.exportToUri(Uri("content://export/out4"), vm.uiState.value.items, setOf("r1"))
            flushEvents(s)
            Probe.refuseOutputStream = false
            rec(s, "refusedStream.events=" + eventLines(vm))
            vm.generateFail = true
            Probe.events.clear()
            vm.exportToUri(Uri("content://export/out5"), vm.uiState.value.items, setOf("r1"))
            flushEvents(s)
            rec(s, "generateFail.probeEvents=" + Probe.events.size)
            Probe.events.clear()
            rec(s, "generateFail.events=" + eventLines(vm))
            vm.generateFail = false
            Probe.events.clear()
            vm.uploadSelectedRules(emptySet(), vm.uiState.value.items)
            flushEvents(s)
            rec(s, "upload_emptySelection.events=" + eventLines(vm))
            rec(s, ruleLine("upload_emptySelection.ui", vm))
            Probe.events.clear()
            vm.uploadSelectedRules(setOf("r1", "r3"), vm.uiState.value.items)
            flushEvents(s)
            rec(s, "upload_ok.events=" + eventLines(vm))
            rec(s, ruleLine("upload_ok.ui", vm))
            Probe.events.clear()
            vm.uploadSelectedRules(setOf("nope"), vm.uiState.value.items)
            flushEvents(s)
            rec(s, "upload_noMatchingRule.events=" + eventLines(vm))
            Probe.events.clear()
            repo.fail = true
            vm.uploadSelectedRules(setOf("r1"), vm.uiState.value.items)
            flushEvents(s)
            rec(s, "upload_fail.events=" + eventLines(vm))
            rec(s, ruleLine("upload_fail.ui", vm))
            repo.fail = false
            val vmNoRepo = FakeRuleVm(data, initialRuleState(), null)
            Probe.events.clear()
            vmNoRepo.uploadSelectedRules(setOf("r1"), vmNoRepo.uiState.value.items)
            flushEvents(s)
            rec(s, "upload_noRepo.events=" + eventLines(vmNoRepo))
        }

        println(render())
    }
}
