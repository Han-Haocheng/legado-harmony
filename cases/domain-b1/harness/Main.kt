package io.legado.app.domain.usecase

import io.legado.app.data.entities.SearchBook
import io.legado.app.data.repository.SearchRepository
import io.legado.app.domain.gateway.AppStartupGateway
import io.legado.app.domain.gateway.BackupRestoreGateway
import io.legado.app.domain.gateway.BookSourceCheckGateway
import io.legado.app.domain.gateway.DatabaseMaintenanceGateway
import io.legado.app.domain.gateway.DirectLinkRule
import io.legado.app.domain.gateway.DirectLinkSettingsGateway
import io.legado.app.domain.gateway.LocalPasswordGateway
import io.legado.app.domain.gateway.OtherConfigSystemGateway
import io.legado.app.domain.model.BookGroupAssignment
import io.legado.app.domain.repository.BookDomainRepository
import kotlin.coroutines.Continuation
import kotlin.coroutines.EmptyCoroutineContext
import kotlin.coroutines.resume
import kotlin.coroutines.startCoroutine
import kotlin.coroutines.suspendCoroutine

/**
 * domain 批 1 的 JVM golden harness —— 只产证据，不含被测逻辑。
 *
 * 观察面：8 个文件都是薄壳（7 个委托 usecase + 1 个声明文件），可比对的是：
 *   1) 委托到了哪个 Gateway/Repository 方法、参数顺序与取值（Fake.log）；
 *   2) 是否真的挂起到委托返回（Gate：未放开前用例不完成）；
 *   3) 异常是否透出（usecase 不吞）；
 *   4) UpdateBooksGroupUseCase 的 mapNotNull 语义（只提交 group 变化的行、空 bookUrls 不查库）；
 *   5) OtherConfigAuxiliaryGateways 的 DirectLinkRule 默认值与三个接口的方法名（反射）。
 * 真实 Gateway/Repository 实现与 Room/文件/网络不在证据范围内（见 README 证据边界）。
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

    private class LaunchState {
        var done: Boolean = false
        var failure: Throwable? = null
    }

    private fun launch(block: suspend () -> Unit): LaunchState {
        val state = LaunchState()
        block.startCoroutine(
            Continuation(EmptyCoroutineContext) { result ->
                state.done = true
                if (result.isFailure) state.failure = result.exceptionOrNull()
            },
        )
        return state
    }

    private class Gate {
        private var cont: Continuation<Unit>? = null
        suspend fun wait(): Unit = suspendCoroutine { c -> cont = c }
        fun open() {
            val c = cont
            cont = null
            c?.resume(Unit)
        }
    }

    private fun logOf(log: List<String>): String = log.joinToString(" ; ")

    private fun methodNames(cls: Class<*>): String =
        cls.declaredMethods.map { it.name }.filter { !it.contains("$") }.sorted().joinToString(",")

    private class FakeAppStartup(private val gate: Gate?) : AppStartupGateway {
        val log = mutableListOf<String>()
        var boom: String? = null
        override suspend fun deleteNotShelfBooks() {
            log.add("AppStartupGateway.deleteNotShelfBooks()")
            gate?.wait()
            boom?.let { throw IllegalStateException(it) }
        }
    }

    private class FakeBackup(private val gate: Gate?) : BackupRestoreGateway {
        val log = mutableListOf<String>()
        var backupBoom: String? = null
        var restoreBoom: String? = null
        override suspend fun backup(path: String?, mode: String) {
            log.add("BackupRestoreGateway.backup(path=" + (path ?: "null") + ",mode=" + mode + ")")
            gate?.wait()
            backupBoom?.let { throw IllegalStateException(it) }
        }
        override suspend fun restoreLocal(uri: String) {
            log.add("BackupRestoreGateway.restoreLocal(uri=" + uri + ")")
            restoreBoom?.let { throw IllegalStateException(it) }
        }
    }

    private class FakeBookSourceCheck(private val gate: Gate?) : BookSourceCheckGateway {
        val log = mutableListOf<String>()
        var boom: String? = null
        override suspend fun check(sourceIds: Set<String>, keyword: String) {
            log.add("BookSourceCheckGateway.check(ids=" + sourceIds.sorted().joinToString(",") + ",keyword=" + keyword + ")")
            gate?.wait()
            boom?.let { throw IllegalStateException(it) }
        }
    }

    private class FakeBookDomain(
        private val gate: Gate? = null,
        private val assignments: List<BookGroupAssignment> = emptyList(),
    ) : BookDomainRepository {
        val log = mutableListOf<String>()
        var getBoom: String? = null
        var updateBoom: String? = null
        var removeBoom: String? = null
        var lastUpdate: List<BookGroupAssignment>? = null
        override suspend fun getBookGroupAssignments(bookUrls: Set<String>): List<BookGroupAssignment> {
            log.add("BookDomainRepository.getBookGroupAssignments(bookUrls=" + bookUrls.sorted().joinToString(",") + ")")
            gate?.wait()
            getBoom?.let { throw IllegalStateException(it) }
            return assignments
        }
        override suspend fun updateBookGroups(assignments: List<BookGroupAssignment>) {
            log.add("BookDomainRepository.updateBookGroups(assignments=" + assignments.joinToString(",") { it.bookUrl + ":" + it.group } + ")")
            lastUpdate = assignments
            updateBoom?.let { throw IllegalStateException(it) }
        }
        override suspend fun removeGroupFromBooks(groupId: Long) {
            log.add("BookDomainRepository.removeGroupFromBooks(groupId=" + groupId + ")")
            gate?.wait()
            removeBoom?.let { throw IllegalStateException(it) }
        }
    }

    private class FakeSearchRepository(private val gate: Gate?) : SearchRepository {
        val log = mutableListOf<String>()
        var boom: String? = null
        var lastBooks: List<SearchBook>? = null
        override suspend fun saveSearchBooks(books: List<SearchBook>) {
            lastBooks = books
            log.add("SearchRepository.saveSearchBooks(books=" + books.joinToString(",") { it.bookUrl } + ")")
            gate?.wait()
            boom?.let { throw IllegalStateException(it) }
        }
    }

    private class FakeDatabaseMaintenance : DatabaseMaintenanceGateway {
        val log = mutableListOf<String>()
        var boom: String? = null
        override fun shrink() {
            log.add("DatabaseMaintenanceGateway.shrink()")
            boom?.let { throw IllegalStateException(it) }
        }
    }

    @JvmStatic
    fun main(args: Array<String>) {
        // s01 AppStartupMaintenanceUseCase
        run {
            val gate = Gate()
            val fake = FakeAppStartup(gate)
            val state = launch { AppStartupMaintenanceUseCase(fake).deleteNotShelfBooks() }
            rec("s01_app_startup_maintenance", "call=" + logOf(fake.log))
            rec("s01_app_startup_maintenance", "count=" + fake.log.size)
            rec("s01_app_startup_maintenance", "awaitBeforeOpen=" + state.done)
            gate.open()
            rec("s01_app_startup_maintenance", "awaitAfterOpen=" + state.done)
            val errFake = FakeAppStartup(null).also { it.boom = "startup-boom" }
            val err = runCatching { runBlocking { AppStartupMaintenanceUseCase(errFake).deleteNotShelfBooks() } }.exceptionOrNull()
            rec("s01_app_startup_maintenance", "error=" + (err?.message ?: "none"))
        }

        // s02 BackupRestoreUseCase
        run {
            val gate = Gate()
            val gateFake = FakeBackup(gate)
            val state = launch { BackupRestoreUseCase(gateFake).backup("download/x.zip", "local") }
            rec("s02_backup_restore", "awaitBeforeOpen=" + state.done)
            gate.open()
            rec("s02_backup_restore", "awaitAfterOpen=" + state.done)
            rec("s02_backup_restore", "gateCall=" + logOf(gateFake.log))
            val fake = FakeBackup(null)
            val useCase = BackupRestoreUseCase(fake)
            runBlocking { useCase.backup(null, "webdav") }
            runBlocking { useCase.restoreLocal("file://docs/restore.zip") }
            rec("s02_backup_restore", "calls=" + logOf(fake.log))
            rec("s02_backup_restore", "count=" + fake.log.size)
            val backupErr = runCatching {
                runBlocking { BackupRestoreUseCase(FakeBackup(null).also { it.backupBoom = "backup-boom" }).backup(null, "both") }
            }.exceptionOrNull()
            rec("s02_backup_restore", "backupError=" + (backupErr?.message ?: "none"))
            val restoreErr = runCatching {
                runBlocking { BackupRestoreUseCase(FakeBackup(null).also { it.restoreBoom = "restore-boom" }).restoreLocal("file://x") }
            }.exceptionOrNull()
            rec("s02_backup_restore", "restoreError=" + (restoreErr?.message ?: "none"))
        }

        // s03 StartBookSourceCheckUseCase
        run {
            val gate = Gate()
            val gateFake = FakeBookSourceCheck(gate)
            val state = launch { StartBookSourceCheckUseCase(gateFake).invoke(setOf("s3", "s1", "s2"), "修仙") }
            rec("s03_book_source_check", "call=" + logOf(gateFake.log))
            rec("s03_book_source_check", "count=" + gateFake.log.size)
            rec("s03_book_source_check", "awaitBeforeOpen=" + state.done)
            gate.open()
            rec("s03_book_source_check", "awaitAfterOpen=" + state.done)
            val emptyFake = FakeBookSourceCheck(null)
            runBlocking { StartBookSourceCheckUseCase(emptyFake).invoke(emptySet(), "") }
            rec("s03_book_source_check", "emptyCall=" + logOf(emptyFake.log))
            val errFake = FakeBookSourceCheck(null).also { it.boom = "check-boom" }
            val err = runCatching { runBlocking { StartBookSourceCheckUseCase(errFake).invoke(setOf("x"), "k") } }.exceptionOrNull()
            rec("s03_book_source_check", "error=" + (err?.message ?: "none"))
        }

        // s04 RemoveBookGroupAssignmentUseCase
        run {
            val gate = Gate()
            val gateFake = FakeBookDomain(gate = gate)
            val state = launch { RemoveBookGroupAssignmentUseCase(gateFake).execute(5L) }
            rec("s04_remove_book_group_assignment", "call=" + logOf(gateFake.log))
            rec("s04_remove_book_group_assignment", "count=" + gateFake.log.size)
            rec("s04_remove_book_group_assignment", "awaitBeforeOpen=" + state.done)
            gate.open()
            rec("s04_remove_book_group_assignment", "awaitAfterOpen=" + state.done)
            val errFake = FakeBookDomain().also { it.removeBoom = "remove-boom" }
            val err = runCatching { runBlocking { RemoveBookGroupAssignmentUseCase(errFake).execute(0L) } }.exceptionOrNull()
            rec("s04_remove_book_group_assignment", "error=" + (err?.message ?: "none"))
            rec("s04_remove_book_group_assignment", "errorCall=" + logOf(errFake.log))
        }

        // s05 SaveSearchBooksUseCase
        run {
            val gate = Gate()
            val gateFake = FakeSearchRepository(gate)
            val state = launch { SaveSearchBooksUseCase(gateFake).save(SearchBook(bookUrl = "u1", name = "书一")) }
            rec("s05_save_search_books", "oneCall=" + logOf(gateFake.log))
            rec("s05_save_search_books", "awaitBeforeOpen=" + state.done)
            gate.open()
            rec("s05_save_search_books", "awaitAfterOpen=" + state.done)
            val fake = FakeSearchRepository(null)
            val useCase = SaveSearchBooksUseCase(fake)
            val bookList = listOf(SearchBook(bookUrl = "u2", name = "书二"), SearchBook(bookUrl = "u3", name = "书三"))
            runBlocking { useCase.save(bookList) }
            rec("s05_save_search_books", "listSameReference=" + (fake.lastBooks === bookList))
            runBlocking { useCase.save(emptyList()) }
            rec("s05_save_search_books", "listCalls=" + logOf(fake.log))
            rec("s05_save_search_books", "listCount=" + fake.log.size)
            val errFake = FakeSearchRepository(null).also { it.boom = "save-boom" }
            val err = runCatching { runBlocking { SaveSearchBooksUseCase(errFake).save(SearchBook(bookUrl = "u9")) } }.exceptionOrNull()
            rec("s05_save_search_books", "error=" + (err?.message ?: "none"))
        }

        // s06 ShrinkDatabaseUseCase（上游 execute 为同步 fun；本端 gateway 统一 Promise，比较只取调用路由与异常透出）
        run {
            val fake = FakeDatabaseMaintenance()
            ShrinkDatabaseUseCase(fake).execute()
            rec("s06_shrink_database", "call=" + logOf(fake.log))
            rec("s06_shrink_database", "count=" + fake.log.size)
            val errFake = FakeDatabaseMaintenance().also { it.boom = "shrink-boom" }
            val err = runCatching { ShrinkDatabaseUseCase(errFake).execute() }.exceptionOrNull()
            rec("s06_shrink_database", "error=" + (err?.message ?: "none"))
        }

        // s07 UpdateBooksGroupUseCase
        run {
            val repoA = FakeBookDomain(assignments = listOf(
                BookGroupAssignment("u1", 1L),
                BookGroupAssignment("u2", 7L),
                BookGroupAssignment("u3", 3L),
            ))
            runBlocking { UpdateBooksGroupUseCase(repoA).replaceGroup(setOf("u1", "u2", "u3"), 7L) }
            rec("s07_update_books_group", "replace.calls=" + logOf(repoA.log))
            val seen = mutableListOf<Long>()
            val repoB = FakeBookDomain(assignments = listOf(BookGroupAssignment("u1", 1L), BookGroupAssignment("u2", 2L)))
            runBlocking {
                UpdateBooksGroupUseCase(repoB).updateGroups(setOf("u1", "u2")) { g ->
                    seen.add(g)
                    g + 10L
                }
            }
            rec("s07_update_books_group", "update.inputs=" + seen.joinToString(","))
            rec("s07_update_books_group", "update.calls=" + logOf(repoB.log))
            var transformCalled = false
            val repoC = FakeBookDomain(assignments = listOf(BookGroupAssignment("u1", 1L)))
            runBlocking {
                UpdateBooksGroupUseCase(repoC).updateGroups(emptySet()) {
                    transformCalled = true
                    it + 1L
                }
            }
            rec("s07_update_books_group", "empty.calls=" + (if (repoC.log.isEmpty()) "none" else logOf(repoC.log)))
            rec("s07_update_books_group", "empty.transformCalled=" + transformCalled)
            val repoD = FakeBookDomain(assignments = listOf(BookGroupAssignment("u1", 5L)))
            runBlocking { UpdateBooksGroupUseCase(repoD).updateGroups(setOf("u1")) { it } }
            rec("s07_update_books_group", "nochange.calls=" + logOf(repoD.log))
            val gate = Gate()
            val repoE = FakeBookDomain(gate = gate, assignments = listOf(BookGroupAssignment("u1", 1L)))
            val state = launch { UpdateBooksGroupUseCase(repoE).replaceGroup(setOf("u1"), 9L) }
            rec("s07_update_books_group", "awaitBeforeOpen=" + state.done)
            gate.open()
            rec("s07_update_books_group", "awaitAfterOpen=" + state.done)
            val getErrRepo = FakeBookDomain().also { it.getBoom = "get-boom" }
            val e1 = runCatching {
                runBlocking { UpdateBooksGroupUseCase(getErrRepo).updateGroups(setOf("u1")) { it + 1L } }
            }.exceptionOrNull()
            rec("s07_update_books_group", "getError=" + (e1?.message ?: "none"))
            val updErrRepo = FakeBookDomain(assignments = listOf(BookGroupAssignment("u1", 1L)))
                .also { it.updateBoom = "update-boom" }
            val e2 = runCatching { runBlocking { UpdateBooksGroupUseCase(updErrRepo).replaceGroup(setOf("u1"), 3L) } }.exceptionOrNull()
            rec("s07_update_books_group", "updateError=" + (e2?.message ?: "none"))
        }

        // s08 OtherConfigAuxiliaryGateways（DirectLinkRule 默认值 + 三个接口的方法名）
        run {
            val rule = DirectLinkRule("u", "d", "s")
            rec("s08_other_config_auxiliary", "defaultRule=uploadUrl:" + rule.uploadUrl + ",downloadUrlRule:" + rule.downloadUrlRule + ",summary:" + rule.summary + ",compress:" + rule.compress)
            val explicit = DirectLinkRule(uploadUrl = "u2", downloadUrlRule = "d2", summary = "s2", compress = true)
            rec("s08_other_config_auxiliary", "explicitRule=uploadUrl:" + explicit.uploadUrl + ",downloadUrlRule:" + explicit.downloadUrlRule + ",summary:" + explicit.summary + ",compress:" + explicit.compress)
            rec("s08_other_config_auxiliary", "DirectLinkSettingsGateway.methods=" + methodNames(DirectLinkSettingsGateway::class.java))
            rec("s08_other_config_auxiliary", "LocalPasswordGateway.methods=" + methodNames(LocalPasswordGateway::class.java))
            rec("s08_other_config_auxiliary", "OtherConfigSystemGateway.methods=" + methodNames(OtherConfigSystemGateway::class.java))
        }

        print(render())
    }
}
