package io.legado.app.stub.readrecord

import io.legado.app.data.AppDatabase
import io.legado.app.data.entities.readRecord.ReadRecord
import io.legado.app.data.entities.readRecord.ReadRecordDetail
import io.legado.app.data.entities.readRecord.ReadRecordSession
import io.legado.app.data.repository.ReadRecordRepository
import java.util.TimeZone
import kotlin.coroutines.Continuation
import kotlin.coroutines.EmptyCoroutineContext
import kotlin.coroutines.startCoroutine

/**
 * ReadRecordRepository.delete 方法族的 golden harness。期望值全部**先手算再断言**（见 README「手算推导链」）：
 * `expect(...)` 一旦与手算不符，gen-golden 直接失败，不会产出「实现自己说了算」的 golden。
 *
 * 时区：上游 toDateString / durationByDate / boundsOnDate 与 deleteSessionsByBookAndDate 的 STRFTIME('localtime')
 * 都依赖系统默认时区，因此 main 第一件事把默认时区钉成 UTC（非 UTC 行为见 README「证据边界」）。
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

    private class Fixture(val database: AppDatabase, val dao: ReadRecordDaoStub) {
        val repository: ReadRecordRepository = ReadRecordRepository(dao, database)
    }

    private fun fixture(): Fixture {
        val database = AppDatabase()
        val dao = ReadRecordDaoStub(database)
        return Fixture(database, dao)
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

    private fun detail(
        device: String,
        book: String,
        author: String,
        date: String,
        readTime: Long,
        readWords: Long,
        firstReadTime: Long,
        lastReadTime: Long,
    ): ReadRecordDetail = ReadRecordDetail(
        deviceId = device, bookName = book, bookAuthor = author, date = date,
        readTime = readTime, readWords = readWords, firstReadTime = firstReadTime, lastReadTime = lastReadTime,
    )

    private fun expect(scenario: String, label: String, actual: String, expected: String): String {
        check(actual == expected) { scenario + " " + label + " 手算=" + expected + " 实际=" + actual }
        return actual
    }

    private fun expectBool(scenario: String, label: String, actual: Boolean, expected: Boolean): String {
        check(actual == expected) { scenario + " " + label + " 手算=" + expected + " 实际=" + actual }
        return actual.toString()
    }

    @JvmStatic
    fun main(args: Array<String>) {
        TimeZone.setDefault(TimeZone.getTimeZone("UTC"))

        // ---------- 01 删单条明细：保留无会话支撑的历史时长，另一设备汇总被删 ----------
        run {
            val s = "01 删单条明细：保留历史时长/删空汇总"
            val f = fixture()
            runBlocking {
                f.dao.insert(ReadRecord("dev1", "书 甲", "作者 甲", 8_400_000L, D0 + 14_400_000L))
                f.dao.insert(ReadRecord("dev2", "书 甲", "作者 甲", 0L, 0L))
                f.dao.seedSession(session(0, "dev1", "书 甲", "作者 甲", "url1", D0 + 3_600_000L, D0 + 7_200_000L, 0L))
                f.dao.seedSession(session(0, "dev1", "书 甲", "作者 甲", "url1", D0 + 10_800_000L, D0 + 14_400_000L, 0L))
                f.dao.insertDetail(detail("dev1", "书 甲", "作者 甲", "2026-11-27", 8_400_000L, 0L, D0 + 3_600_000L, D0 + 14_400_000L))
            }
            val deleted = runBlocking { f.repository.deleteDetail(detail("dev1", "书 甲", "作者 甲", "2026-11-27", 0L, 0L, 0L, 0L)) }
            rec(s, "returned=" + expectBool(s, "returned", deleted, true))
            rec(s, "sessions=" + expect(s, "sessions", f.dao.sessionDump(), ""))
            rec(s, "records=" + expect(s, "records", f.dao.recordDump(), "dev1|书 甲|作者 甲|1200000|1795752000000"))
            rec(s, "details=" + expect(s, "details", f.dao.detailDump(), ""))
            rec(s, "transactions=" + expect(s, "transactions", f.database.transactions.toString(), "1"))
            rec(s, "rollbacks=" + expect(s, "rollbacks", f.database.rollbacks.toString(), "0"))
        }

        // ---------- 02 明细不存在：existed=false，但仍按日期删会话并重算 ----------
        run {
            val s = "02 明细不存在：existed=false 仍删会话"
            val f = fixture()
            runBlocking {
                f.dao.insert(ReadRecord("dev1", "书 甲", "作者 甲", 3_600_000L, D0 + 7_200_000L))
                f.dao.seedSession(session(0, "dev1", "书 甲", "作者 甲", "url1", D0 + 3_600_000L, D0 + 7_200_000L, 0L))
            }
            val deleted = runBlocking { f.repository.deleteDetail(detail("dev1", "书 甲", "作者 甲", "2026-11-27", 0L, 0L, 0L, 0L)) }
            rec(s, "returned=" + expectBool(s, "returned", deleted, false))
            rec(s, "sessions=" + expect(s, "sessions", f.dao.sessionDump(), ""))
            rec(s, "records=" + expect(s, "records", f.dao.recordDump(), ""))
            rec(s, "details=" + expect(s, "details", f.dao.detailDump(), ""))
            rec(s, "transactions=" + expect(s, "transactions", f.database.transactions.toString(), "1"))
            rec(s, "rollbacks=" + expect(s, "rollbacks", f.database.rollbacks.toString(), "0"))
        }

        // ---------- 03 删跨天会话：明细按剩余会话重算，空日明细走 deleteDetail 分支 ----------
        run {
            val s = "03 删跨天会话：明细重算+空日删除"
            val f = fixture()
            runBlocking {
                f.dao.insert(ReadRecord("dev1", "书 甲", "作者 甲", 10_800_000L, 1_795_919_400_000L))
                val first = f.dao.seedSession(session(0, "dev1", "书 甲", "作者 甲", "url1", 1_795_906_800_000L, 1_795_915_800_000L, 55L))
                f.dao.seedSession(session(0, "dev1", "书 甲", "作者 甲", "url1", 1_795_917_600_000L, 1_795_919_400_000L, 40L))
                f.dao.insertDetail(detail("dev1", "书 甲", "作者 甲", "2026-11-28", 3_600_000L, 55L, 1_795_906_800_000L, D2))
                f.dao.insertDetail(detail("dev1", "书 甲", "作者 甲", "2026-11-29", 7_200_000L, 40L, D2, 1_795_919_400_000L))
                check(first.id == 1L) { "03 种子会话 id 期望 1，实际 " + first.id }
            }
            val deleted = runBlocking { f.repository.deleteSession(session(1L, "dev1", "书 甲", "作者 甲", "url1", 1_795_906_800_000L, 1_795_915_800_000L, 55L)) }
            rec(s, "returned=" + expectBool(s, "returned", deleted, true))
            rec(s, "sessions=" + expect(s, "sessions", f.dao.sessionDump(), "2|dev1|书 甲|作者 甲|url1|1795917600000|1795919400000|40"))
            rec(s, "records=" + expect(s, "records", f.dao.recordDump(), "dev1|书 甲|作者 甲|1800000|1795919400000"))
            rec(s, "details=" + expect(s, "details", f.dao.detailDump(), "dev1|书 甲|作者 甲|2026-11-29|1800000|40|1795917600000|1795919400000"))
            rec(s, "transactions=" + expect(s, "transactions", f.database.transactions.toString(), "1"))
            rec(s, "rollbacks=" + expect(s, "rollbacks", f.database.rollbacks.toString(), "0"))
        }

        // ---------- 04 删会话后该日只剩历史时长：dayBounds 为空时沿用旧首末时间 ----------
        run {
            val s = "04 只剩历史时长：沿用旧首末时间"
            val f = fixture()
            runBlocking {
                f.dao.insert(ReadRecord("dev1", "书 甲", "作者 甲", 4_600_000L, D0 + 7_200_000L))
                f.dao.seedSession(session(0, "dev1", "书 甲", "作者 甲", "url1", D0 + 3_600_000L, D0 + 7_200_000L, 10L))
                f.dao.insertDetail(detail("dev1", "书 甲", "作者 甲", "2026-11-27", 4_600_000L, 10L, D0 + 3_600_000L, D0 + 7_200_000L))
            }
            val deleted = runBlocking { f.repository.deleteSession(session(1L, "dev1", "书 甲", "作者 甲", "url1", D0 + 3_600_000L, D0 + 7_200_000L, 10L)) }
            rec(s, "returned=" + expectBool(s, "returned", deleted, true))
            rec(s, "sessions=" + expect(s, "sessions", f.dao.sessionDump(), ""))
            rec(s, "records=" + expect(s, "records", f.dao.recordDump(), "dev1|书 甲|作者 甲|1000000|1795744800000"))
            rec(s, "details=" + expect(s, "details", f.dao.detailDump(), "dev1|书 甲|作者 甲|2026-11-27|1000000|0|1795741200000|1795744800000"))
            rec(s, "transactions=" + expect(s, "transactions", f.database.transactions.toString(), "1"))
            rec(s, "rollbacks=" + expect(s, "rollbacks", f.database.rollbacks.toString(), "0"))
        }

        // ---------- 05 连续会话分组：gap<=20min 的整组一起删 ----------
        run {
            val s = "05 连续会话组：gap<=20min 整组删除"
            val f = fixture()
            runBlocking {
                f.dao.insert(ReadRecord("dev1", "书 甲", "作者 甲", 1_800_000L, D0 + 7_800_000L))
                f.dao.seedSession(session(0, "dev1", "书 甲", "作者 甲", "url1", D0 + 3_600_000L, D0 + 4_200_000L, 1L))
                f.dao.seedSession(session(0, "dev1", "书 甲", "作者 甲", "url1", D0 + 4_800_000L, D0 + 5_400_000L, 2L))
                f.dao.seedSession(session(0, "dev1", "书 甲", "作者 甲", "url1", D0 + 7_200_000L, D0 + 7_800_000L, 3L))
                f.dao.insertDetail(detail("dev1", "书 甲", "作者 甲", "2026-11-27", 1_800_000L, 6L, D0 + 3_600_000L, D0 + 7_800_000L))
            }
            val deleted = runBlocking { f.repository.deleteSession(session(2L, "dev1", "书 甲", "作者 甲", "url1", D0 + 4_800_000L, D0 + 5_400_000L, 2L)) }
            rec(s, "returned=" + expectBool(s, "returned", deleted, true))
            rec(s, "sessions=" + expect(s, "sessions", f.dao.sessionDump(), "3|dev1|书 甲|作者 甲|url1|1795744800000|1795745400000|3"))
            rec(s, "records=" + expect(s, "records", f.dao.recordDump(), "dev1|书 甲|作者 甲|600000|1795745400000"))
            rec(s, "details=" + expect(s, "details", f.dao.detailDump(), "dev1|书 甲|作者 甲|2026-11-27|600000|3|1795744800000|1795745400000"))
            rec(s, "transactions=" + expect(s, "transactions", f.database.transactions.toString(), "1"))
            rec(s, "rollbacks=" + expect(s, "rollbacks", f.database.rollbacks.toString(), "0"))
        }

        // ---------- 06 会话不存在：返回 false，三表原样 ----------
        run {
            val s = "06 会话不存在：false 且不动表"
            val f = fixture()
            runBlocking {
                f.dao.insert(ReadRecord("dev1", "书 甲", "作者 甲", 3_600_000L, D0 + 7_200_000L))
                f.dao.seedSession(session(0, "dev1", "书 甲", "作者 甲", "url1", D0 + 3_600_000L, D0 + 7_200_000L, 10L))
                f.dao.insertDetail(detail("dev1", "书 甲", "作者 甲", "2026-11-27", 3_600_000L, 10L, D0 + 3_600_000L, D0 + 7_200_000L))
            }
            val deleted = runBlocking { f.repository.deleteSession(session(99L, "dev1", "书 甲", "作者 甲", "url1", D0, D0, 0L)) }
            rec(s, "returned=" + expectBool(s, "returned", deleted, false))
            rec(s, "sessions=" + expect(s, "sessions", f.dao.sessionDump(), "1|dev1|书 甲|作者 甲|url1|1795741200000|1795744800000|10"))
            rec(s, "records=" + expect(s, "records", f.dao.recordDump(), "dev1|书 甲|作者 甲|3600000|1795744800000"))
            rec(s, "details=" + expect(s, "details", f.dao.detailDump(), "dev1|书 甲|作者 甲|2026-11-27|3600000|10|1795741200000|1795744800000"))
            rec(s, "transactions=" + expect(s, "transactions", f.database.transactions.toString(), "1"))
            rec(s, "rollbacks=" + expect(s, "rollbacks", f.database.rollbacks.toString(), "0"))
        }

        // ---------- 07 事务内失败：删会话 + 明细重建整体回滚 ----------
        run {
            val s = "07 事务内失败：删会话与明细重建回滚"
            val f = fixture()
            runBlocking {
                f.dao.insert(ReadRecord("dev1", "书 甲", "作者 甲", 10_800_000L, 1_795_919_400_000L))
                f.dao.seedSession(session(0, "dev1", "书 甲", "作者 甲", "url1", 1_795_906_800_000L, 1_795_915_800_000L, 55L))
                f.dao.seedSession(session(0, "dev1", "书 甲", "作者 甲", "url1", 1_795_917_600_000L, 1_795_919_400_000L, 40L))
                f.dao.insertDetail(detail("dev1", "书 甲", "作者 甲", "2026-11-28", 3_600_000L, 55L, 1_795_906_800_000L, D2))
                f.dao.insertDetail(detail("dev1", "书 甲", "作者 甲", "2026-11-29", 7_200_000L, 40L, D2, 1_795_919_400_000L))
            }
            f.dao.failOnInsertDetail = true
            var message = ""
            try {
                runBlocking { f.repository.deleteSession(session(1L, "dev1", "书 甲", "作者 甲", "url1", 1_795_906_800_000L, 1_795_915_800_000L, 55L)) }
            } catch (e: IllegalStateException) {
                message = e.message ?: ""
            }
            rec(s, "threw=" + expect(s, "threw", message, "stub: insertDetail failed"))
            rec(s, "sessions=" + expect(s, "sessions", f.dao.sessionDump(),
                "1|dev1|书 甲|作者 甲|url1|1795906800000|1795915800000|55;" +
                    "2|dev1|书 甲|作者 甲|url1|1795917600000|1795919400000|40"))
            rec(s, "details=" + expect(s, "details", f.dao.detailDump(),
                "dev1|书 甲|作者 甲|2026-11-28|3600000|55|1795906800000|1795910400000;" +
                    "dev1|书 甲|作者 甲|2026-11-29|7200000|40|1795910400000|1795919400000"))
            rec(s, "records=" + expect(s, "records", f.dao.recordDump(), "dev1|书 甲|作者 甲|10800000|1795919400000"))
            rec(s, "transactions=" + expect(s, "transactions", f.database.transactions.toString(), "1"))
            rec(s, "rollbacks=" + expect(s, "rollbacks", f.database.rollbacks.toString(), "1"))
        }

        print(render())
    }
}
