package io.legado.app.stub.readrecord

import io.legado.app.data.AppDatabase
import io.legado.app.data.entities.readRecord.ReadRecord
import io.legado.app.data.entities.readRecord.ReadRecordDetail
import io.legado.app.data.entities.readRecord.ReadRecordSession
import io.legado.app.data.entities.readRecord.ReadRecordTimelineDay
import io.legado.app.data.repository.ReadRecordRepository
import java.util.TimeZone
import kotlin.coroutines.Continuation
import kotlin.coroutines.EmptyCoroutineContext
import kotlin.coroutines.startCoroutine
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.first

/**
 * 统计方法族 golden 的产出端：直接调真实 ReadRecordRepository 的 8 个方法块，
 * 把返回值渲染成一行行固定格式文本，由 gen-golden 收集成 [{scenario, pages:[{text}]}]。
 *
 * 所有期望值都是手算常量（见 expect 的 expected 参数），不是从实现里抄的；
 * 手算错了 check 会抛，gen-golden 直接红。
 */
object Main {

    private val scenarios = LinkedHashMap<String, MutableList<String>>()

    private val Q: Char = 0x22.toChar()
    private val BQ: Char = 0x5C.toChar()

    /** UTC 固定时刻：2026-11-27 / 2026-11-28 / 2026-11-29 的零点。 */
    private const val D0 = 1_795_737_600_000L
    private const val D1 = 1_795_824_000_000L
    private const val D2 = 1_795_910_400_000L

    private fun rec(scenario: String, line: String) {
        scenarios.getOrPut(scenario) { mutableListOf() }.add(line)
    }

    private fun vis(value: Char): String =
        if (value.code < 0x20) "\\u" + value.code.toString(16).padStart(4, '0') else value.toString()

    private fun esc(value: String): String {
        val builder = StringBuilder()
        for (ch in value) {
            when {
                ch == Q -> builder.append(BQ).append(Q)
                ch == BQ -> builder.append(BQ).append(BQ)
                else -> builder.append(vis(ch))
            }
        }
        return builder.toString()
    }

    private fun quote(value: String): String = Q + esc(value) + Q

    private fun render(): String {
        val out = StringBuilder()
        out.append('[')
        var firstScenario = true
        for ((scenario, lines) in scenarios) {
            if (!firstScenario) out.append(',')
            firstScenario = false
            out.append('{').append(quote("scenario")).append(':').append(quote(scenario))
            out.append(',').append(quote("pages")).append(':').append('[')
            var firstPage = true
            for (line in lines) {
                if (!firstPage) out.append(',')
                firstPage = false
                out.append('{').append(quote("text")).append(':').append(quote(line)).append('}')
            }
            out.append(']').append('}')
        }
        out.append(']')
        return out.toString()
    }

    /** 桩调度器是同步的：startCoroutine 返回时挂起体已跑完，没跑完就说明桩有问题。 */
    private fun <T> runBlocking(block: suspend () -> T): T {
        var done = false
        var value: Any? = null
        var failure: Throwable? = null
        val completion = Continuation<T>(EmptyCoroutineContext) { result ->
            done = true
            result.onSuccess { value = it }.onFailure { failure = it }
        }
        block.startCoroutine(completion)
        if (!done) throw IllegalStateException("suspended unexpectedly")
        failure?.let { throw it }
        @Suppress("UNCHECKED_CAST")
        return value as T
    }

    private suspend fun <T> Flow<T>.one(): T = this.first()

    private class Fixture {
        val database = AppDatabase()
        val dao = ReadRecordDaoStub()
        val bookDao = BookDaoStub()
        val repository: ReadRecordRepository

        init {
            database.bookDao = bookDao
            repository = ReadRecordRepository(dao, database)
        }
    }

    private fun fixture(): Fixture = Fixture()

    private fun record(
        device: String,
        bookName: String,
        bookAuthor: String,
        readTime: Long,
        lastRead: Long,
    ): ReadRecord = ReadRecord(
        deviceId = device,
        bookName = bookName,
        bookAuthor = bookAuthor,
        readTime = readTime,
        lastRead = lastRead,
    )

    private fun detail(
        device: String,
        bookName: String,
        bookAuthor: String,
        date: String,
        readTime: Long,
        readWords: Long,
        firstReadTime: Long,
        lastReadTime: Long,
    ): ReadRecordDetail = ReadRecordDetail(
        deviceId = device,
        bookName = bookName,
        bookAuthor = bookAuthor,
        date = date,
        readTime = readTime,
        readWords = readWords,
        firstReadTime = firstReadTime,
        lastReadTime = lastReadTime,
    )

    private fun session(
        device: String,
        bookName: String,
        bookAuthor: String,
        bookUrl: String,
        startTime: Long,
        endTime: Long,
        words: Long,
    ): ReadRecordSession = ReadRecordSession(
        deviceId = device,
        bookName = bookName,
        bookAuthor = bookAuthor,
        bookUrl = bookUrl,
        startTime = startTime,
        endTime = endTime,
        words = words,
    )

    private fun fmtRecord(row: ReadRecord): String = listOf(
        row.deviceId,
        row.bookName,
        row.bookAuthor,
        row.readTime.toString(),
        row.lastRead.toString(),
    ).joinToString("|")

    private fun fmtDetail(row: ReadRecordDetail): String = listOf(
        row.deviceId,
        row.bookName,
        row.bookAuthor,
        row.date,
        row.readTime.toString(),
        row.readWords.toString(),
        row.firstReadTime.toString(),
        row.lastReadTime.toString(),
    ).joinToString("|")

    private fun fmtSession(row: ReadRecordSession): String = listOf(
        row.bookName,
        row.bookAuthor,
        row.bookUrl,
        row.startTime.toString(),
        row.endTime.toString(),
        row.words.toString(),
    ).joinToString("|")

    private fun fmtDay(day: ReadRecordTimelineDay): String =
        day.date + "|" + day.sessions.joinToString(",") { fmtSession(it) }

    private fun expect(scenario: String, label: String, actual: Any?, expected: Any?): Any? {
        check(actual == expected) {
            scenario + " " + label + " 手算=" + expected + " 实际=" + actual
        }
        return actual
    }

    private fun expectBool(scenario: String, label: String, actual: Boolean, expected: Boolean): Boolean =
        expect(scenario, label, actual, expected) as Boolean

    private fun seedRecords(f: Fixture) {
        f.dao.insert(record("dev1", "书 甲", "作者 甲", 8_400_000L, D2))
        f.dao.insert(record("dev2", "书 甲", "作者 甲", 0L, 0L))
        f.dao.insert(record("dev1", "书 乙", "作者 乙", 3_600_000L, D0 + 14_400_000L))
        f.dao.insert(record("dev2", "书 乙", "作者 乙", 1_800_000L, D1))
    }

    private fun seedDetails(f: Fixture) {
        f.dao.insertDetail(detail("dev1", "书 甲", "作者 甲", "2026-11-27", 3_600_000L, 1_000L, D0 + 3_600_000L, D0 + 7_200_000L))
        f.dao.insertDetail(detail("dev2", "书 甲", "作者 甲", "2026-11-27", 1_800_000L, 500L, 0L, D0 + 9_000_000L))
        f.dao.insertDetail(detail("dev1", "书 甲", "作者 甲", "2026-11-28", 7_200_000L, 2_000L, D1, D2))
        f.dao.insertDetail(detail("dev1", "书 乙", "作者 乙", "2026-11-28", 600L, 50L, 0L, 0L))
    }

    /** 一份会话表：s1 与 s2 只差设备与 id（去重键相同），s3 是同书副本、s4 是别的书。 */
    private fun seedSessions(f: Fixture) {
        f.dao.seedSession(session("dev1", "书 甲", "作者 甲", "urlA", D0 + 3_600_000L, D0 + 7_200_000L, 0L))
        f.dao.seedSession(session("dev2", "书 甲", "作者 甲", "urlA", D0 + 3_600_000L, D0 + 7_200_000L, 0L))
        f.dao.seedSession(session("dev1", "书 甲", "作者 甲", "urlB", D0 + 10_800_000L, D0 + 14_400_000L, 5L))
        f.dao.seedSession(session("dev1", "书 乙", "作者 乙", "urlC", D0 + 18_000_000L, D0 + 21_600_000L, 0L))
    }

    @JvmStatic
    fun main(args: Array<String>) {
        TimeZone.setDefault(TimeZone.getTimeZone("UTC"))

        run {
            val s = "01 最新阅读聚合：同书跨设备合并时长、清空 deviceId、按 lastRead 倒序"
            val f = fixture()
            seedRecords(f)
            runBlocking {
                val rows = f.repository.getLatestReadRecords("").one()
                rec(s, "latest.count=" + expect(s, "latest.count", rows.size, 2))
                rec(
                    s,
                    "latest.rows=" + expect(
                        s,
                        "latest.rows",
                        rows.joinToString(";") { fmtRecord(it) },
                        "|书 甲|作者 甲|8400000|1795910400000;|书 乙|作者 乙|5400000|1795824000000",
                    )
                )
            }
        }

        run {
            val s = "02 最新阅读检索：query 非空走 search 分支"
            val f = fixture()
            seedRecords(f)
            runBlocking {
                val byName = f.repository.getLatestReadRecords("乙").one()
                rec(s, "q1.count=" + expect(s, "q1.count", byName.size, 1))
                rec(
                    s,
                    "q1.rows=" + expect(
                        s,
                        "q1.rows",
                        byName.joinToString(";") { fmtRecord(it) },
                        "|书 乙|作者 乙|5400000|1795824000000",
                    )
                )
                val byAuthor = f.repository.getLatestReadRecords("作者 甲").one()
                rec(s, "q2.count=" + expect(s, "q2.count", byAuthor.size, 1))
                rec(
                    s,
                    "q2.rows=" + expect(
                        s,
                        "q2.rows",
                        byAuthor.joinToString(";") { fmtRecord(it) },
                        "|书 甲|作者 甲|8400000|1795910400000",
                    )
                )
            }
        }

        run {
            val s = "03 每日详情聚合：时长字数求和、firstReadTime 跳过 0 取正最小、日期倒序"
            val f = fixture()
            seedDetails(f)
            runBlocking {
                val rows = f.repository.getAllRecordDetails("").one()
                rec(s, "details.count=" + expect(s, "details.count", rows.size, 3))
                rec(
                    s,
                    "details.rows=" + expect(
                        s,
                        "details.rows",
                        rows.joinToString(";") { fmtDetail(it) },
                        "|书 甲|作者 甲|2026-11-28|7200000|2000|1795824000000|1795910400000;" +
                            "|书 乙|作者 乙|2026-11-28|600|50|0|0;" +
                            "|书 甲|作者 甲|2026-11-27|5400000|1500|1795741200000|1795746600000",
                    )
                )
            }
        }

        run {
            val s = "04 每日详情检索：query 非空走 searchDetails"
            val f = fixture()
            seedDetails(f)
            runBlocking {
                val rows = f.repository.getAllRecordDetails("乙").one()
                rec(s, "detailsQ.count=" + expect(s, "detailsQ.count", rows.size, 1))
                rec(
                    s,
                    "detailsQ.rows=" + expect(
                        s,
                        "detailsQ.rows",
                        rows.joinToString(";") { fmtDetail(it) },
                        "|书 乙|作者 乙|2026-11-28|600|50|0|0",
                    )
                )
            }
        }

        run {
            val s = "05 作品维度会话：按书名作者过滤、按内容键去重（deviceId/id 不进键）"
            val f = fixture()
            seedSessions(f)
            runBlocking {
                val rows = f.repository.getBookSessions("书 甲", "作者 甲").one()
                rec(s, "bookSessions.count=" + expect(s, "bookSessions.count", rows.size, 2))
                rec(
                    s,
                    "bookSessions.rows=" + expect(
                        s,
                        "bookSessions.rows",
                        rows.joinToString(";") { fmtSession(it) },
                        "书 甲|作者 甲|urlA|1795741200000|1795744800000|0;" +
                            "书 甲|作者 甲|urlB|1795748400000|1795752000000|5",
                    )
                )
            }
        }

        run {
            val s = "06 副本会话 bookUrl 为空：直接退回作品维度"
            val f = fixture()
            seedSessions(f)
            runBlocking {
                val copy = f.repository.getBookCopySessions("", "书 甲", "作者 甲").one()
                val book = f.repository.getBookSessions("书 甲", "作者 甲").one()
                rec(s, "blankCopy.count=" + expect(s, "blankCopy.count", copy.size, 2))
                rec(
                    s,
                    "blankCopy.rows=" + expect(
                        s,
                        "blankCopy.rows",
                        copy.joinToString(";") { fmtSession(it) },
                        "书 甲|作者 甲|urlA|1795741200000|1795744800000|0;" +
                            "书 甲|作者 甲|urlB|1795748400000|1795752000000|5",
                    )
                )
                rec(
                    s,
                    "blankCopy.same=" + expect(
                        s,
                        "blankCopy.same",
                        copy.map { fmtSession(it) } == book.map { fmtSession(it) },
                        true,
                    )
                )
            }
        }

        run {
            val s = "07 副本会话：书架只有 1 个副本时把未归属历史计入"
            val f = fixture()
            f.bookDao.seedShelf("书 甲", "作者 甲")
            f.bookDao.shelfCount = 1
            f.dao.seedSession(session("dev1", "书 甲", "作者 甲", "urlA", D0 + 3_600_000L, D0 + 7_200_000L, 0L))
            f.dao.seedSession(session("dev2", "书 甲", "作者 甲", "", D0 + 3_900_000L, D0 + 7_500_000L, 0L))
            f.dao.seedSession(session("dev1", "书 甲", "作者 甲", "urlB", D0 + 10_800_000L, D0 + 14_400_000L, 0))
            runBlocking {
                rec(s, "shelf.copies=" + expect(s, "shelf.copies", f.repository.countShelfCopies("书 甲", "作者 甲"), 1))
                val rows = f.repository.getBookCopySessions("urlA", "书 甲", "作者 甲").one()
                rec(s, "copySessions.count=" + expect(s, "copySessions.count", rows.size, 2))
                rec(
                    s,
                    "copySessions.rows=" + expect(
                        s,
                        "copySessions.rows",
                        rows.joinToString(";") { fmtSession(it) },
                        "书 甲|作者 甲|urlA|1795741200000|1795744800000|0;" +
                            "书 甲|作者 甲||1795741500000|1795745100000|0",
                    )
                )
            }
        }

        run {
            val s = "08 副本会话：书架有 2 个副本时未归属历史不计入任何副本"
            val f = fixture()
            f.bookDao.seedShelf("书 甲", "作者 甲")
            f.bookDao.seedShelf("书 甲", "作者 甲")
            f.bookDao.shelfCount = 2
            f.dao.seedSession(session("dev1", "书 甲", "作者 甲", "urlA", D0 + 3_600_000L, D0 + 7_200_000L, 0L))
            f.dao.seedSession(session("dev2", "书 甲", "作者 甲", "", D0 + 3_900_000L, D0 + 7_500_000L, 0L))
            runBlocking {
                rec(s, "shelf.copies2=" + expect(s, "shelf.copies2", f.repository.countShelfCopies("书 甲", "作者 甲"), 2))
                val rows = f.repository.getBookCopySessions("urlA", "书 甲", "作者 甲").one()
                rec(s, "ownedOnly.count=" + expect(s, "ownedOnly.count", rows.size, 1))
                rec(
                    s,
                    "ownedOnly.rows=" + expect(
                        s,
                        "ownedOnly.rows",
                        rows.joinToString(";") { fmtSession(it) },
                        "书 甲|作者 甲|urlA|1795741200000|1795744800000|0",
                    )
                )
            }
        }

        run {
            val s = "09 书架副本计数：走 BookMatchKey 口径（书名空为 0、作者空视为兼容）"
            val f = fixture()
            f.bookDao.seedShelf("书 甲", "作者 甲")
            f.bookDao.seedShelf("书 乙", "作者 乙")
            runBlocking {
                rec(s, "copies.hit=" + expect(s, "copies.hit", f.repository.countShelfCopies("书 甲", "作者 甲"), 1))
                rec(s, "copies.blankName=" + expect(s, "copies.blankName", f.repository.countShelfCopies("", "作者 甲"), 0))
                rec(s, "copies.blankAuthor=" + expect(s, "copies.blankAuthor", f.repository.countShelfCopies("书 乙", ""), 1))
            }
        }

        run {
            val s = "10 副本时间线：按本地日期分组、日期倒序、日内按开始时间倒序"
            val f = fixture()
            f.bookDao.seedShelf("书 甲", "作者 甲")
            f.bookDao.shelfCount = 1
            f.dao.seedSession(session("dev1", "书 甲", "作者 甲", "urlA", D0 + 3_600_000L, D0 + 7_200_000L, 0L))
            f.dao.seedSession(session("dev2", "书 甲", "作者 甲", "", D0 + 3_900_000L, D0 + 7_500_000L, 0L))
            f.dao.seedSession(session("dev1", "书 甲", "作者 甲", "urlA", D1 + 3_600_000L, D1 + 7_200_000L, 0L))
            runBlocking {
                val days = f.repository.getBookCopyTimelineDays("urlA", "书 甲", "作者 甲").one()
                rec(s, "timeline.count=" + expect(s, "timeline.count", days.size, 2))
                rec(
                    s,
                    "timeline.rows=" + expect(
                        s,
                        "timeline.rows",
                        days.joinToString(";") { fmtDay(it) },
                        "2026-11-28|书 甲|作者 甲|urlA|1795827600000|1795831200000|0;" +
                            "2026-11-27|书 甲|作者 甲||1795741500000|1795745100000|0," +
                            "书 甲|作者 甲|urlA|1795741200000|1795744800000|0",
                    )
                )
            }
        }

        run {
            val s = "11 作品累计时长：SUM 全设备、无行返回 null 时折成 0"
            val f = fixture()
            seedRecords(f)
            runBlocking {
                rec(s, "readTime.hit=" + expect(s, "readTime.hit", f.repository.getBookReadTime("书 甲", "作者 甲").one(), 8_400_000L))
                rec(s, "readTime.missing=" + expect(s, "readTime.missing", f.repository.getBookReadTime("书 丙", "作者 丙").one(), 0L))
            }
        }

        print(render())
    }
}
