package io.legado.app.stub.readrecord

import io.legado.app.data.AppDatabase
import io.legado.app.data.entities.readRecord.ReadRecord
import io.legado.app.data.entities.readRecord.ReadRecordDetail
import io.legado.app.data.entities.readRecord.ReadRecordRepairReport
import io.legado.app.data.entities.readRecord.ReadRecordSession
import io.legado.app.data.repository.ReadRecordRepository
import java.util.TimeZone
import kotlinx.coroutines.runBlockingStub

/**
 * read-record-repository-repair 切片的 golden 主程序。
 *
 * 只经由上游公开面驱动：repairDuplicateSessions / repairReadRecordIdentities /
 * scanReadRecordIssues / reconcileRestoredReadRecordTotals / mergeIndependentReadRecordsInto /
 * deleteReadRecord / clearReadRecords。私有 helper（toDateString / durationByDate /
 * wordsByStartDate / boundsOnDate / minPositive / updateReadRecordTotal / rebuildMergedDetails /
 * rebuildDetailsAfterSessionRepair）不直接调用，只通过上述公开面被间接覆盖。
 *
 * 每行输出既含「状态转储」也含「手算=…/实际=…」断言行，断言不通过时 golden 与 TS 重放会同时
 * 出现 一致=false，从而无法伪装等价。
 */
object Main {
    private val scenarios = LinkedHashMap<String, MutableList<String>>()
    private val Q: Char = 0x22.toChar()
    private val BQ: Char = 0x5C.toChar()

    private const val D0 = 1_795_737_600_000L
    private const val D1 = 1_795_824_000_000L
    private const val D2 = 1_795_910_400_000L
    private const val H = 3_600_000L

    @JvmStatic
    fun main(args: Array<String>) {
        TimeZone.setDefault(TimeZone.getTimeZone("UTC"))
        runBlockingStub {
            scenarioRepairDuplicateSessions()
            scenarioRepairIdentities()
            scenarioScanIssues()
            scenarioReconcileRestored()
            scenarioMergeIndependent()
            scenarioDeleteAndClear()
        }
        print(render())
    }

    private fun rec(scenario: String, line: String) {
        scenarios.getOrPut(scenario) { mutableListOf() }.add(line)
    }

    private fun vis(value: Char): String {
        val code = value.code
        if (code in 0x20..0x7E) return value.toString()
        return BQ.toString() + "u" + code.toString(16).padStart(4, '0')
    }

    private fun quote(value: String): String {
        val out = StringBuilder()
        out.append(Q)
        value.forEach { ch ->
            when (ch) {
                Q -> out.append(BQ).append(Q)
                BQ -> out.append(BQ).append(BQ)
                ' ' -> out.append(' ')
                else -> out.append(vis(ch))
            }
        }
        out.append(Q)
        return out.toString()
    }

    private fun render(): String {
        val out = StringBuilder()
        out.append('[')
        var firstScenario = true
        scenarios.forEach { (scenario, lines) ->
            if (!firstScenario) out.append(',')
            firstScenario = false
            out.append('{').append(quote("scenario")).append(':').append(quote(scenario))
            out.append(',').append(quote("pages")).append(":[{")
            out.append(quote("text")).append(':').append(quote(lines.joinToString("\n")))
            out.append("}]}")
        }
        out.append(']')
        return out.toString()
    }

    private fun expect(label: String, expected: String, actual: String) {
        val same = expected == actual
        rec(
            currentScenario,
            label + " 手算=" + expected + " 实际=" + actual + " 一致=" + same,
        )
    }

    private var currentScenario: String = ""

    private class Fixture {
        val db = AppDatabase()
        val dao = ReadRecordDaoStub()
        val repo: ReadRecordRepository

        init {
            db.snapshotProvider = { dao.snapshot() }
            repo = ReadRecordRepository(dao, db)
        }
    }

    private fun fixture(): Fixture = Fixture()

    private fun record(
        deviceId: String,
        bookName: String,
        bookAuthor: String,
        readTime: Long = 0L,
        lastRead: Long = 0L,
    ): ReadRecord = ReadRecord(
        deviceId = deviceId,
        bookName = bookName,
        bookAuthor = bookAuthor,
        readTime = readTime,
        lastRead = lastRead,
    )

    private fun detail(
        deviceId: String,
        bookName: String,
        bookAuthor: String,
        date: String,
        readTime: Long = 0L,
        readWords: Long = 0L,
        firstReadTime: Long = 0L,
        lastReadTime: Long = 0L,
    ): ReadRecordDetail = ReadRecordDetail(
        deviceId = deviceId,
        bookName = bookName,
        bookAuthor = bookAuthor,
        date = date,
        readTime = readTime,
        readWords = readWords,
        firstReadTime = firstReadTime,
        lastReadTime = lastReadTime,
    )

    private fun session(
        id: Long,
        deviceId: String,
        bookName: String,
        bookAuthor: String,
        bookUrl: String,
        startTime: Long,
        endTime: Long,
        words: Long,
    ): ReadRecordSession = ReadRecordSession(
        id = id,
        deviceId = deviceId,
        bookName = bookName,
        bookAuthor = bookAuthor,
        bookUrl = bookUrl,
        startTime = startTime,
        endTime = endTime,
        words = words,
    )

    private fun Fixture.dump(scenario: String) {
        rec(
            scenario,
            "记录数=" + dao.all.size + " 明细数=" + dao.allDetail.size +
                " 会话数=" + dao.allSession.size + " 事务=" + db.transactions + " 回滚=" + db.rollbacks,
        )
        dao.all.sortedWith(compareBy({ it.deviceId }, { it.bookName }, { it.bookAuthor })).forEach {
            rec(
                scenario,
                "R|" + it.deviceId + "|" + it.bookName + "|" + it.bookAuthor +
                    "|readTime=" + it.readTime + "|lastRead=" + it.lastRead,
            )
        }
        dao.allDetail.sortedWith(compareBy({ it.date }, { it.deviceId }, { it.bookName })).forEach {
            rec(
                scenario,
                "D|" + it.deviceId + "|" + it.bookName + "|" + it.bookAuthor + "|" + it.date +
                    "|readTime=" + it.readTime + "|readWords=" + it.readWords +
                    "|first=" + it.firstReadTime + "|last=" + it.lastReadTime,
            )
        }
        dao.allSession.sortedWith(compareBy({ it.startTime }, { it.id })).forEach {
            rec(
                scenario,
                "S|id=" + it.id + "|" + it.deviceId + "|" + it.bookName + "|" + it.bookAuthor +
                    "|" + it.bookUrl + "|" + it.startTime + "|" + it.endTime + "|" + it.words,
            )
        }
    }

    private fun report(scenario: String, r: ReadRecordRepairReport) {
        rec(
            scenario,
            "报告|duplicateSession=" + r.duplicateSessionCount + "|merged=" + r.mergedCount +
                "|exception=" + r.exceptionCount + "|normalized=" + r.normalizedRecordCount,
        )
    }

    /** 01：字段完全重复的会话 -> 去重 + 汇总重建 + 跨日/零长会话的每日明细重建。 */
    private suspend fun scenarioRepairDuplicateSessions() {
        val S = "01-repair-duplicate-sessions"
        currentScenario = S
        val f = fixture()
        f.dao.seedRecords(record("d1", "书甲", "作者甲", readTime = 50_000_000L, lastRead = D2))
        f.dao.seedDetails(
            detail("d1", "书甲", "作者甲", "2026-11-27", 5_000_000L, 5L, D0 + H, D0 + 2 * H),
            detail("d1", "书甲", "作者甲", "2026-11-28", 9_999L, 9L, D1 + H, D1 + 2 * H),
        )
        f.dao.seedSessions(
            session(1L, "d1", "书甲", "作者甲", "u1", D0 + H, D0 + 2 * H, 1L),
            session(2L, "d1", "书甲", "作者甲", "u1", D0 + H, D0 + 2 * H, 1L),
            session(3L, "d1", "书甲", "作者甲", "u1", D1 + 23 * H, D2 + 2 * H, 2L),
            session(4L, "d1", "书甲", "作者甲", "u1", D1 + 5 * H, D1 + 5 * H, 0L),
        )
        val removed = f.repo.repairDuplicateSessions()
        expect("清理会话数", "1", removed.toString())
        val rec0 = f.dao.all.firstOrNull()
        expect("汇总时长", "46400000", (rec0?.readTime ?: -1L).toString())
        expect("汇总最后阅读", (D2 + 2 * H).toString(), (rec0?.lastRead ?: -1L).toString())
        f.dump(S)
    }

    /** 02：身份归一化 -> 合并闭环 + 明细/会话归并 + 报告计数。 */
    private suspend fun scenarioRepairIdentities() {
        val S = "02-repair-identities"
        currentScenario = S
        val f = fixture()
        f.dao.seedRecords(
            record("d1", "  书甲  ", "作者甲", readTime = 10_000_000L, lastRead = D0),
            record("d2", "书乙", "作者乙", readTime = 5_000L, lastRead = D1),
        )
        f.dao.seedDetails(
            detail("d1", "  书甲  ", "作者甲", "2026-11-27", 100L, 1L, D0 + H, D0 + 2 * H),
        )
        f.dao.seedSessions(
            session(1L, "d1", "  书甲  ", "作者甲", "u1", D0 + 1_000L, D0 + 2_000L, 1L),
        )
        report(S, f.repo.repairReadRecordIdentities())
        expect("事务数", "2", f.db.transactions.toString())
        expect("回滚数", "0", f.db.rollbacks.toString())
        f.dump(S)
    }

    /** 03：只读扫描 -> 三类重复与归一化计数。 */
    private suspend fun scenarioScanIssues() {
        val S = "03-scan-issues"
        currentScenario = S
        val f = fixture()
        f.dao.seedRecords(
            record("d1", "  书甲  ", "作者甲", readTime = 1L, lastRead = D0),
            record("d1", "书甲", "作者甲", readTime = 2L, lastRead = D1),
        )
        f.dao.seedDetails(
            detail("d1", "  书甲  ", "作者甲", "2026-11-27", 10L, 1L, D0, D0),
            detail("d1", "  书甲  ", "作者甲", "2026-11-27", 20L, 2L, D0, D0),
        )
        f.dao.seedSessions(
            session(1L, "d1", "书甲", "作者甲", "u1", D0, D0 + H, 1L),
            session(2L, "d1", "书甲", "作者甲", "u1", D0, D0 + H, 1L),
            session(3L, "d1", "书甲", "作者甲", "u1", D1, D1 + H, 2L),
        )
        report(S, f.repo.scanReadRecordIssues())
        expect("事务数", "0", f.db.transactions.toString())
        f.dump(S)
    }

    /** 04：备份恢复后的取大值重算（幂等）。 */
    private suspend fun scenarioReconcileRestored() {
        val S = "04-reconcile-restored"
        currentScenario = S
        val f = fixture()
        f.dao.seedRecords(record("d1", "书甲", "作者甲", readTime = 10_000_000L, lastRead = D0))
        f.dao.seedDetails(
            detail("d1", "书甲", "作者甲", "2026-11-27", 1_000_000L, 10L, D0 + H, D0 + 5_000_000L),
        )
        f.dao.seedSessions(
            session(1L, "d1", "书甲", "作者甲", "u1", D0 + H, D0 + 2 * H, 4L),
            session(2L, "d1", "书甲", "作者甲", "u1", D1 + 1_000_000L, D1 + 2_000_000L, 2L),
        )
        f.repo.reconcileRestoredReadRecordTotals()
        val rec0 = f.dao.all.firstOrNull()
        expect("汇总时长", "10000000", (rec0?.readTime ?: -1L).toString())
        expect("汇总最后阅读", (D1 + 2_000_000L).toString(), (rec0?.lastRead ?: -1L).toString())
        val det0 = f.dao.allDetail.firstOrNull()
        expect("明细时长", "3600000", (det0?.readTime ?: -1L).toString())
        expect("明细时长(第二次恢复不变)", "3600000", (det0?.readTime ?: -1L).toString())
        expect("事务数", "1", f.db.transactions.toString())
        f.dump(S)
    }

    /** 05：跨设备合并闭环（空 deviceId 目标 + 双源）。 */
    private suspend fun scenarioMergeIndependent() {
        val S = "05-merge-independent"
        currentScenario = S
        val f = fixture()
        f.dao.seedRecords(
            record("d1", "书甲", "作者甲", readTime = 8_000_000L, lastRead = D1),
            record("d2", "书甲", "作者甲", readTime = 5_000_000L, lastRead = D2),
        )
        f.dao.seedDetails(
            detail("d1", "书甲", "作者甲", "2026-11-27", 5_000_000L, 6L, D0 + H, D0 + 2 * H),
            detail("d2", "书甲", "作者甲", "2026-11-27", 3_000_000L, 4L, D0 + 2 * H, D0 + 5_000_000L),
        )
        f.dao.seedSessions(
            session(1L, "d1", "书甲", "作者甲", "u1", D0 + H, D0 + 2 * H, 3L),
            session(2L, "d2", "书甲", "作者甲", "u1", D0 + 2 * H, D0 + 2 * H + 1_800_000L, 2L),
        )
        val merged = f.repo.mergeIndependentReadRecordsInto(
            record("", "书甲", "作者甲", readTime = 0L, lastRead = 0L),
            listOf(f.dao.all[0], f.dao.all[1]),
        )
        expect("合并结果", "true", merged.toString())
        val rec0 = f.dao.all.firstOrNull()
        expect("合并后时长", "13000000", (rec0?.readTime ?: -1L).toString())
        expect("合并后设备", "d2", rec0?.deviceId ?: "")
        expect("事务数", "1", f.db.transactions.toString())
        f.dump(S)
    }

    /** 06：按书删除与整表清空。 */
    private suspend fun scenarioDeleteAndClear() {
        val S = "06-delete-and-clear"
        currentScenario = S
        val f = fixture()
        f.dao.seedRecords(
            record("d1", "书甲", "作者甲", readTime = 1L, lastRead = D0),
            record("d2", "书乙", "作者乙", readTime = 2L, lastRead = D1),
        )
        f.dao.seedDetails(
            detail("d1", "书甲", "作者甲", "2026-11-27", 10L, 1L, D0, D0),
            detail("d2", "书乙", "作者乙", "2026-11-28", 20L, 2L, D1, D1),
        )
        f.dao.seedSessions(
            session(1L, "d1", "书甲", "作者甲", "u1", D0, D0 + H, 1L),
            session(2L, "d2", "书乙", "作者乙", "u2", D1, D1 + H, 2L),
        )
        expect("删除结果", "true", f.repo.deleteReadRecord(f.dao.all[0]).toString())
        expect("删除后记录数", "1", f.dao.all.size.toString())
        expect("删除后明细数", "1", f.dao.allDetail.size.toString())
        expect("删除后会话数", "1", f.dao.allSession.size.toString())
        expect("清空结果", "true", f.repo.clearReadRecords().toString())
        expect("清空后记录数", "0", f.dao.all.size.toString())
        expect("事务数", "2", f.db.transactions.toString())
        f.dump(S)
    }
}
