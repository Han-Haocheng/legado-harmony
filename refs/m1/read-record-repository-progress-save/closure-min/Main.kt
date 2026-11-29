package io.legado.app.stub.readrecord

import io.legado.app.data.AppDatabase
import io.legado.app.data.dao.BookDao
import io.legado.app.data.entities.Book
import io.legado.app.data.entities.readRecord.ReadRecord
import io.legado.app.data.entities.readRecord.ReadRecordAliasAction
import io.legado.app.data.entities.readRecord.ReadRecordAliasDecision
import io.legado.app.data.entities.readRecord.ReadRecordDetail
import io.legado.app.data.entities.readRecord.ReadRecordIdentity
import io.legado.app.data.entities.readRecord.ReadRecordSession
import io.legado.app.data.repository.ReadRecordRepository
import io.legado.app.data.repository.SettingsRepository
import java.util.TimeZone
import kotlin.coroutines.Continuation
import kotlin.coroutines.EmptyCoroutineContext
import kotlin.coroutines.startCoroutine

/**
 * ReadRecordRepository.save 方法族的 golden harness。期望值全部**先手算再断言**（见 README「手算推导链」）：
 * `expect(...)` 一旦与手算不符，gen-golden 直接失败，不会产出「实现自己说了算」的 golden。
 *
 * 时区：上游 toDateString / durationByDate / boundsOnDate 都走「系统默认时区」，为了让 golden 与环境无关，
 * main 第一件事把默认时区钉成 UTC。因此 golden 只证明 UTC 下的语义等价（非 UTC 的跨时区行为见 README「证据边界」）。
 */
object Main {
    private val scenarios = LinkedHashMap<String, MutableList<String>>()
    private val Q: Char = 0x22.toChar()
    private val BQ: Char = 0x5C.toChar()

    // 2026-11-27T00:00:00Z / 11-28 / 11-29
    private const val D0 = 1_795_737_600_000L
    private const val D1 = 1_795_824_000_000L
    private const val D2 = 1_795_910_400_000L

    private fun rec(scenario: String, line: String) {
        scenarios.getOrPut(scenario) { mutableListOf() }.add(line)
    }

    private fun vis(s: String): String {
        val out = StringBuilder()
        for (c in s) {
            if (c.code < 0x20) out.append(BQ).append('u').append("%04x".format(c.code)) else out.append(c)
        }
        return out.toString()
    }

    private fun esc(s: String): String {
        val out = StringBuilder()
        for (c in s) {
            val code = c.code
            if (code == 0x22) out.append(BQ).append(Q)
            else if (code == 0x5C) out.append(BQ).append(BQ)
            else if (code < 0x20) out.append(BQ).append('u').append("%04x".format(code))
            else out.append(c)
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

    private class FakeBookDao(private val books: Map<String, Book>) : BookDao {
        override fun getBook(bookUrl: String): Book? = books[bookUrl]
    }

    private class Fixture(
        val database: AppDatabase,
        val dao: ReadRecordDaoStub,
        val repository: ReadRecordRepository,
    )

    private fun fixture(
        enabled: Boolean,
        books: Map<String, Book> = emptyMap(),
        aliasDecisions: String = "",
    ): Fixture {
        val prefs = SettingsRepository()
        prefs.put("enableReadRecord", enabled)
        if (aliasDecisions.isNotEmpty()) prefs.put("readRecordAliasDecisions", aliasDecisions)
        val database = AppDatabase(FakeBookDao(books))
        val dao = ReadRecordDaoStub(database)
        return Fixture(database, dao, ReadRecordRepository(dao, database, prefs))
    }

    private fun session(
        id: Long,
        device: String,
        book: String,
        author: String,
        url: String,
        start: Long,
        end: Long,
        words: Long,
    ): ReadRecordSession = ReadRecordSession(
        id = id, deviceId = device, bookName = book, bookAuthor = author, bookUrl = url,
        startTime = start, endTime = end, words = words,
    )

    /** 手算断言：不符就抛异常（gen-golden 不产出 golden），同时把实际值（== 手算值）写进 golden。 */
    private fun expect(scenario: String, label: String, actual: String, expected: String): String {
        check(actual == expected) { scenario + " " + label + " 手算=" + expected + " 实际=" + actual }
        return actual
    }

    @JvmStatic
    fun main(args: Array<String>) {
        TimeZone.setDefault(TimeZone.getTimeZone("UTC"))

        // ---------- 01 单日会话：会话 / 明细 / 汇总三表 ----------
        run {
            val s = "01 单日会话：会话/明细/汇总三表"
            val f = fixture(enabled = true)
            runBlocking { f.repository.saveReadSession(session(0, "dev1", "书 甲", "作者 甲", "url1", D0 + 3_600_000L, D0 + 10_800_000L, 120L)) }
            rec(s, "sessions=" + expect(s, "sessions", f.dao.sessionDump(), "1|dev1|书 甲|作者 甲|url1|1795741200000|1795748400000|120"))
            rec(s, "records=" + expect(s, "records", f.dao.recordDump(), "dev1|书 甲|作者 甲|7200000|1795748400000"))
            rec(s, "details=" + expect(s, "details", f.dao.detailDump(), "dev1|书 甲|作者 甲|2026-11-27|7200000|120|1795741200000|1795748400000"))
            rec(s, "transactions=" + expect(s, "transactions", f.database.transactions.toString(), "1"))
            rec(s, "rollbacks=" + expect(s, "rollbacks", f.database.rollbacks.toString(), "0"))
        }

        // ---------- 02 跨午夜会话按本地午夜拆分（字数只记在开始日） ----------
        run {
            val s = "02 跨午夜拆分：字数只记开始日"
            val f = fixture(enabled = true)
            runBlocking { f.repository.saveReadSession(session(0, "dev1", "书 乙", "作者 乙", "url2", D1 + 82_800_000L, D1 + 91_800_000L, 55L)) }
            rec(s, "sessions=" + expect(s, "sessions", f.dao.sessionDump(), "1|dev1|书 乙|作者 乙|url2|1795906800000|1795915800000|55"))
            rec(s, "records=" + expect(s, "records", f.dao.recordDump(), "dev1|书 乙|作者 乙|9000000|1795915800000"))
            rec(s, "details=" + expect(s, "details", f.dao.detailDump(),
                "dev1|书 乙|作者 乙|2026-11-28|3600000|55|1795906800000|1795910400000;" +
                    "dev1|书 乙|作者 乙|2026-11-29|5400000|0|1795910400000|1795915800000"))
            rec(s, "transactions=" + expect(s, "transactions", f.database.transactions.toString(), "1"))
            rec(s, "rollbacks=" + expect(s, "rollbacks", f.database.rollbacks.toString(), "0"))
        }

        // ---------- 03 总开关关闭：整条写入被挡在事务外 ----------
        run {
            val s = "03 总开关关闭：不写库、不开事务"
            val f = fixture(enabled = false)
            runBlocking { f.dao.insert(ReadRecord(deviceId = "dev1", bookName = "书 甲", bookAuthor = "作者 甲", readTime = 111L, lastRead = D0 + 5_000L)) }
            runBlocking { f.repository.saveReadSession(session(0, "dev1", "书 甲", "作者 甲", "url1", D0 + 3_600_000L, D0 + 10_800_000L, 120L)) }
            rec(s, "sessions=" + expect(s, "sessions", f.dao.sessionDump(), ""))
            rec(s, "records=" + expect(s, "records", f.dao.recordDump(), "dev1|书 甲|作者 甲|111|1795737605000"))
            rec(s, "details=" + expect(s, "details", f.dao.detailDump(), ""))
            rec(s, "transactions=" + expect(s, "transactions", f.database.transactions.toString(), "0"))
            rec(s, "rollbacks=" + expect(s, "rollbacks", f.database.rollbacks.toString(), "0"))
        }

        // ---------- 04 非法时段（end <= start）：直接丢弃 ----------
        run {
            val s = "04 非法时段：end<=start 丢弃"
            val f = fixture(enabled = true)
            runBlocking { f.repository.saveReadSession(session(0, "dev1", "书 甲", "作者 甲", "url1", D0 + 7_200_000L, D0 + 7_200_000L, 9L)) }
            rec(s, "sessions=" + expect(s, "sessions", f.dao.sessionDump(), ""))
            rec(s, "records=" + expect(s, "records", f.dao.recordDump(), ""))
            rec(s, "details=" + expect(s, "details", f.dao.detailDump(), ""))
            rec(s, "transactions=" + expect(s, "transactions", f.database.transactions.toString(), "0"))
            rec(s, "rollbacks=" + expect(s, "rollbacks", f.database.rollbacks.toString(), "0"))
        }

        // ---------- 05 单本书关闭记录：按 bookUrl 跳过；bookUrl 为空则照常写 ----------
        run {
            val s = "05 单本书禁用：按 bookUrl 跳过"
            val f = fixture(enabled = true, books = mapOf("url1" to Book(bookUrl = "url1", name = "书 丙", author = "作者 丙", disableReadRecord = true)))
            runBlocking { f.repository.saveReadSession(session(0, "dev1", "书 丙", "作者 丙", "url1", D0, D0 + 3_600_000L, 7L)) }
            rec(s, "disabledSessions=" + expect(s, "disabledSessions", f.dao.sessionDump(), ""))
            runBlocking { f.repository.saveReadSession(session(0, "dev1", "书 丙", "作者 丙", "", D0 + 3_600_000L, D0 + 7_200_000L, 7L)) }
            rec(s, "sessions=" + expect(s, "sessions", f.dao.sessionDump(), "1|dev1|书 丙|作者 丙||1795741200000|1795744800000|7"))
            rec(s, "records=" + expect(s, "records", f.dao.recordDump(), "dev1|书 丙|作者 丙|3600000|1795744800000"))
            rec(s, "transactions=" + expect(s, "transactions", f.database.transactions.toString(), "1"))
            rec(s, "rollbacks=" + expect(s, "rollbacks", f.database.rollbacks.toString(), "0"))
        }

        // ---------- 06 同一会话重复写入：getSession 命中即幂等返回 ----------
        run {
            val s = "06 重复会话幂等：第二次命中即返回"
            val f = fixture(enabled = true)
            val again = session(0, "dev1", "书 甲", "作者 甲", "url1", D0 + 3_600_000L, D0 + 10_800_000L, 120L)
            runBlocking { f.repository.saveReadSession(again) }
            runBlocking { f.repository.saveReadSession(again) }
            rec(s, "sessions=" + expect(s, "sessions", f.dao.sessionDump(), "1|dev1|书 甲|作者 甲|url1|1795741200000|1795748400000|120"))
            rec(s, "records=" + expect(s, "records", f.dao.recordDump(), "dev1|书 甲|作者 甲|7200000|1795748400000"))
            rec(s, "details=" + expect(s, "details", f.dao.detailDump(), "dev1|书 甲|作者 甲|2026-11-27|7200000|120|1795741200000|1795748400000"))
            rec(s, "transactions=" + expect(s, "transactions", f.database.transactions.toString(), "2"))
            rec(s, "rollbacks=" + expect(s, "rollbacks", f.database.rollbacks.toString(), "0"))
        }

        // ---------- 07 作者归一化 + 未知作者旧记录合并（会话/明细/汇总一起并过去） ----------
        run {
            val s = "07 未知作者合并：归一化后并入当前作者"
            val f = fixture(enabled = true)
            runBlocking {
                f.dao.insert(ReadRecord(deviceId = "dev1", bookName = "书 甲", bookAuthor = "", readTime = 2_100_000L, lastRead = D0 + 2_400_000L))
                f.dao.insertSession(session(1, "dev1", "书 甲", "", "url1", D0 + 7_200_000L, D0 + 9_000_000L, 40L))
                f.dao.insertDetail(ReadRecordDetail(
                    deviceId = "dev1", bookName = "书 甲", bookAuthor = "", date = "2026-11-27",
                    readTime = 2_100_000L, readWords = 40L,
                    firstReadTime = D0 + 7_200_000L, lastReadTime = D0 + 9_000_000L,
                ))
            }
            runBlocking { f.repository.saveReadSession(session(0, "dev1", " 书 甲 ", " 作者 甲 ", "url1", D0 + 36_000_000L, D0 + 43_200_000L, 200L)) }
            rec(s, "sessions=" + expect(s, "sessions", f.dao.sessionDump(),
                "1|dev1|书 甲|作者 甲|url1|1795744800000|1795746600000|40;" +
                    "2|dev1|书 甲|作者 甲|url1|1795773600000|1795780800000|200"))
            rec(s, "records=" + expect(s, "records", f.dao.recordDump(), "dev1|书 甲|作者 甲|9300000|1795780800000"))
            rec(s, "details=" + expect(s, "details", f.dao.detailDump(),
                "dev1|书 甲|作者 甲|2026-11-27|9300000|240|1795744800000|1795780800000"))
            rec(s, "transactions=" + expect(s, "transactions", f.database.transactions.toString(), "1"))
            rec(s, "rollbacks=" + expect(s, "rollbacks", f.database.rollbacks.toString(), "0"))
        }

        // ---------- 08 用户选过「保留独立记录」（KEEP）：不自动合并旧记录 ----------
        run {
            val s = "08 KEEP 决定：跳过自动合并"
            val keepKey = ReadRecordIdentity.key("书 甲", "作者 甲")
            val keepLine = ReadRecordAliasDecision.encode(keepKey, ReadRecordAliasAction.KEEP)
            val f = fixture(enabled = true, aliasDecisions = keepLine)
            runBlocking { f.dao.insert(ReadRecord(deviceId = "dev1", bookName = "书 甲", bookAuthor = "", readTime = 500_000L, lastRead = D0)) }
            runBlocking { f.repository.saveReadSession(session(0, "dev1", "书 甲", "作者 甲", "url1", D0 + 7_200_000L, D0 + 10_800_000L, 10L)) }
            rec(s, "records=" + expect(s, "records", f.dao.recordDump(),
                "dev1|书 甲||500000|1795737600000;dev1|书 甲|作者 甲|3600000|1795748400000"))
            rec(s, "sessions=" + expect(s, "sessions", f.dao.sessionDump(), "1|dev1|书 甲|作者 甲|url1|1795744800000|1795748400000|10"))
            rec(s, "details=" + expect(s, "details", f.dao.detailDump(),
                "dev1|书 甲|作者 甲|2026-11-27|3600000|10|1795744800000|1795748400000"))
            rec(s, "transactions=" + expect(s, "transactions", f.database.transactions.toString(), "1"))
            rec(s, "rollbacks=" + expect(s, "rollbacks", f.database.rollbacks.toString(), "0"))
        }

        // ---------- 09 事务内失败：三表回滚到事务前快照 ----------
        run {
            val s = "09 事务内失败：三表回滚"
            val f = fixture(enabled = true)
            f.dao.failOnDetailInsert = true
            var message = ""
            try {
                runBlocking { f.repository.saveReadSession(session(0, "dev1", "书 乙", "作者 乙", "url2", D0, D0 + 3_600_000L, 7L)) }
            } catch (e: IllegalStateException) {
                message = e.message ?: ""
            }
            rec(s, "threw=" + expect(s, "threw", message, "stub: insertDetail failed"))
            rec(s, "sessions=" + expect(s, "sessions", f.dao.sessionDump(), ""))
            rec(s, "records=" + expect(s, "records", f.dao.recordDump(), ""))
            rec(s, "details=" + expect(s, "details", f.dao.detailDump(), ""))
            rec(s, "transactions=" + expect(s, "transactions", f.database.transactions.toString(), "1"))
            rec(s, "rollbacks=" + expect(s, "rollbacks", f.database.rollbacks.toString(), "1"))
        }

        print(render())
    }
}
