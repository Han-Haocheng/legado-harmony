package io.legado.app.domain.usecase

import android.content.ContentResolver
import android.content.Context
import android.net.Uri
import io.legado.app.data.entities.AiArtifact
import io.legado.app.data.entities.Book
import io.legado.app.data.entities.BookShelfItem
import io.legado.app.data.repository.BookRepository
import io.legado.app.domain.gateway.AiArtifactGateway
import io.legado.app.domain.gateway.AiProfileGateway
import io.legado.app.domain.gateway.AiStreamEvent
import io.legado.app.domain.gateway.AiTextGateway
import io.legado.app.domain.gateway.AiToolGateway
import io.legado.app.domain.gateway.BookCacheDownloadGateway
import io.legado.app.domain.gateway.BookshelfAutoGroupGateway
import io.legado.app.domain.gateway.BookshelfAutoGroupPromptGateway
import io.legado.app.domain.model.AiAvailableModel
import io.legado.app.domain.model.AiGenerateRequest
import io.legado.app.domain.model.AiGenerateResponse
import io.legado.app.domain.model.AiGenerationParams
import io.legado.app.domain.model.AiMessage
import io.legado.app.domain.model.AiModelConfig
import io.legado.app.domain.model.AiProtocol
import io.legado.app.domain.model.AiProviderConfig
import io.legado.app.domain.model.AiReasoningLevel
import io.legado.app.domain.model.AiTaskPresetConfig
import io.legado.app.domain.model.AiTaskRuntimeOptions
import io.legado.app.domain.model.AiTaskType
import io.legado.app.domain.model.AiToolCall
import io.legado.app.domain.model.AiToolContext
import io.legado.app.domain.model.AiToolDefinition
import io.legado.app.domain.model.AiToolResult
import io.legado.app.domain.model.BookshelfAutoGroupApplyResult
import io.legado.app.domain.model.BookshelfAutoGroupBook
import io.legado.app.domain.model.BookshelfAutoGroupErrorReason
import io.legado.app.domain.model.BookshelfAutoGroupException
import io.legado.app.domain.model.BookshelfAutoGroupIgnoredBook
import io.legado.app.domain.model.BookshelfAutoGroupOptions
import io.legado.app.domain.model.BookshelfAutoGroupPlan
import io.legado.app.domain.model.BookshelfAutoGroupPlanBook
import io.legado.app.domain.model.BookshelfAutoGroupPlanGroup
import io.legado.app.domain.model.BookshelfAutoGroupProgress
import io.legado.app.domain.model.BookshelfAutoGroupPromptText
import io.legado.app.domain.model.BookshelfAutoGroupSource
import io.legado.app.model.cache.CacheDownloadRequest
import io.legado.app.model.cache.ChapterSelection
import io.legado.app.ui.main.bookshelf.BookUiItem
import io.legado.app.utils.FileUtilsLog
import io.legado.app.utils.MD5Utils
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.flow
import kotlinx.coroutines.flow.toList
import kotlinx.coroutines.runBlockingStub
import java.io.ByteArrayOutputStream
import java.io.File

/**
 * domain 批 5 的 JVM golden harness（只产证据，不含被测逻辑）。
 *
 * 5 个目标：AiTextFactory / CleanSelectedText / GenerateBookshelfAutoGroupPlan / ExportBookshelf /
 * CacheBookChapters。边界替身（manual-extractions.json + stubs/ 注入）：
 *  - AiTaskManager（记录 submit/reporter/observe，同步执行 work）、AiProfileGateway、AiArtifactGateway、
 *    AiToolGateway 的最小接口；AiToolAwareGenerationUseCase 与 BookshelfAutoGroupPlanParser 用上游真身；
 *  - 平台对象 android.content.Context / android.net.Uri / FileUtils / GSON（真实语义桥接）；
 *  - Gson/JsonParser/JsonWriter 走 cases/_shared-stubs/gson，coroutines 调度走
 *    cases/_shared-stubs/coroutines/Scheduler.kt，Flow 走本案 stubs/kotlinx_coroutines_flow.kt。
 */
object Main {
    private val scenarios = LinkedHashMap<String, MutableList<String>>()
    private val Q: Char = 0x22.toChar()
    private val BQ: Char = 0x5C.toChar()

    private fun rec(scenario: String, row: String) {
        scenarios.getOrPut(scenario) { mutableListOf() }.add(row)
    }

    private fun esc(s: String): String {
        val out = StringBuilder()
        for (c in s) {
            val code = c.code
            if (code == 0x22) {
                out.append(BQ).append(Q)
            } else if (code == 0x5C) {
                out.append(BQ).append(BQ)
            } else if (code < 0x20) {
                out.append(BQ).append('u').append("%04x".format(code))
            } else {
                out.append(c)
            }
        }
        return out.toString()
    }

    private fun quote(s: String): String = Q + s + Q

    private fun render(): String {
        val sb = StringBuilder("[")
        var first = true
        for ((name, rows) in scenarios) {
            if (!first) sb.append(',')
            first = false
            sb.append('{').append(quote("scenario")).append(':').append(quote(esc(name)))
            sb.append(',').append(quote("pages")).append(':').append('[')
            rows.forEachIndexed { i, row ->
                if (i > 0) sb.append(',')
                sb.append('{').append(quote("text")).append(':').append(quote(esc(row))).append('}')
            }
            sb.append(']').append('}')
        }
        sb.append(']')
        return sb.toString()
    }

    private fun oneLine(s: String): String = s.replace("\n", "\\n")

    private fun fmt(value: Any?): String = if (value == null) "null" else value.toString()

    private fun describeCtx(ctx: AiToolContext?): String = if (ctx == null) "null" else
        "url=" + fmt(ctx.bookUrl) + ",name=" + fmt(ctx.bookName) + ",idx=" + fmt(ctx.chapterIndex) + ",title=" + fmt(ctx.chapterTitle)

    private fun describeParams(p: AiGenerationParams): String =
        "temp:" + fmt(p.temperature) + ",maxTok:" + fmt(p.maxOutputTokens) + ",topP:" + fmt(p.topP) + ",reason:" + p.reasoningLevel.name

    private fun describeRequest(req: AiGenerateRequest): String {
        val msgs = req.messages.joinToString("||") { m: AiMessage ->
            m.role + ":" + MD5Utils.md5Encode(m.content) + ":" + m.content.length + ":" + m.toolCalls.size
        }
        return "model=" + req.model.id + "|params=" + describeParams(req.params) + "|ctx=" + describeCtx(req.toolContext) + "|tools=" + req.tools.size + "|msgs=" + msgs
    }

    private fun describeRequestFull(req: AiGenerateRequest): String {
        val sys = if (req.messages.isNotEmpty()) req.messages[0].content else ""
        val user = if (req.messages.size > 1) req.messages[1].content else ""
        return "sys=" + oneLine(sys) + "|user=" + oneLine(user) + "|params=" + describeParams(req.params) + "|tools=" + req.tools.size + "|ctx=" + describeCtx(req.toolContext)
    }

    private fun statusLabel(status: Int): String = when (status) {
        AiArtifact.STATUS_PENDING -> "PENDING"
        AiArtifact.STATUS_RUNNING -> "RUNNING"
        AiArtifact.STATUS_SUCCESS -> "SUCCESS"
        AiArtifact.STATUS_FAILED -> "FAILED"
        else -> "UNKNOWN"
    }

    private fun normalizeTimestampedId(id: String): String = id.replace(Regex("_\\d+$"), "_<ts>")

    private fun describeArtifact(a: AiArtifact, normalizeId: Boolean = false): String {
        val id = if (normalizeId) normalizeTimestampedId(a.id) else a.id
        return "id=" + id + "|status=" + statusLabel(a.status) + "|task=" + a.taskType + "|book=" + a.bookUrl +
            "|chapter=" + fmt(a.chapterIndex) + "|content=" + a.contentHash + "|prompt=" + a.promptHash +
            "|model=" + a.modelProfileId + "|output=" + fmt(a.output)
    }

    private fun describeError(e: Throwable): String = when (e) {
        is BookshelfAutoGroupException -> "BookshelfAutoGroupException:" + e.reason.name
        else -> "Error:" + (e.message ?: e::class.java.simpleName)
    }

    private fun capture(block: suspend () -> Any?): String = try {
        runBlockingStub { block() }
        "NO_ERROR"
    } catch (e: Throwable) {
        describeError(e)
    }

    private fun runOrError(block: suspend () -> String): String = try {
        runBlockingStub { block() }
    } catch (e: Throwable) {
        describeError(e)
    }

    private fun outcomeString(block: suspend () -> Result<String>): String = try {
        val result = runBlockingStub { block() }
        result.fold({ "ok:" + it }, { "err:" + describeError(it) })
    } catch (e: Throwable) {
        "err:" + describeError(e)
    }

    private fun model(id: String, contextWindow: Int = 0, maxOutput: Int = 0): AiModelConfig =
        AiModelConfig(
            id = id,
            provider = AiProviderConfig(id = "p1", name = "P1", protocol = AiProtocol.OPENAI_CHAT_COMPLETIONS, baseUrl = "http://example.invalid/v1", apiKey = "k"),
            displayName = "Model " + id,
            modelId = "mid-" + id,
            contextWindow = contextWindow,
            maxOutputTokens = maxOutput,
        )

    private fun preset(
        taskType: String,
        promptTemplate: String = "",
        temperature: Float? = null,
        maxOutputTokens: Int? = null,
        reasoningLevel: AiReasoningLevel = AiReasoningLevel.AUTO,
        modelId: String = "m1",
        contextWindow: Int = 0,
        modelMaxOutput: Int = 0,
        maxInputChars: Int = 10000,
    ): AiTaskPresetConfig = AiTaskPresetConfig(
        id = "preset-" + taskType,
        taskType = taskType,
        name = "Preset " + taskType,
        model = model(modelId, contextWindow, modelMaxOutput),
        promptTemplate = promptTemplate,
        params = AiGenerationParams(temperature = temperature, maxOutputTokens = maxOutputTokens, topP = null, reasoningLevel = reasoningLevel),
        runtimeOptions = AiTaskRuntimeOptions(maxInputChars = maxInputChars),
    )

    // ---------------- fakes ----------------

    private class FakeAiProfileGateway(val presets: MutableMap<String, AiTaskPresetConfig>) : AiProfileGateway {
        override suspend fun getTaskPreset(taskType: String): AiTaskPresetConfig? = presets[taskType]
    }

    private class FakeAiArtifactGateway : AiArtifactGateway {
        var cached: AiArtifact? = null
        val upserts = mutableListOf<AiArtifact>()
        val lookups = mutableListOf<String>()

        override suspend fun getCachedArtifact(
            bookUrl: String,
            chapterIndex: Int?,
            taskType: String,
            contentHash: String,
            promptHash: String,
            modelProfileId: String,
        ): AiArtifact? {
            lookups.add(bookUrl + "|" + chapterIndex + "|" + taskType + "|" + contentHash + "|" + promptHash + "|" + modelProfileId)
            return cached
        }

        override suspend fun upsertArtifact(artifact: AiArtifact) {
            upserts.add(artifact)
        }

        fun reset() {
            cached = null
            upserts.clear()
            lookups.clear()
        }
    }

    private class FakeAiToolGateway : AiToolGateway {
        override fun availableTools(): List<AiToolDefinition> = emptyList()
        override fun requiresConfirmation(toolName: String): Boolean = false
        override suspend fun execute(call: AiToolCall): AiToolResult =
            throw IllegalStateException("no tools in domain-b5 harness")
    }

    private class FakeAiTextGateway : AiTextGateway {
        val requests = mutableListOf<AiGenerateRequest>()
        val generateResponses = ArrayDeque<String>()
        val streams = ArrayDeque<List<AiStreamEvent>>()
        var failGenerate: String? = null
        var failStream: String? = null

        override suspend fun generate(request: AiGenerateRequest): Result<AiGenerateResponse> {
            requests.add(request)
            val fail = failGenerate
            if (fail != null) return Result.failure(RuntimeException(fail))
            val text = if (generateResponses.isEmpty()) "" else generateResponses.removeFirst()
            return Result.success(AiGenerateResponse(text = text))
        }

        override fun generateStream(request: AiGenerateRequest): Flow<AiStreamEvent> {
            requests.add(request)
            val fail = failStream
            if (fail != null) return flow { throw RuntimeException(fail) }
            val events: List<AiStreamEvent> = if (streams.isEmpty()) emptyList() else streams.removeFirst()
            return flow { for (e in events) emit(e) }
        }

        override suspend fun fetchModels(provider: AiProviderConfig): Result<List<AiAvailableModel>> =
            Result.failure(UnsupportedOperationException("no fetchModels"))

        fun reset() {
            requests.clear()
            generateResponses.clear()
            streams.clear()
            failGenerate = null
            failStream = null
        }
    }

    private class AiBundle(presets: Map<String, AiTaskPresetConfig>) {
        val profile = FakeAiProfileGateway(presets.toMutableMap())
        val artifacts = FakeAiArtifactGateway()
        val tasks = AiTaskManager()
        val text = FakeAiTextGateway()
        val toolAware = AiToolAwareGenerationUseCase(text, FakeAiToolGateway())
        val factory = AiTextFactoryUseCase(profile, toolAware, artifacts, tasks)
        val clean = CleanSelectedTextUseCase(profile, toolAware, artifacts, tasks)

        fun resetRun() {
            AiTaskManagerLog.reset()
            artifacts.reset()
            text.reset()
        }
    }

    private class FakeBookCacheGateway : BookCacheDownloadGateway {
        val requests = mutableListOf<CacheDownloadRequest>()

        override suspend fun start(request: CacheDownloadRequest) { requests.add(request) }
        override suspend fun start(requests: List<CacheDownloadRequest>) { this.requests.addAll(requests) }
        override suspend fun start(bookUrl: String, chapterIndices: List<Int>) {}
        override suspend fun start(bookUrl: String, startIndex: Int, endIndex: Int) {}

        fun describe(request: CacheDownloadRequest): String {
            val selection = when (val s = request.selection) {
                is ChapterSelection.Indices -> "Indices[" + s.values.joinToString(",") + "]"
                is ChapterSelection.Range -> "Range(" + s.start + ".." + s.end + ")"
                is ChapterSelection.Single -> "Single(" + s.index + ")"
            }
            return request.bookUrl + "|" + selection + "|" + request.source.name
        }

        fun lastOrNone(): String = if (requests.isEmpty()) "none" else describe(requests.last())
    }

    private class FakeBookRepository(private val books: Map<String, Book?>) : BookRepository {
        override suspend fun getBook(bookUrl: String): Book? = books[bookUrl]
    }

    private class RecordingOutputStream : ByteArrayOutputStream() {
        var closed = false
        override fun close() {
            closed = true
            super.close()
        }

        fun textUtf8(): String = String(toByteArray(), Charsets.UTF_8)
    }

    private class FakeAutoGroupGateway(private val source: BookshelfAutoGroupSource) : BookshelfAutoGroupGateway {
        override suspend fun loadSource(): BookshelfAutoGroupSource = source
        override suspend fun applyPlan(plan: BookshelfAutoGroupPlan, options: BookshelfAutoGroupOptions): BookshelfAutoGroupApplyResult =
            throw UnsupportedOperationException("applyPlan not used in domain-b5 harness")
    }

    private class FakePromptGateway : BookshelfAutoGroupPromptGateway {
        override fun getPromptText(): BookshelfAutoGroupPromptText = BookshelfAutoGroupPromptText(
            defaultSystemPrompt = "SYS_DEFAULT",
            mandatoryRules = "RULE_MANDATORY",
            generateTask = "GEN_TASK",
            reviseTask = "REV_TASK",
            existingGroups = "EXISTING_GROUPS",
            noExistingGroups = "NO_EXISTING_GROUPS",
            userRequirements = "USER_REQ",
            previouslyProposedGroups = "PREV_GROUPS",
            reuseGroupNamesRule = "REUSE_RULE",
            reasonRule = "REASON_RULE",
            currentPlan = "CURRENT_PLAN",
            books = "BOOKS",
            outputSchemaLabel = "OUTPUT_SCHEMA",
            outputSchema = "SCHEMA_BODY",
        )
    }

    private class AutoGroupBundle(presets: Map<String, AiTaskPresetConfig>, source: BookshelfAutoGroupSource) {
        val gateway = FakeAutoGroupGateway(source)
        val promptGateway = FakePromptGateway()
        val profile = FakeAiProfileGateway(presets.toMutableMap())
        val text = FakeAiTextGateway()
        val useCase = GenerateBookshelfAutoGroupPlanUseCase(gateway, promptGateway, profile, text)
    }

    private fun agBook(
        url: String,
        name: String,
        author: String = "Author " + url,
        intro: String = "",
        kind: String = "k",
        groups: List<String> = emptyList(),
    ): BookshelfAutoGroupBook = BookshelfAutoGroupBook(
        bookUrl = url, name = name, author = author, intro = intro, kind = kind, currentGroupNames = groups,
    )

    private fun agSource(
        books: List<BookshelfAutoGroupBook>,
        existing: List<String> = listOf("Existing", "Fantasy"),
    ): BookshelfAutoGroupSource = BookshelfAutoGroupSource(books = books, existingGroupNames = existing)

    private fun describePlan(plan: BookshelfAutoGroupPlan): String {
        val groups = plan.groups.joinToString(";") { g: BookshelfAutoGroupPlanGroup ->
            g.name + "|reuse=" + g.reuseExisting + "|desc=" + g.description + "|books=" +
                g.books.joinToString(",") { b: BookshelfAutoGroupPlanBook -> b.bookUrl + ":" + b.reason }
        }
        val ignored = plan.ignoredBooks.joinToString(";") { b: BookshelfAutoGroupIgnoredBook -> b.bookUrl + ":" + b.reason }
        return "groups[" + groups + "]|ignored[" + ignored + "]"
    }

    // ---------------- s01 CacheBookChaptersUseCase ----------------

    private fun runCacheBookChapters() {
        val gw = FakeBookCacheGateway()
        val useCase = CacheBookChaptersUseCase(gw)
        val r1 = runBlockingStub { useCase.execute("uA", listOf(3, 1, 3, 2)) }
        rec("s01_cache_book_chapters", "c01_execute_distinct=ret:" + r1 + "|req:" + gw.lastOrNone())
        val r2 = runBlockingStub { useCase.execute("uA", emptyList()) }
        rec("s01_cache_book_chapters", "c02_execute_empty=ret:" + r2 + "|reqCount:" + gw.requests.size)
        val r3 = runBlockingStub { useCase.execute("uA", listOf(5)) }
        rec("s01_cache_book_chapters", "c03_execute_single=ret:" + r3 + "|req:" + gw.lastOrNone())
        val r4 = runBlockingStub { useCase.executeRange("uB", 2, 5) }
        rec("s01_cache_book_chapters", "c04_range=ret:" + r4 + "|req:" + gw.lastOrNone())
        val r5 = runBlockingStub { useCase.executeRange("uB", 5, 4) }
        rec("s01_cache_book_chapters", "c05_range_inverted=ret:" + r5 + "|reqCount:" + gw.requests.size)
        val r6 = runBlockingStub { useCase.executeRange("uB", 3, 3) }
        rec("s01_cache_book_chapters", "c06_range_single=ret:" + r6 + "|req:" + gw.lastOrNone())
    }

    // ---------------- s02 ExportBookshelfUseCase ----------------

    private fun runExportBookshelf() {
        val tmpDir = File(System.getProperty("java.io.tmpdir"), "apk2hap-domain-b5-export")
        tmpDir.mkdirs()
        val old = File(tmpDir, "books.json")
        if (old.exists()) old.delete()
        val repo = FakeBookRepository(linkedMapOf(
            "u1" to Book("u1", "Book One", "Author A", "custom intro 1", "raw intro 1"),
            "u2" to Book("u2", "Book Two", "Author B", "", "raw intro 2"),
            "u3" to null,
            "u4" to Book("u4", "Book Four", "Author D", "", null),
        ))
        val items = listOf(
            BookUiItem(BookShelfItem("u1", "Book One", "Author A")),
            BookUiItem(BookShelfItem("u2", "Book Two", "Author B")),
            BookUiItem(BookShelfItem("u3", "Book Three", "Author C")),
            BookUiItem(BookShelfItem("u4", "Book Four", "Author D")),
        )

        // e01/e02 exportToJson（不碰 Context 流）
        val jsonContext = Context(tmpDir, ContentResolver { null })
        val jsonUseCase = ExportBookshelfUseCase(jsonContext, repo)
        val json = runBlockingStub { jsonUseCase.exportToJson(items).getOrThrow() }
        rec("s02_export_bookshelf", "e01_export_to_json=" + oneLine(json))
        val emptyJson = runBlockingStub { jsonUseCase.exportToJson(emptyList()).getOrThrow() }
        rec("s02_export_bookshelf", "e02_export_to_json_empty=" + oneLine(emptyJson))

        // e03/e04 exportToUri
        val stream = RecordingOutputStream()
        val uriUseCase = ExportBookshelfUseCase(Context(tmpDir, ContentResolver { uri: Uri ->
            if (uri.toString() == "content://ok") stream else null
        }), repo)
        runBlockingStub { uriUseCase.exportToUri(Uri.parse("content://ok"), items).getOrThrow() }
        rec("s02_export_bookshelf", "e03_export_to_uri=closed:" + stream.closed + "|json:" + oneLine(stream.textUtf8()))
        val bad = runBlockingStub { uriUseCase.exportToUri(Uri.parse("content://bad"), items) }.fold({ "ok:done" }, { "err:" + describeError(it) })
        rec("s02_export_bookshelf", "e04_export_to_uri_bad=" + bad)

        // e05 exportToFile（真实写临时文件后读回，路径名固定 books.json）
        FileUtilsLog.reset()
        val fileUseCase = ExportBookshelfUseCase(Context(tmpDir, ContentResolver { null }), repo)
        val exported = runBlockingStub { fileUseCase.exportToFile(items).getOrThrow() }
        val fileText = if (exported.exists()) exported.readText(Charsets.UTF_8) else "MISSING"
        rec("s02_export_bookshelf", "e05_export_to_file=name:" + exported.name + "|log:" + FileUtilsLog.entries.joinToString(",") + "|json:" + oneLine(fileText))
        if (exported.exists()) exported.delete()
    }

    // ---------------- s03/s04 AiTextFactoryUseCase ----------------

    private fun aiFactoryBaselinePresets(): MutableMap<String, AiTaskPresetConfig> = mutableMapOf(
        AiTaskType.TEXT_FACTORY to preset(AiTaskType.TEXT_FACTORY, promptTemplate = "", reasoningLevel = AiReasoningLevel.MEDIUM),
        AiTaskType.CHAT to preset(AiTaskType.CHAT, promptTemplate = "CHAT_PROMPT"),
    )

    private fun runAiTextFactoryExecute() {
        val b = AiBundle(aiFactoryBaselinePresets())

        // t01 execute 单块
        b.resetRun()
        b.text.streams.add(listOf(AiStreamEvent.Content(" Result A ")))
        val req1 = AiTextFactoryUseCase.Request(bookUrl = "u1", inputText = "Hello world", userInstruction = "Make it short", chapterIndex = 2, chapterTitle = "Ch 1", referenceText = "Ref excerpt")
        val res1 = outcomeString { b.factory.execute(req1) }
        rec("s03_ai_text_factory_execute", "t01_execute_single=result:" + res1 + "|reqs:" + b.text.requests.joinToString("#") { describeRequest(it) } + "|lookups:" + b.artifacts.lookups.joinToString("#") + "|upserts:" + b.artifacts.upserts.joinToString("#") { describeArtifact(it) })

        // t02 reasoning 覆盖 + artifactContentHash + temperature/maxOutputTokens
        b.resetRun()
        b.profile.presets[AiTaskType.TEXT_FACTORY] = preset(AiTaskType.TEXT_FACTORY, promptTemplate = "CUSTOM_PROMPT", temperature = 0.5f, maxOutputTokens = 2000, reasoningLevel = AiReasoningLevel.AUTO)
        b.text.streams.add(listOf(AiStreamEvent.Content("X")))
        val req2 = AiTextFactoryUseCase.Request(bookUrl = "u2", inputText = "Plain input", userInstruction = "Polish it", reasoningLevel = AiReasoningLevel.HIGH, artifactContentHash = "fixedhash")
        val res2 = outcomeString { b.factory.execute(req2) }
        rec("s03_ai_text_factory_execute", "t02_reasoning_override=result:" + res2 + "|reqs:" + b.text.requests.joinToString("#") { describeRequest(it) } + "|lookups:" + b.artifacts.lookups.joinToString("#") + "|upserts:" + b.artifacts.upserts.joinToString("#") { describeArtifact(it) })

        // t03 缓存命中
        b.profile.presets[AiTaskType.TEXT_FACTORY] = preset(AiTaskType.TEXT_FACTORY)
        b.resetRun()
        b.text.streams.add(listOf(AiStreamEvent.Content("should not be used")))
        b.artifacts.cached = AiArtifact(id = "cached-id", taskType = AiTaskType.TEXT_FACTORY, bookUrl = "u1", chapterIndex = 2, contentHash = "ch", promptHash = "ph", modelProfileId = "m1", status = AiArtifact.STATUS_SUCCESS, output = "cached output")
        val res3 = outcomeString { b.factory.execute(req1) }
        rec("s03_ai_text_factory_execute", "t03_execute_cached=result:" + res3 + "|reqCount:" + b.text.requests.size + "|lookups:" + b.artifacts.lookups.joinToString("#") + "|upsertCount:" + b.artifacts.upserts.size)

        // t04 skipCache 绕过缓存（id 带时间戳，归一化）
        b.resetRun()
        b.text.streams.add(listOf(AiStreamEvent.Content("fresh output")))
        b.artifacts.cached = AiArtifact(id = "cached-id", taskType = AiTaskType.TEXT_FACTORY, bookUrl = "u1", chapterIndex = 2, contentHash = "ch", promptHash = "ph", modelProfileId = "m1", status = AiArtifact.STATUS_SUCCESS, output = "cached output")
        val req4 = AiTextFactoryUseCase.Request(bookUrl = "u1", inputText = "Hello world", userInstruction = "Make it short", chapterIndex = 2, chapterTitle = "Ch 1", referenceText = "Ref excerpt", skipCache = true)
        val res4 = outcomeString { b.factory.execute(req4) }
        rec("s03_ai_text_factory_execute", "t04_execute_skip_cache=result:" + res4 + "|reqCount:" + b.text.requests.size + "|upserts:" + b.artifacts.upserts.joinToString("#") { describeArtifact(it, normalizeId = true) })

        // t05 校验错误
        b.resetRun()
        val e1 = outcomeString { b.factory.execute(AiTextFactoryUseCase.Request(bookUrl = "u1", inputText = "   ", userInstruction = "inst")) }
        val e2 = outcomeString { b.factory.execute(AiTextFactoryUseCase.Request(bookUrl = "u1", inputText = "text", userInstruction = "   ")) }
        val bNoPreset = AiBundle(emptyMap())
        val e3 = outcomeString { bNoPreset.factory.execute(AiTextFactoryUseCase.Request(bookUrl = "u1", inputText = "text", userInstruction = "inst")) }
        rec("s03_ai_text_factory_execute", "t05_errors=blankInput:" + e1 + "|blankInstruction:" + e2 + "|noPreset:" + e3)

        // t06 preset 回退链（请求 taskType=unknown -> TEXT_FACTORY -> CHAT）
        val bFallback = AiBundle(mapOf(AiTaskType.CHAT to preset(AiTaskType.CHAT, promptTemplate = "CHAT_PROMPT")))
        bFallback.text.streams.add(listOf(AiStreamEvent.Content("F")))
        val res6 = outcomeString { bFallback.factory.execute(AiTextFactoryUseCase.Request(bookUrl = "u3", inputText = "Text X", userInstruction = "Instr Y", taskType = "custom_task")) }
        rec("s03_ai_text_factory_execute", "t06_preset_fallback=result:" + res6 + "|reqs:" + bFallback.text.requests.joinToString("#") { describeRequest(it) })

        // t07 多块：maxCharsPerChunk=500 被夹到 1000，两段 600 字符 -> 2 块 + 1 次合并
        b.resetRun()
        b.profile.presets[AiTaskType.TEXT_FACTORY] = preset(AiTaskType.TEXT_FACTORY)
        val longInput = "a".repeat(600) + "\n\n" + "b".repeat(600)
        b.text.streams.add(listOf(AiStreamEvent.Content("part1")))
        b.text.streams.add(listOf(AiStreamEvent.Content("part2")))
        b.text.streams.add(listOf(AiStreamEvent.Content("merged")))
        val req7 = AiTextFactoryUseCase.Request(bookUrl = "u1", inputText = longInput, userInstruction = "Go", maxCharsPerChunk = 500)
        val res7 = outcomeString { b.factory.execute(req7) }
        rec("s03_ai_text_factory_execute", "t07_execute_multichunk=result:" + res7 + "|reqs:" + b.text.requests.joinToString("#") { describeRequest(it) } + "|lookups:" + b.artifacts.lookups.joinToString("#") + "|upserts:" + b.artifacts.upserts.joinToString("#") { describeArtifact(it) })
    }

    private fun collectFactoryEvents(flow: Flow<AiTextFactoryUseCase.StreamEvent>): List<String> = runBlockingStub {
        flow.toList().map { event ->
            when (event) {
                is AiTextFactoryUseCase.StreamEvent.Content -> "C:" + event.text
                is AiTextFactoryUseCase.StreamEvent.Reasoning -> "R:" + event.text
                is AiTextFactoryUseCase.StreamEvent.Done -> "D:" + event.text + "/" + event.reasoning
            }
        }
    }

    private fun runAiTextFactoryStreamStart() {
        val b = AiBundle(aiFactoryBaselinePresets())

        // t08 executeStream 单块
        b.resetRun()
        b.text.streams.add(listOf(AiStreamEvent.Content("He"), AiStreamEvent.Reasoning("think-1"), AiStreamEvent.Content("llo"), AiStreamEvent.Reasoning("-2")))
        val events8 = collectFactoryEvents(b.factory.executeStream(AiTextFactoryUseCase.Request(bookUrl = "u1", inputText = "Hello world", userInstruction = "Do it", chapterIndex = 1, chapterTitle = "Ch S")))
        rec("s04_ai_text_factory_stream_start", "t08_execute_stream=events:" + events8.joinToString("§") + "|reqs:" + b.text.requests.joinToString("#") { describeRequest(it) } + "|lookups:" + b.artifacts.lookups.joinToString("#") + "|upserts:" + b.artifacts.upserts.joinToString("#") { describeArtifact(it) })

        // t09 executeStream 缓存命中
        b.resetRun()
        b.artifacts.cached = AiArtifact(id = "cached-id", taskType = AiTaskType.TEXT_FACTORY, bookUrl = "u1", chapterIndex = 1, contentHash = "ch", promptHash = "ph", modelProfileId = "m1", status = AiArtifact.STATUS_SUCCESS, output = "cached!")
        val events9 = collectFactoryEvents(b.factory.executeStream(AiTextFactoryUseCase.Request(bookUrl = "u1", inputText = "Hello world", userInstruction = "Do it", chapterIndex = 1, chapterTitle = "Ch S")))
        rec("s04_ai_text_factory_stream_start", "t09_execute_stream_cached=events:" + events9.joinToString("§") + "|reqCount:" + b.text.requests.size + "|upsertCount:" + b.artifacts.upserts.size)

        // t10 executeStream 空输出
        b.resetRun()
        b.text.streams.add(listOf(AiStreamEvent.Reasoning("only thinking")))
        val e10 = runOrError { collectFactoryEvents(b.factory.executeStream(AiTextFactoryUseCase.Request(bookUrl = "u1", inputText = "Hello world", userInstruction = "Do it"))).joinToString("§") }
        rec("s04_ai_text_factory_stream_start", "t10_execute_stream_empty=" + e10)

        // t11 executeStream 多块（走 generate 三次，再吐 Content(merged)+Done）
        b.resetRun()
        val longInput = "a".repeat(600) + "\n\n" + "b".repeat(600)
        b.text.streams.add(listOf(AiStreamEvent.Content("A1")))
        b.text.streams.add(listOf(AiStreamEvent.Content("A2")))
        b.text.streams.add(listOf(AiStreamEvent.Content("M1")))
        val events11 = collectFactoryEvents(b.factory.executeStream(AiTextFactoryUseCase.Request(bookUrl = "u1", inputText = longInput, userInstruction = "Go", maxCharsPerChunk = 500)))
        rec("s04_ai_text_factory_stream_start", "t11_execute_stream_multichunk=events:" + events11.joinToString("§") + "|reqs:" + b.text.requests.joinToString("#") { describeRequest(it) } + "|upserts:" + b.artifacts.upserts.joinToString("#") { describeArtifact(it) })

        // t12 start 托管任务
        b.resetRun()
        b.text.streams.add(listOf(AiStreamEvent.Content("Hi "), AiStreamEvent.Content("there"), AiStreamEvent.Reasoning("why")))
        val id12 = runBlockingStub { b.factory.start(AiTextFactoryUseCase.Request(bookUrl = "u1", inputText = "Input text", userInstruction = "Instr")) }
        rec("s04_ai_text_factory_stream_start", "t12_start=id:" + id12 + "|task:" + AiTaskManagerLog.describe() + "|upserts:" + b.artifacts.upserts.joinToString("#") { describeArtifact(it) })

        // t13 start skipCache（id 带时间戳，归一化）
        b.resetRun()
        b.text.streams.add(listOf(AiStreamEvent.Content("Z")))
        val id13 = runBlockingStub { b.factory.start(AiTextFactoryUseCase.Request(bookUrl = "u1", inputText = "Input text", userInstruction = "Instr", skipCache = true)) }
        val normId13 = normalizeTimestampedId(id13)
        val task13 = AiTaskManagerLog.describe().replace(id13, normId13)
        rec("s04_ai_text_factory_stream_start", "t13_start_skip_cache=id:" + normId13 + "|task:" + task13 + "|upserts:" + b.artifacts.upserts.joinToString("#") { describeArtifact(it, normalizeId = true) })

        // t14 observe 转发
        b.resetRun()
        b.factory.observeTask("u9", AiTaskType.TEXT_FACTORY, 4)
        b.factory.observeTaskById("task-7")
        rec("s04_ai_text_factory_stream_start", "t14_observe=observed:" + AiTaskManagerLog.observed.joinToString(";"))
    }

    // ---------------- s05/s06 CleanSelectedTextUseCase ----------------

    private fun cleanBaselinePresets(): MutableMap<String, AiTaskPresetConfig> = mutableMapOf(
        AiTaskType.CLEAN_SELECTION to preset(AiTaskType.CLEAN_SELECTION, promptTemplate = "", maxOutputTokens = 5000, reasoningLevel = AiReasoningLevel.MEDIUM),
        AiTaskType.CHAT to preset(AiTaskType.CHAT, promptTemplate = "CHAT_PROMPT"),
    )

    private fun runCleanExecute() {
        val b = AiBundle(cleanBaselinePresets())

        // c01 execute 默认提示词 + maxOutputTokens 夹到 1200
        b.resetRun()
        b.text.streams.add(listOf(AiStreamEvent.Content("{\"replacement\":\"good text\"}")))
        val res1 = outcomeString { b.clean.execute("u1", 2, "Ch 1", "bad text", "ctx before", "ctx after") }
        rec("s05_clean_selected_text_execute", "c01_execute_default_prompt=result:" + res1 + "|reqs:" + b.text.requests.joinToString("#") { describeRequest(it) } + "|lookups:" + b.artifacts.lookups.joinToString("#") + "|upserts:" + b.artifacts.upserts.joinToString("#") { describeArtifact(it) })

        // c02 自定义提示词 + maxOutputTokens 800 + reasoning 覆盖
        b.resetRun()
        b.profile.presets[AiTaskType.CLEAN_SELECTION] = preset(AiTaskType.CLEAN_SELECTION, promptTemplate = "CUSTOM_CLEAN", maxOutputTokens = 800, reasoningLevel = AiReasoningLevel.AUTO)
        b.text.streams.add(listOf(AiStreamEvent.Content("{\"replacement\":\"r2\"}")))
        val res2 = outcomeString { b.clean.execute("u1", 3, "Ch 2", "bad", "b", "a", AiReasoningLevel.LOW) }
        rec("s05_clean_selected_text_execute", "c02_execute_custom_prompt=result:" + res2 + "|reqs:" + b.text.requests.joinToString("#") { describeRequest(it) } + "|lookups:" + b.artifacts.lookups.joinToString("#") + "|upserts:" + b.artifacts.upserts.joinToString("#") { describeArtifact(it) })

        // c03 缓存命中
        b.profile.presets[AiTaskType.CLEAN_SELECTION] = preset(AiTaskType.CLEAN_SELECTION, maxOutputTokens = 5000, reasoningLevel = AiReasoningLevel.MEDIUM)
        b.resetRun()
        b.text.streams.add(listOf(AiStreamEvent.Content("{\"replacement\":\"unused\"}")))
        b.artifacts.cached = AiArtifact(id = "cached-id", taskType = AiTaskType.CLEAN_SELECTION, bookUrl = "u1", chapterIndex = 2, contentHash = "ch", promptHash = "ph", modelProfileId = "m1", status = AiArtifact.STATUS_SUCCESS, output = "cached repl")
        val res3 = outcomeString { b.clean.execute("u1", 2, "Ch 1", "bad text", "ctx before", "ctx after") }
        rec("s05_clean_selected_text_execute", "c03_execute_cache_hit=result:" + res3 + "|reqCount:" + b.text.requests.size + "|lookups:" + b.artifacts.lookups.joinToString("#") + "|upsertCount:" + b.artifacts.upserts.size)

        // c04 校验错误
        b.resetRun()
        val e1 = outcomeString { b.clean.execute("u1", 2, "Ch", "   ", "", "") }
        val e2 = outcomeString { b.clean.execute("u1", 2, "Ch", "x".repeat(6001), "", "") }
        val bNoPreset = AiBundle(emptyMap())
        val e3 = outcomeString { bNoPreset.clean.execute("u1", 2, "Ch", "sel", "", "") }
        rec("s05_clean_selected_text_execute", "c04_errors=blankSelected:" + e1 + "|tooLong:" + e2 + "|noPreset:" + e3)

        // c05 上下文截到末尾 1000 字符
        b.resetRun()
        b.text.streams.add(listOf(AiStreamEvent.Content("{\"replacement\":\"ok\"}")))
        val before = "P".repeat(900) + "Q".repeat(300)
        val after = "C".repeat(1200)
        val res5 = outcomeString { b.clean.execute("u1", 2, "Ch 1", "sel", before, after) }
        rec("s05_clean_selected_text_execute", "c05_context_truncation=result:" + res5 + "|reqs:" + b.text.requests.joinToString("#") { describeRequest(it) } + "|lookups:" + b.artifacts.lookups.joinToString("#"))

        // c06 parseCleanReplacement：直接以 execute 的返回面验证
        val parseCases = listOf(
            "inner" to "prefix {\"replacement\":\"inner\"} suffix",
            "brace" to "{\"replacement\":\"a } b\"}",
            "fenced" to "```json\n{\"replacement\":\"fenced\"}\n```",
            "num" to "{\"replacement\":123}",
            "null" to "{\"replacement\":null}",
            "missing" to "{\"other\":\"x\"}",
            "nobrace" to "no braces",
        )
        val parts = parseCases.map { (name, raw) ->
            b.resetRun()
            b.text.streams.add(listOf(AiStreamEvent.Content(raw)))
            name + ":" + outcomeString { b.clean.execute("u1", 1, "Ch", "sel", "", "") }
        }
        rec("s05_clean_selected_text_execute", "c06_parse_replacement=" + parts.joinToString("|"))
    }

    private fun collectCleanEvents(flow: Flow<CleanSelectedTextUseCase.StreamEvent>): List<String> = runBlockingStub {
        flow.toList().map { event ->
            when (event) {
                is CleanSelectedTextUseCase.StreamEvent.Content -> "C:" + event.text
                is CleanSelectedTextUseCase.StreamEvent.Reasoning -> "R:" + event.text
                is CleanSelectedTextUseCase.StreamEvent.Done -> "D:" + event.replacement + "|raw:" + event.rawText + "|reason:" + event.reasoning
            }
        }
    }

    private fun runCleanStreamStart() {
        val b = AiBundle(cleanBaselinePresets())

        // c10 executeStream 正常
        b.resetRun()
        b.text.streams.add(listOf(AiStreamEvent.Content("{\"repl"), AiStreamEvent.Reasoning("r1"), AiStreamEvent.Content("acement\":\"stream ok\"}"), AiStreamEvent.Reasoning("r2")))
        val events10 = collectCleanEvents(b.clean.executeStream("u1", 2, "Ch", "sel", "before", "after", AiReasoningLevel.AUTO))
        rec("s06_clean_selected_text_stream_start", "c10_execute_stream=events:" + events10.joinToString("§") + "|reqs:" + b.text.requests.joinToString("#") { describeRequest(it) } + "|lookups:" + b.artifacts.lookups.joinToString("#") + "|upserts:" + b.artifacts.upserts.joinToString("#") { describeArtifact(it) })

        // c11 executeStream 缓存命中
        b.resetRun()
        b.artifacts.cached = AiArtifact(id = "cached-id", taskType = AiTaskType.CLEAN_SELECTION, bookUrl = "u1", chapterIndex = 2, contentHash = "ch", promptHash = "ph", modelProfileId = "m1", status = AiArtifact.STATUS_SUCCESS, output = "cached!")
        val events11 = collectCleanEvents(b.clean.executeStream("u1", 2, "Ch", "sel", "before", "after", AiReasoningLevel.AUTO))
        rec("s06_clean_selected_text_stream_start", "c11_execute_stream_cached=events:" + events11.joinToString("§") + "|reqCount:" + b.text.requests.size + "|upsertCount:" + b.artifacts.upserts.size)

        // c12 executeStream 错误
        b.resetRun()
        val e1 = runOrError { collectCleanEvents(b.clean.executeStream("u1", 2, "Ch", "  ", "b", "a", AiReasoningLevel.AUTO)).joinToString("§") }
        val e2 = runOrError { collectCleanEvents(b.clean.executeStream("u1", 2, "Ch", "x".repeat(6001), "b", "a", AiReasoningLevel.AUTO)).joinToString("§") }
        b.resetRun()
        b.text.streams.add(listOf(AiStreamEvent.Reasoning("only thinking")))
        val e3 = runOrError { collectCleanEvents(b.clean.executeStream("u1", 2, "Ch", "sel", "b", "a", AiReasoningLevel.AUTO)).joinToString("§") }
        rec("s06_clean_selected_text_stream_start", "c12_execute_stream_errors=blank:" + e1 + "|tooLong:" + e2 + "|emptyRaw:" + e3)

        // c13 start 托管任务
        b.resetRun()
        b.text.streams.add(listOf(AiStreamEvent.Content("{\"replacement\":\"start repl\"}")))
        val id13 = runBlockingStub { b.clean.start("u1", 2, "Ch", "sel", "before", "after") }
        rec("s06_clean_selected_text_stream_start", "c13_start=id:" + id13 + "|task:" + AiTaskManagerLog.describe() + "|upserts:" + b.artifacts.upserts.joinToString("#") { describeArtifact(it) } + "|lookups:" + b.artifacts.lookups.joinToString("#"))

        // c14 observe 转发
        b.resetRun()
        b.clean.observeTask("u1", 3)
        b.clean.observeTaskById("t-9")
        rec("s06_clean_selected_text_stream_start", "c14_observe=observed:" + AiTaskManagerLog.observed.joinToString(";"))

        // c15 start 无预设
        val bNoPreset = AiBundle(emptyMap())
        val e15 = capture { bNoPreset.clean.start("u1", 2, "Ch", "sel", "before", "after") }
        rec("s06_clean_selected_text_stream_start", "c15_start_no_preset=" + e15)
    }

    // ---------------- s07/s08 GenerateBookshelfAutoGroupPlanUseCase ----------------

    private fun standardAutoPresets(): MutableMap<String, AiTaskPresetConfig> = mutableMapOf(
        AiTaskType.BOOKSHELF_AUTO_GROUP to preset(AiTaskType.BOOKSHELF_AUTO_GROUP, promptTemplate = "AUTO_GROUP_PROMPT", modelId = "m1", contextWindow = 8000, modelMaxOutput = 2000, maxInputChars = 10000),
    )

    private fun runAutoGroupPreflight() {
        val s1 = agSource(listOf(
            agBook("u1", "Alpha", "Auth One", "Intro A", "k1"),
            agBook("u2", "Beta", "", "", "", listOf("Existing")),
            agBook("u3", "Gamma", "Auth Three", "Intro G", "k3"),
            agBook("u4", "Delta", "Auth Four", "", "", listOf("G2")),
        ))
        val presets = mutableMapOf(
            AiTaskType.BOOKSHELF_AUTO_GROUP to preset(AiTaskType.BOOKSHELF_AUTO_GROUP, promptTemplate = "AUTO_GROUP_PROMPT", contextWindow = 4000, modelMaxOutput = 1000, maxInputChars = 1200),
        )
        val b = AutoGroupBundle(presets, s1)

        // p01 loadSource
        val loaded = runBlockingStub { b.useCase.loadSource() }
        rec("s07_autogroup_preflight", "p01_load_source=books:" + loaded.books.joinToString(",") { it.bookUrl } + "|existing:" + loaded.existingGroupNames.joinToString(","))

        // p02 preflight 默认（incrementalOnly=true -> 只算未分组 u1,u3）
        val pf2 = runBlockingStub { b.useCase.preflight(s1, "Group by genre") }
        rec("s07_autogroup_preflight", "p02_preflight_default=analyzed:" + pf2.analyzedBookCount + "|effective:" + pf2.effectiveInputCharLimit + "|estimated:" + pf2.estimatedRequestCount)

        // p03 preflight incrementalOnly=false + includeBookIntro=true
        val op3 = BookshelfAutoGroupOptions(incrementalOnly = false, includeBookIntro = true, enableDeepThinking = false)
        val pf3 = runBlockingStub { b.useCase.preflight(s1, "", op3) }
        rec("s07_autogroup_preflight", "p03_preflight_include_grouped=analyzed:" + pf3.analyzedBookCount + "|effective:" + pf3.effectiveInputCharLimit + "|estimated:" + pf3.estimatedRequestCount)

        // p04 全部已分组：preflight 全零；generate 返回空计划、零进度、零 AI 请求
        val s4 = agSource(listOf(agBook("u2", "Beta", "", "", "", listOf("Existing"))))
        val b4 = AutoGroupBundle(presets, s4)
        val pf4 = runBlockingStub { b4.useCase.preflight(s4) }
        val progress4 = mutableListOf<String>()
        val plan4 = runBlockingStub { b4.useCase.generate(s4, "x", onProgress = { p -> progress4.add(p.currentBatch.toString() + "/" + p.totalBatches) }) }
        rec("s07_autogroup_preflight", "p04_all_grouped=analyzed:" + pf4.analyzedBookCount + "|effective:" + pf4.effectiveInputCharLimit + "|estimated:" + pf4.estimatedRequestCount + "|plan:" + describePlan(plan4) + "|progress:" + progress4.joinToString(",") + "|reqCount:" + b4.text.requests.size)

        // p05 空书源
        val b5 = AutoGroupBundle(presets, agSource(emptyList()))
        val e5 = capture { b5.useCase.preflight(agSource(emptyList())) }
        rec("s07_autogroup_preflight", "p05_empty_source=" + e5)

        // p06 无模型配置
        val b6 = AutoGroupBundle(emptyMap(), s1)
        val e6 = capture { b6.useCase.preflight(s1) }
        rec("s07_autogroup_preflight", "p06_missing_model=" + e6)

        // p07 容量太小
        val small = preset(AiTaskType.BOOKSHELF_AUTO_GROUP, promptTemplate = "AUTO_GROUP_PROMPT", maxOutputTokens = 100, contextWindow = 600, modelMaxOutput = 0, maxInputChars = 10000)
        val b7 = AutoGroupBundle(mapOf(AiTaskType.BOOKSHELF_AUTO_GROUP to small), s1)
        val e7 = capture { b7.useCase.preflight(s1) }
        rec("s07_autogroup_preflight", "p07_capacity_too_small=" + e7)

        // p08 预算切批：4 本长名书 -> 每批 1 本，estimated=4
        val longBooks = (1..4).map { i -> agBook("u" + i, "Book " + i + " " + "n".repeat(200)) }
        val s8 = agSource(longBooks, listOf("Existing"))
        val tight = preset(AiTaskType.BOOKSHELF_AUTO_GROUP, promptTemplate = "AUTO_GROUP_PROMPT", maxOutputTokens = 500, contextWindow = 1500, modelMaxOutput = 0, maxInputChars = 10000)
        val b8 = AutoGroupBundle(mapOf(AiTaskType.BOOKSHELF_AUTO_GROUP to tight), s8)
        val pf8 = runBlockingStub { b8.useCase.preflight(s8, "Group by genre") }
        rec("s07_autogroup_preflight", "p08_batch_estimate=analyzed:" + pf8.analyzedBookCount + "|effective:" + pf8.effectiveInputCharLimit + "|estimated:" + pf8.estimatedRequestCount)
    }

    private fun runAutoGroupGenerateRevise() {
        // g01 单批 generate
        val books1 = listOf(
            agBook("u1", "Alpha", "Auth One", "Intro A", "k1"),
            agBook("u2", "Beta", "Auth Two", "", ""),
            agBook("u3", "Gamma", "Auth Three", "", "k2"),
            agBook("u4", "Delta", "Auth Four", "", ""),
        )
        val s1 = agSource(books1, listOf("Fantasy", "Existing"))
        val b1 = AutoGroupBundle(standardAutoPresets(), s1)
        b1.profile.presets[AiTaskType.BOOKSHELF_AUTO_GROUP] = preset(AiTaskType.BOOKSHELF_AUTO_GROUP, promptTemplate = "AUTO_GROUP_PROMPT", temperature = 0.7f, contextWindow = 8000, modelMaxOutput = 2000, maxInputChars = 10000)
        b1.text.generateResponses.add("{\"groups\":[{\"name\":\"Fantasy\",\"description\":\"Magic tales\",\"books\":[{\"id\":\"b1\",\"reason\":\"has magic.\"},{\"id\":\"b2\",\"reason\":\"also magic and more text beyond sentence\"}]},{\"name\":\"NewGroup\",\"description\":\"\",\"books\":[{\"id\":\"b3\",\"reason\":\"\"}]}],\"ignoredBooks\":[{\"id\":\"b2\",\"reason\":\"dup\"},{\"id\":\"b4\",\"reason\":\"keep as is.\"}]}")
        val progress1 = mutableListOf<String>()
        val plan1 = runBlockingStub { b1.useCase.generate(s1, "Group by theme", onProgress = { p -> progress1.add(p.currentBatch.toString() + "/" + p.totalBatches) }) }
        rec("s08_autogroup_generate_revise", "g01_generate_single=plan:" + describePlan(plan1) + "|progress:" + progress1.joinToString(",") + "|reqCount:" + b1.text.requests.size + "|reqs:" + b1.text.requests.joinToString("#") { describeRequestFull(it) })

        // g02 深思 + intro + currentGroups
        val books2 = listOf(
            agBook("u1", "Alpha", "Auth One", "Intro A", "k1"),
            agBook("u2", "Beta", "", "Intro U2", "", listOf("G1")),
        )
        val s2 = agSource(books2, listOf("G1"))
        val b2 = AutoGroupBundle(standardAutoPresets(), s2)
        b2.text.generateResponses.add("{\"groups\":[{\"name\":\"G1\",\"description\":\"d1\",\"books\":[{\"id\":\"b1\",\"reason\":\"r1\"},{\"id\":\"b2\",\"reason\":\"r2\"}]}],\"ignoredBooks\":[]}")
        val op2 = BookshelfAutoGroupOptions(incrementalOnly = false, includeBookIntro = true, enableDeepThinking = true)
        val progress2 = mutableListOf<String>()
        val plan2 = runBlockingStub { b2.useCase.generate(s2, "Sort these", op2, onProgress = { p -> progress2.add(p.currentBatch.toString() + "/" + p.totalBatches) }) }
        rec("s08_autogroup_generate_revise", "g02_generate_deep_thinking=plan:" + describePlan(plan2) + "|progress:" + progress2.joinToString(",") + "|reqs:" + b2.text.requests.joinToString("#") { describeRequestFull(it) })

        // g03 多批 + 共享组名（每批 1 本，共 4 批）
        val longBooks = (1..4).map { i -> agBook("u" + i, "Book " + i + " " + "n".repeat(200)) }
        val s3 = agSource(longBooks, listOf("Existing"))
        val tight = preset(AiTaskType.BOOKSHELF_AUTO_GROUP, promptTemplate = "AUTO_GROUP_PROMPT", temperature = 0.7f, maxOutputTokens = 500, contextWindow = 1500, modelMaxOutput = 0, maxInputChars = 10000)
        val b3 = AutoGroupBundle(mapOf(AiTaskType.BOOKSHELF_AUTO_GROUP to tight), s3)
        b3.text.generateResponses.add("{\"groups\":[{\"name\":\"GroupA\",\"description\":\"d1\",\"books\":[{\"id\":\"b1\",\"reason\":\"r1\"}]}],\"ignoredBooks\":[]}")
        b3.text.generateResponses.add("{\"groups\":[{\"name\":\"GroupA\",\"description\":\"d2\",\"books\":[{\"id\":\"b2\",\"reason\":\"r2\"}]}],\"ignoredBooks\":[]}")
        b3.text.generateResponses.add("{\"groups\":[{\"name\":\"GroupB\",\"description\":\"d3\",\"books\":[{\"id\":\"b3\",\"reason\":\"r3\"}]}],\"ignoredBooks\":[]}")
        b3.text.generateResponses.add("{\"groups\":[{\"name\":\"GroupA\",\"description\":\"d4\",\"books\":[{\"id\":\"b4\",\"reason\":\"r4\"}]}],\"ignoredBooks\":[]}")
        val progress3 = mutableListOf<String>()
        val plan3 = runBlockingStub { b3.useCase.generate(s3, "Group by genre", onProgress = { p -> progress3.add(p.currentBatch.toString() + "/" + p.totalBatches) }) }
        rec("s08_autogroup_generate_revise", "g03_generate_multi_batch=plan:" + describePlan(plan3) + "|progress:" + progress3.joinToString(",") + "|reqCount:" + b3.text.requests.size + "|reqs:" + b3.text.requests.joinToString("#") { describeRequest(it) })

        // g04 parser InvalidResponse
        val b4 = AutoGroupBundle(standardAutoPresets(), s1)
        b4.text.generateResponses.add("no json at all")
        val e4 = runOrError { b4.useCase.generate(s1, "x").toString() }
        rec("s08_autogroup_generate_revise", "g04_parser_invalid=" + e4)

        // g05 AI 网关失败
        val b5 = AutoGroupBundle(standardAutoPresets(), s1)
        b5.text.failGenerate = "ai down"
        val e5 = runOrError { b5.useCase.generate(s1, "x").toString() }
        rec("s08_autogroup_generate_revise", "g05_ai_failure=" + e5)

        // g06 revise 正常
        val books6 = listOf(
            agBook("u1", "Alpha", "Auth One", "Intro A", "k1"),
            agBook("u2", "Beta", "Auth Two", "", ""),
            agBook("u3", "Gamma", "Auth Three", "", "k2"),
        )
        val s6 = agSource(books6, listOf("Fantasy", "Existing"))
        val currentPlan = BookshelfAutoGroupPlan(
            groups = listOf(BookshelfAutoGroupPlanGroup(
                key = "k0", name = "Fantasy", description = "dx", reuseExisting = false,
                books = listOf(BookshelfAutoGroupPlanBook("u1", "Alpha", "Auth One", emptyList(), "r")),
            )),
            ignoredBooks = listOf(BookshelfAutoGroupIgnoredBook("u2", "Beta", "Auth Two", "skip")),
        )
        val b6 = AutoGroupBundle(standardAutoPresets(), s6)
        b6.text.generateResponses.add("{\"groups\":[{\"name\":\"Fantasy\",\"description\":\"new d\",\"books\":[{\"id\":\"b1\",\"reason\":\"rr\"}]}],\"ignoredBooks\":[]}")
        val progress6 = mutableListOf<String>()
        val plan6 = runBlockingStub { b6.useCase.revise(s6, currentPlan, "  Make it cleaner  ", onProgress = { p -> progress6.add(p.currentBatch.toString() + "/" + p.totalBatches) }) }
        rec("s08_autogroup_generate_revise", "g06_revise=plan:" + describePlan(plan6) + "|progress:" + progress6.joinToString(",") + "|reqs:" + b6.text.requests.joinToString("#") { describeRequestFull(it) })

        // g07 revise 空指令
        val e7 = capture { b6.useCase.revise(s6, currentPlan, "   ") }
        rec("s08_autogroup_generate_revise", "g07_revise_blank=" + e7)
    }

    @JvmStatic
    fun main(args: Array<String>) {
        runCacheBookChapters()
        runExportBookshelf()
        runAiTextFactoryExecute()
        runAiTextFactoryStreamStart()
        runCleanExecute()
        runCleanStreamStart()
        runAutoGroupPreflight()
        runAutoGroupGenerateRevise()
        print(render())
    }
}
