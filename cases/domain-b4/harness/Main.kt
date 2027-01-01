package io.legado.app.domain.usecase

import io.legado.app.data.entities.Book
import io.legado.app.data.entities.BookChapter
import io.legado.app.data.entities.BookContentProcess
import io.legado.app.data.entities.BookMigrateLog
import io.legado.app.data.entities.BookSource
import io.legado.app.data.entities.BookSourcePart
import io.legado.app.data.entities.BookSourcePartStore
import io.legado.app.data.entities.readRecord.ReadRecord
import io.legado.app.data.entities.readRecord.ReadRecordDetail
import io.legado.app.data.repository.BookRepository
import io.legado.app.data.repository.BookSourceRepository
import io.legado.app.domain.gateway.BookContentProcessGateway
import io.legado.app.domain.gateway.BookshelfAutoGroupGateway
import io.legado.app.domain.gateway.OtherSettingsGateway
import io.legado.app.domain.gateway.ReadSettingsGateway
import io.legado.app.domain.model.BookshelfAutoGroupApplyResult
import io.legado.app.domain.model.BookshelfAutoGroupIgnoredBook
import io.legado.app.domain.model.BookshelfAutoGroupOptions
import io.legado.app.domain.model.BookshelfAutoGroupPlan
import io.legado.app.domain.model.BookshelfAutoGroupPlanBook
import io.legado.app.domain.model.BookshelfAutoGroupPlanGroup
import io.legado.app.domain.model.BookshelfAutoGroupSource
import io.legado.app.domain.model.TextProcessAnchor
import io.legado.app.domain.model.settings.OtherSettings
import io.legado.app.domain.model.settings.ReadSettings
import io.legado.app.domain.usecase.readRecord.GetReadRecordOverviewUseCase
import io.legado.app.model.webBook.WebBookStubState
import io.legado.app.ui.book.readRecord.ReadBookRanking
import io.legado.app.ui.book.readRecord.ReadPeriod
import io.legado.app.ui.book.readRecord.ReadRecordOverviewUiState
import io.legado.app.utils.parseFlatJsonObject
import java.time.LocalDate
import kotlin.coroutines.Continuation
import kotlin.coroutines.EmptyCoroutineContext
import kotlin.coroutines.startCoroutine

/**
 * domain 批 4 的 JVM golden harness（只产证据，不含被测逻辑）。
 *
 * 6 个目标：GetReadRecordOverview / RelocateMarkingTarget / VerifyBookmarkTarget /
 * ApplyBookshelfAutoGroupPlan / SaveBookContentProcess / AddBook。
 * 边界替身（manual-extractions.json 内联注入）：
 *  - 数据实体与仓储接口（Book/BookSource/BookSourcePart/BookChapter/BookContentProcess/ReadRecord*、
 *    BookRepository/BookSourceRepository/BookContentProcessGateway/OtherSettingsGateway/ReadSettingsGateway）；
 *  - 平台能力（GSON 最小等价、MD5Utils、NetworkUtils.getBaseUrl、WebBook 两个 await、kotlinx.coroutines 调度、
 *    Book.migrateTo 记录钩子）；真实实现（Room/网络/文件/AppModule 装配）不在证据范围（见 README 证据边界）。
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

    private fun <T> runBlocking(block: suspend () -> T): T {
        var value: Any? = null
        var failure: Throwable? = null
        var done = false
        block.startCoroutine(
            Continuation(EmptyCoroutineContext) { result ->
                done = true
                if (result.isSuccess) value = result.getOrNull() else failure = result.exceptionOrNull()
            },
        )
        if (!done) throw IllegalStateException("suspended unexpectedly")
        val thrown = failure
        if (thrown != null) throw thrown
        @Suppress("UNCHECKED_CAST")
        return value as T
    }

    // ---------------- s01 GetReadRecordOverviewUseCase ----------------

    private fun detail(bookName: String, author: String, date: String, readTime: Long): ReadRecordDetail =
        ReadRecordDetail(bookName = bookName, bookAuthor = author, date = date, readTime = readTime)

    private fun recordRow(bookName: String, author: String, readTime: Long): ReadRecord =
        ReadRecord(bookName = bookName, bookAuthor = author, readTime = readTime)

    private fun shelfBook(name: String, author: String, total: Int, index: Int, pos: Int): Book =
        Book(name = name, author = author, totalChapterNum = total, durChapterIndex = index, durChapterPos = pos)

    private fun emitOverview(prefix: String, state: ReadRecordOverviewUiState) {
        rec("s01_read_record_overview", prefix + "head=period:" + state.period.name + "|referenceDate:" + state.referenceDate)
        rec("s01_read_record_overview", prefix + "stats=totalTime:" + state.totalTime + ",readingDays:" + state.readingDays + ",totalBooks:" + state.totalBooks + ",finishedBooks:" + state.finishedBooks + ",readingBooks:" + state.readingBooks)
        rec("s01_read_record_overview", prefix + "dailyTimeData=" + state.dailyTimeData.joinToString(",") { it.first.toString() + ":" + it.second })
        rec("s01_read_record_overview", prefix + "topBooks=" + state.topBooks.joinToString(",") { it.bookName + "|" + it.bookAuthor + "|" + it.readTime })
        rec("s01_read_record_overview", prefix + "dailyTopBook=" + state.dailyTopBook.entries.sortedBy { it.key }.joinToString(",") { it.key.toString() + ":" + it.value.first + "|" + it.value.second })
        rec("s01_read_record_overview", prefix + "allReadTimes=" + state.allReadTimes.entries.sortedBy { it.key }.joinToString(",") { it.key.toString() + ":" + it.value })
        rec("s01_read_record_overview", prefix + "allReadCounts=" + state.allReadCounts.entries.sortedBy { it.key }.joinToString(",") { it.key.toString() + ":" + it.value })
    }

    private fun runReadRecordOverview() {
        val useCase = GetReadRecordOverviewUseCase()
        val refDate = LocalDate.parse("2024-03-15")
        val details = listOf(
            detail("A", "甲", "2024-03-15", 100L),
            detail("B", "乙", "2024-03-15", 50L),
            detail("A", "甲", "2024-03-14", 30L),
            detail("C", "丙", "2024-03-10", 70L),
            detail("D", "丁", "2024-03-31", 20L),
            detail("E", "戊", "2024-02-29", 40L),
            detail("F", "己", "2024-01-05", 60L),
            detail("G", "庚", "not-a-date", 99L),
            detail("H", "辛", "2023-12-31", 25L),
        )
        val latest = listOf(
            recordRow("A", "甲", 500L),
            recordRow("B", "乙", 200L),
            recordRow("Z", "子", 999L),
        )
        val books = listOf(
            shelfBook("A", "甲", 10, 9, 5),
            shelfBook("B", "乙", 5, 4, 0),
            shelfBook("C", "丙", 0, 0, 1),
            shelfBook("D", "丁", 3, 2, 1),
            shelfBook("E", "戊", 1, 0, 10),
        )
        for (period in listOf(ReadPeriod.DAY, ReadPeriod.WEEK, ReadPeriod.MONTH, ReadPeriod.YEAR, ReadPeriod.ALL)) {
            emitOverview(period.name + "|", useCase(period, refDate, details, latest, books))
        }
    }

    // ---------------- s02 RelocateMarkingTargetUseCase ----------------

    private fun anchor(chapterIndex: Int, selected: String, before: String, after: String): TextProcessAnchor =
        TextProcessAnchor(chapterIndex = chapterIndex, chapterPosition = null, selectedText = selected,
            contextBefore = before, contextAfter = after, normalizedTextHash = "hash")

    private fun emitLocate(useCase: RelocateMarkingTargetUseCase, name: String, anchor: TextProcessAnchor,
        candidates: List<RelocateMarkingTargetUseCase.Candidate>) {
        val target = useCase.locate(anchor, candidates)
        rec("s02_relocate_marking_target", name + "=" + (if (target == null) "null" else target.chapterIndex.toString() + ":" + target.chapterPosition))
    }

    private fun runRelocate() {
        val useCase = RelocateMarkingTargetUseCase()
        emitLocate(useCase, "c01_unique_context", anchor(0, "world", "hello ", ", "),
            listOf(RelocateMarkingTargetUseCase.Candidate(1, "hello world, world!"),
                RelocateMarkingTargetUseCase.Candidate(2, "xx world yy")))
        emitLocate(useCase, "c02_tie_ambiguous", anchor(0, "X", "zz", "yy"),
            listOf(RelocateMarkingTargetUseCase.Candidate(0, "aa X bb X cc")))
        emitLocate(useCase, "c03_duplicate_candidates_tie", anchor(0, "X", "", " cd"),
            listOf(RelocateMarkingTargetUseCase.Candidate(0, "X cd"), RelocateMarkingTargetUseCase.Candidate(1, "X cd")))
        emitLocate(useCase, "c04_context_after_only", anchor(0, "one", "", " three"),
            listOf(RelocateMarkingTargetUseCase.Candidate(3, "one two one three")))
        emitLocate(useCase, "c05_context_before_only", anchor(0, "abc", "abc ", ""),
            listOf(RelocateMarkingTargetUseCase.Candidate(4, "abc abc def")))
        emitLocate(useCase, "c06_blank_selected", anchor(0, "   ", "", ""),
            listOf(RelocateMarkingTargetUseCase.Candidate(0, "abc")))
        emitLocate(useCase, "c07_no_match", anchor(0, "zzz", "", ""),
            listOf(RelocateMarkingTargetUseCase.Candidate(0, "abc")))
        emitLocate(useCase, "c08_whitespace_context_blank", anchor(0, "abc", "   ", "   "),
            listOf(RelocateMarkingTargetUseCase.Candidate(0, "abc")))
        emitLocate(useCase, "c09_overlap_non_overlapping", anchor(0, "aa", "", ""),
            listOf(RelocateMarkingTargetUseCase.Candidate(0, "aaaa")))
        emitLocate(useCase, "c10_emoji_context", anchor(0, "X", "😀", "😀"),
            listOf(RelocateMarkingTargetUseCase.Candidate(0, "😀X😀")))
        emitLocate(useCase, "c11_empty_candidates", anchor(0, "abc", "", ""), emptyList())
    }

    // ---------------- s03 VerifyBookmarkTargetUseCase ----------------

    private fun emitVerify(useCase: VerifyBookmarkTargetUseCase, name: String, current: String, target: String?,
        storedUrl: String, storedName: String) {
        val verdict = useCase.verify(current, target, storedUrl, storedName)
        val text = when (verdict) {
            is BookmarkTargetVerdict.Match -> "Match"
            is BookmarkTargetVerdict.ContentMismatch -> "ContentMismatch"
            is BookmarkTargetVerdict.SourceChanged -> "SourceChanged|stored=" + verdict.storedBookUrl
            is BookmarkTargetVerdict.TitleMismatch -> "TitleMismatch"
        }
        rec("s03_verify_bookmark_target", name + "=" + text)
    }

    private fun runVerify() {
        val useCase = VerifyBookmarkTargetUseCase()
        emitVerify(useCase, "v01_same_match", "u1", "第2章", "u1", "第2章")
        emitVerify(useCase, "v02_empty_stored_url", "u1", "第2章", "", "第2章")
        emitVerify(useCase, "v03_blank_stored_url", "u1", "第2章", "   ", "第2章")
        emitVerify(useCase, "v04_source_changed", "u2", "第2章", "u1", "第2章")
        emitVerify(useCase, "v05_source_precedence", "u2", "第3章", "u1", "第2章")
        emitVerify(useCase, "v06_null_target_title", "u1", null, "u1", "第2章")
        emitVerify(useCase, "v07_title_mismatch", "u1", "第3章", "u1", "第2章")
        emitVerify(useCase, "v08_stored_name_blank", "u1", "第3章", "u1", "  ")
        emitVerify(useCase, "v09_null_target_match", "u1", null, "", "第2章")
        emitVerify(useCase, "v10_stored_url_diff_blank_name", "u1", null, "u2", "")
    }

    // ---------------- s04 ApplyBookshelfAutoGroupPlanUseCase ----------------

    private class FakeGroupGateway : BookshelfAutoGroupGateway {
        val calls = mutableListOf<String>()
        override suspend fun loadSource(): BookshelfAutoGroupSource = BookshelfAutoGroupSource(emptyList(), emptyList())
        override suspend fun applyPlan(plan: BookshelfAutoGroupPlan, options: BookshelfAutoGroupOptions): BookshelfAutoGroupApplyResult {
            calls.add("applyPlan(groups=" + plan.groups.joinToString(";") { g -> g.name + "|" + g.reuseExisting + "|" + g.books.joinToString(",") { it.bookUrl } }
                + ",ignored=" + plan.ignoredBooks.joinToString(",") { it.bookUrl }
                + ",options=" + options.incrementalOnly + "/" + options.includeBookIntro + "/" + options.enableDeepThinking + ")")
            return BookshelfAutoGroupApplyResult(
                createdGroupCount = 1,
                reusedGroupCount = 2,
                updatedBookCount = plan.assignedBookCount,
                ignoredBookCount = plan.ignoredBooks.size,
            )
        }
    }

    private fun planBook(url: String): BookshelfAutoGroupPlanBook =
        BookshelfAutoGroupPlanBook(bookUrl = url, name = "n-" + url, author = "a", currentGroupNames = emptyList(), reason = "")

    private fun planGroup(key: String, name: String, desc: String, books: List<BookshelfAutoGroupPlanBook>): BookshelfAutoGroupPlanGroup =
        BookshelfAutoGroupPlanGroup(key = key, name = name, description = desc, reuseExisting = false, books = books)

    private fun ignoredBook(url: String): BookshelfAutoGroupIgnoredBook =
        BookshelfAutoGroupIgnoredBook(bookUrl = url, name = "i-" + url, author = "a", reason = "")

    private fun groupsText(groups: List<BookshelfAutoGroupPlanGroup>): String =
        groups.joinToString(";") { g -> g.key + "|" + g.name + "|" + g.description + "|" + g.reuseExisting + "|" + g.books.joinToString(",") { it.bookUrl } }

    private fun runApplyGroup() {
        val fake = FakeGroupGateway()
        val useCase = ApplyBookshelfAutoGroupPlanUseCase(fake)
        val plan = BookshelfAutoGroupPlan(
            groups = listOf(
                planGroup("k1", " 组A ", "d1", listOf(planBook("u1"), planBook("u2"))),
                planGroup("k2", "组A", "d2", listOf(planBook("u2"), planBook("u3"))),
                planGroup("k3", "   ", "d3", listOf(planBook("u9"))),
                planGroup("k4", "123456789012345678901234567890", "d4", listOf(planBook("u4"))),
                planGroup("k5", "组B", "d5", listOf(planBook("u1"))),
                planGroup("k6", " 组A", "d6", listOf(planBook("u5"))),
                planGroup("k7", " 组A ", "d7", listOf(planBook("u6"))),
            ),
            ignoredBooks = listOf(ignoredBook("u1"), ignoredBook("u7"), ignoredBook("u7"), ignoredBook("u8")),
        )
        val normalized = useCase.normalize(plan, setOf("组A"))
        rec("s04_apply_bookshelf_auto_group_plan", "p01.normalized=" + groupsText(normalized.groups))
        rec("s04_apply_bookshelf_auto_group_plan", "p01.ignored=" + normalized.ignoredBooks.joinToString(",") { it.bookUrl })
        val options = BookshelfAutoGroupOptions(incrementalOnly = false, includeBookIntro = true, enableDeepThinking = true)
        val result = runBlocking { useCase.execute(plan, options) }
        rec("s04_apply_bookshelf_auto_group_plan", "p01.calls=" + fake.calls.joinToString(" ; "))
        rec("s04_apply_bookshelf_auto_group_plan", "p01.result=" + result.createdGroupCount + "," + result.reusedGroupCount + "," + result.updatedBookCount + "," + result.ignoredBookCount)

        fake.calls.clear()
        val emptyPlan = BookshelfAutoGroupPlan(
            groups = listOf(
                planGroup("e1", "  ", "d", listOf(planBook("a"))),
                planGroup("e2", "X", "d", emptyList()),
                planGroup("e3", "Y", "d", emptyList()),
            ),
            ignoredBooks = listOf(ignoredBook("i1")),
        )
        val err = runCatching { runBlocking { useCase.execute(emptyPlan, options) } }.exceptionOrNull()
        rec("s04_apply_bookshelf_auto_group_plan", "p02.error=" + (err?.message ?: "none"))
        rec("s04_apply_bookshelf_auto_group_plan", "p02.calls=" + fake.calls.size)

        val emptyPlan2 = BookshelfAutoGroupPlan(
            groups = emptyList(),
            ignoredBooks = listOf(ignoredBook("i1"), ignoredBook("i1"), ignoredBook("i2")),
        )
        val normalized2 = useCase.normalize(emptyPlan2)
        rec("s04_apply_bookshelf_auto_group_plan", "p03.groups=" + normalized2.groups.size)
        rec("s04_apply_bookshelf_auto_group_plan", "p03.ignored=" + normalized2.ignoredBooks.joinToString(",") { it.bookUrl })
    }

    // ---------------- s05 SaveBookContentProcessUseCase ----------------

    private class FakeProcessGateway : BookContentProcessGateway {
        val log = mutableListOf<String>()
        override suspend fun nextOrder(bookUrl: String): Int {
            log.add("nextOrder(bookUrl=" + bookUrl + ")")
            return 7
        }
        override suspend fun upsert(process: BookContentProcess) {
            log.add("upsert(bookUrl=" + process.bookUrl + ",chapterIndex=" + process.chapterIndex
                + ",kind=" + process.kind + ",stage=" + process.stage + ",target=" + process.target
                + ",source=" + process.source + ",aiArtifactId=" + process.aiArtifactId
                + ",sourceContentHash=" + process.sourceContentHash + ",sortOrder=" + process.sortOrder + ")")
        }
    }

    private fun uuidFormat(id: String): String {
        if (id.length != 36) return "false"
        val dashes = setOf(8, 13, 18, 23)
        for (i in id.indices) {
            val c = id[i]
            if (dashes.contains(i)) {
                if (c != '-') return "false"
            } else if (!((c in '0'..'9') || (c in 'a'..'f') || (c in 'A'..'F'))) {
                return "false"
            }
        }
        return "true"
    }

    private fun anchorText(map: Map<String, Any?>): String =
        listOf("chapterIndex", "chapterPosition", "selectedText", "contextBefore", "contextAfter", "normalizedTextHash")
            .joinToString("|") { it + "=" + (map[it]?.toString() ?: "null") }

    private fun actionText(map: Map<String, Any?>): String =
        listOf("type", "replacement", "text").joinToString("|") { it + "=" + (map[it]?.toString() ?: "null") }

    private fun emitSaved(name: String, gateway: FakeProcessGateway, process: BookContentProcess) {
        rec("s05_save_book_content_process", name + ".process=bookUrl:" + process.bookUrl + ",chapterIndex:" + process.chapterIndex
            + ",kind:" + process.kind + ",stage:" + process.stage + ",target:" + process.target + ",source:" + process.source
            + ",aiArtifactId:" + process.aiArtifactId + ",sourceContentHash:" + process.sourceContentHash
            + ",sortOrder:" + process.sortOrder + ",enabled:" + process.enabled + ",status:" + process.status
            + ",schemaVersion:" + process.schemaVersion + ",createdEqUpdated:" + (process.createdAt == process.updatedAt)
            + ",createdPositive:" + (process.createdAt > 0) + ",idLen:" + process.id.length + ",idFormat:" + uuidFormat(process.id))
        rec("s05_save_book_content_process", name + ".anchor=" + anchorText(parseFlatJsonObject(process.anchorJson)))
        rec("s05_save_book_content_process", name + ".action=" + actionText(parseFlatJsonObject(process.actionJson)))
        rec("s05_save_book_content_process", name + ".gateway=" + gateway.log.joinToString(" ; "))
    }

    private fun runSaveProcess() {
        val g1 = FakeProcessGateway()
        val p1 = runBlocking {
            SaveBookContentProcessUseCase(g1).saveReplacement("b1", 2, 10, " hello world ", "pre", "post", " new text ")
        }.getOrThrow()
        emitSaved("r01_replace_defaults", g1, p1)

        val g2 = FakeProcessGateway()
        val p2 = runBlocking {
            SaveBookContentProcessUseCase(g2).saveReplacement("b2", 3, 4, " remove me ", "  before ", " after  ", "   ")
        }.getOrThrow()
        emitSaved("r02_delete", g2, p2)

        val g3 = FakeProcessGateway()
        val p3 = runBlocking {
            SaveBookContentProcessUseCase(g3).saveReplacement("b3", 5, 0, "a\n  b  ", "", "tail", " x\n y ",
                "ai_rewrite", "user", "art-1", "hash-1")
        }.getOrThrow()
        emitSaved("r03_custom_meta_newlines", g3, p3)

        val g4 = FakeProcessGateway()
        val r4 = runBlocking { SaveBookContentProcessUseCase(g4).saveReplacement("b4", 0, 0, "  \n\t ", "", "", "z") }
        val e4 = r4.exceptionOrNull()
        rec("s05_save_book_content_process", "r04_empty_selected.error=" + (e4?.message ?: "none"))
        rec("s05_save_book_content_process", "r04_empty_selected.gateway=" + g4.log.joinToString(" ; "))

        val g5 = FakeProcessGateway()
        val r5 = runBlocking { SaveBookContentProcessUseCase(g5).saveReplacement("b5", 0, 0, " same ", "", "", "same") }
        val e5 = r5.exceptionOrNull()
        rec("s05_save_book_content_process", "r05_unchanged.error=" + (e5?.message ?: "none"))
        rec("s05_save_book_content_process", "r05_unchanged.gateway=" + g5.log.joinToString(" ; "))
    }

    // ---------------- s06 AddBookUseCase ----------------

    private class FakeBookRepository : BookRepository {
        val log = mutableListOf<String>()
        val byUrl = mutableMapOf<String, Book>()
        val byName = mutableMapOf<String, Book>()
        var minOrderValue: Int = 10
        override suspend fun getBook(bookUrl: String): Book? {
            log.add("getBook(url=" + bookUrl + ")")
            return byUrl[bookUrl]
        }
        override suspend fun getBook(name: String, author: String): Book? {
            log.add("getBook(name=" + name + ",author=" + author + ")")
            return byName[name + "|" + author]
        }
        override suspend fun insert(book: Book) {
            log.add("insert(bookUrl=" + book.bookUrl + ",name=" + book.name + ",author=" + book.author + ",order=" + book.order + ")")
        }
        override suspend fun insertChapters(vararg chapters: BookChapter) {
            log.add("insertChapters(urls=" + chapters.joinToString(",") { it.title } + ")")
        }
        override suspend fun getMinOrder(): Int {
            log.add("getMinOrder()")
            return minOrderValue
        }
    }

    private class FakeBookSourceRepository : BookSourceRepository {
        val log = mutableListOf<String>()
        var addBookSource: BookSource? = null
        var parts: List<BookSourcePart> = emptyList()
        override suspend fun getBookSourceAddBook(baseUrl: String): BookSource? {
            log.add("getBookSourceAddBook(baseUrl=" + baseUrl + ")")
            return addBookSource
        }
        override suspend fun getHasBookUrlPattern(): List<BookSourcePart> {
            log.add("getHasBookUrlPattern()")
            return parts
        }
    }

    private class FakeOtherSettingsGateway(private val replace: Boolean) : OtherSettingsGateway {
        override val currentSettings: OtherSettings = OtherSettings(replaceEnableDefault = replace)
    }

    private class FakeReadSettingsGateway(private val convert: Int) : ReadSettingsGateway {
        override val currentSettings: ReadSettings = ReadSettings(chineseConverterType = convert)
    }

    private class AddEnv {
        val repo = FakeBookRepository()
        val sourceRepo = FakeBookSourceRepository()
        val progress = mutableListOf<Int>()
        fun reset() {
            WebBookStubState.reset()
            BookMigrateLog.clear()
            BookSourcePartStore.reset()
        }
    }

    private fun executeAdd(env: AddEnv, bookUrls: String, replace: Boolean = true, convert: Int = 0): Int {
        val useCase = AddBookUseCase(env.repo, env.sourceRepo, FakeOtherSettingsGateway(replace), FakeReadSettingsGateway(convert))
        return runBlocking { useCase.execute(bookUrls) { count -> env.progress.add(count) } }
    }

    private fun emitAdd(name: String, env: AddEnv, result: Int) {
        rec("s06_add_book", name + ".result=" + result)
        rec("s06_add_book", name + ".progress=" + env.progress.joinToString(","))
        rec("s06_add_book", name + ".repo=" + env.repo.log.joinToString(" ; "))
        rec("s06_add_book", name + ".source=" + env.sourceRepo.log.joinToString(" ; "))
        rec("s06_add_book", name + ".web=" + WebBookStubState.log.joinToString(" ; "))
        rec("s06_add_book", name + ".migrate=" + BookMigrateLog.entries.joinToString(" ; "))
    }

    private fun runAddBook() {
        // a01: 新书 + getBookSourceAddBook 命中
        run {
            val env = AddEnv(); env.reset()
            env.sourceRepo.addBookSource = BookSource(bookSourceUrl = "srcA", bookSourceName = "源A")
            WebBookStubState.infoHandler = { _src, book ->
                book.name = "BookOne"; book.author = "AuthOne"; book
            }
            val result = executeAdd(env, "https://example.com/book/1\n")
            emitAdd("a01_add_new_by_source", env, result)
        }
        // a02: 已存在 URL + 空行（hasBookUrlPattern 仍在循环前取一次）
        run {
            val env = AddEnv(); env.reset()
            env.repo.byUrl["https://existing.com/b1"] = Book(bookUrl = "https://existing.com/b1", name = "Existing", author = "EA")
            val result = executeAdd(env, "  https://existing.com/b1  \n\n   \n")
            emitAdd("a02_existing_url_and_blank_lines", env, result)
        }
        // a03: baseUrl 非法跳过；无路径斜杠的 https URL 取整串
        run {
            val env = AddEnv(); env.reset()
            val result = executeAdd(env, "ftp://x/a\nnot a url\nhttps://noslash.example.com\n")
            emitAdd("a03_baseurl_invalid_skipped", env, result)
        }
        // a04: 正则兜底（null / 异常 / 非法正则 / 子串不匹配 / 全串匹配）
        run {
            val env = AddEnv(); env.reset()
            val parts = listOf("p1", "p2", "p3", "p4", "p6", "p5").map { BookSourcePart(bookSourceUrl = it) }
            env.sourceRepo.parts = parts
            BookSourcePartStore.sources["p1"] = null
            BookSourcePartStore.sources["p2"] = BookSource(bookSourceUrl = "srcP2", bookSourceName = "源P2", bookUrlPattern = null)
            BookSourcePartStore.throwing.add("p3")
            BookSourcePartStore.sources["p4"] = BookSource(bookSourceUrl = "srcP4", bookSourceName = "源P4", bookUrlPattern = "[")
            BookSourcePartStore.sources["p6"] = BookSource(bookSourceUrl = "srcP6", bookSourceName = "源P6", bookUrlPattern = "match")
            BookSourcePartStore.sources["p5"] = BookSource(bookSourceUrl = "srcP5", bookSourceName = "源P5", bookUrlPattern = "https://match\\.example\\.com/\\d{1,3}")
            WebBookStubState.infoHandler = { _src, book ->
                book.name = "BookR"; book.author = "AuthR"; book
            }
            val result = executeAdd(env, "https://match.example.com/42")
            emitAdd("a04_regex_fallback_match", env, result)
        }
        // a05: 同书已存在 -> 取目录 + migrateTo + insert + insertChapters
        run {
            val env = AddEnv(); env.reset()
            env.sourceRepo.addBookSource = BookSource(bookSourceUrl = "srcM", bookSourceName = "源M")
            env.repo.byName["BookM|AuthM"] = Book(bookUrl = "old-url", name = "BookM", author = "AuthM")
            WebBookStubState.infoHandler = { _src, book ->
                book.name = "BookM"; book.author = "AuthM"; book
            }
            WebBookStubState.chapterHandler = { _src, _book ->
                Result.success(listOf(BookChapter(title = "Ch1"), BookChapter(title = "Ch2"), BookChapter(title = "Ch3")))
            }
            val result = executeAdd(env, "https://m.example.com/b", replace = false, convert = 1)
            emitAdd("a05_existing_book_migrate", env, result)
        }
        // a06: 第一章取目录失败被 runCatching 吞掉，第二条成功
        run {
            val env = AddEnv(); env.reset()
            env.sourceRepo.addBookSource = BookSource(bookSourceUrl = "srcF", bookSourceName = "源F")
            env.repo.byName["FailBook|AuthF"] = Book(bookUrl = "old-f", name = "FailBook", author = "AuthF")
            val m = mapOf("https://f.example.com/b" to "srcF", "https://ok.example.com/b" to "srcF")
            WebBookStubState.infoHandler = { _src, book ->
                if (book.bookUrl.startsWith("https://f.")) {
                    book.name = "FailBook"; book.author = "AuthF"
                } else {
                    book.name = "OkBook"; book.author = "AuthOk"
                }
                book
            }
            WebBookStubState.chapterHandler = { _src, _book ->
                Result.failure(IllegalStateException("toc-boom"))
            }
            val result = executeAdd(env, "https://f.example.com/b\nhttps://ok.example.com/b")
            emitAdd("a06_chapter_failure_run_catching", env, result)
        }
        // a07: getBookInfoAwait 抛错被 runCatching 吞掉
        run {
            val env = AddEnv(); env.reset()
            env.sourceRepo.addBookSource = BookSource(bookSourceUrl = "srcE", bookSourceName = "源E")
            WebBookStubState.infoHandler = { _src, _book -> throw IllegalStateException("info-boom") }
            val result = executeAdd(env, "https://e.example.com/b")
            emitAdd("a07_info_failure_caught", env, result)
        }
        // a08: 找不到书源直接跳过
        run {
            val env = AddEnv(); env.reset()
            val result = executeAdd(env, "https://n.example.com/book")
            emitAdd("a08_no_source_found", env, result)
        }
    }

    @JvmStatic
    fun main(args: Array<String>) {
        runReadRecordOverview()
        runRelocate()
        runVerify()
        runApplyGroup()
        runSaveProcess()
        runAddBook()
        print(render())
    }
}
