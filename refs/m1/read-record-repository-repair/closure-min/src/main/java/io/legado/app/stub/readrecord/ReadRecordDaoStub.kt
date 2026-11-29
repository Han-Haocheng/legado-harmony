package io.legado.app.stub.readrecord

import io.legado.app.data.dao.ReadRecordDao
import io.legado.app.data.entities.readRecord.ReadRecord
import io.legado.app.data.entities.readRecord.ReadRecordDetail
import io.legado.app.data.entities.readRecord.ReadRecordSession

/**
 * 内存版 ReadRecordDao 桩：行为按上游 SQL 语义建模（主键 upsert / 按主键删除 / 去重保留最小 id），
 * 顺序语义见 README「边界桩」。所有查询都返回快照副本，模拟 Room 每次查询返回新列表
 * （否则上游在 forEach 中改写集合会抛 ConcurrentModificationException）。
 */
class ReadRecordDaoStub : ReadRecordDao {
    private val records = mutableListOf<ReadRecord>()
    private val details = mutableListOf<ReadRecordDetail>()
    private val sessions = mutableListOf<ReadRecordSession>()

    override val all: List<ReadRecord> get() = records.toList()

    override val allDetail: List<ReadRecordDetail> get() = details.toList()

    override val allSession: List<ReadRecordSession> get() = sessions.toList()

    /** 供 AppDatabase 事务桩使用：记录当前状态，返回「回滚到此刻」的动作。 */
    fun snapshot(): () -> Unit {
        val recordCopy = records.toList()
        val detailCopy = details.toList()
        val sessionCopy = sessions.toList()
        return {
            records.clear()
            records.addAll(recordCopy)
            details.clear()
            details.addAll(detailCopy)
            sessions.clear()
            sessions.addAll(sessionCopy)
        }
    }

    override suspend fun getReadRecord(deviceId: String, bookName: String, bookAuthor: String): ReadRecord? =
        records.firstOrNull {
            it.deviceId == deviceId && it.bookName == bookName && it.bookAuthor == bookAuthor
        }

    override suspend fun getReadRecordsByName(bookName: String, bookAuthor: String): List<ReadRecord> =
        records.filter { it.bookName == bookName && it.bookAuthor == bookAuthor }

    override suspend fun insert(vararg records: ReadRecord) {
        records.forEach { putRecord(it) }
    }

    override suspend fun update(vararg records: ReadRecord) {
        records.forEach { putRecord(it) }
    }

    override suspend fun deleteReadRecord(record: ReadRecord) {
        records.removeAll {
            it.deviceId == record.deviceId && it.bookName == record.bookName && it.bookAuthor == record.bookAuthor
        }
    }

    override suspend fun deleteByName(bookName: String, bookAuthor: String) {
        records.removeAll { it.bookName == bookName && it.bookAuthor == bookAuthor }
    }

    override suspend fun clearReadRecords() {
        records.clear()
    }

    override suspend fun getDetail(
        deviceId: String,
        bookName: String,
        bookAuthor: String,
        date: String,
    ): ReadRecordDetail? = details.firstOrNull {
        it.deviceId == deviceId && it.bookName == bookName && it.bookAuthor == bookAuthor && it.date == date
    }

    override suspend fun insertDetail(detail: ReadRecordDetail) {
        val index = details.indexOfFirst {
            it.deviceId == detail.deviceId && it.bookName == detail.bookName &&
                it.bookAuthor == detail.bookAuthor && it.date == detail.date
        }
        if (index >= 0) details[index] = detail else details.add(detail)
    }

    override suspend fun deleteDetail(detail: ReadRecordDetail) {
        details.removeAll {
            it.deviceId == detail.deviceId && it.bookName == detail.bookName &&
                it.bookAuthor == detail.bookAuthor && it.date == detail.date
        }
    }

    override suspend fun deleteDetailByName(bookName: String, bookAuthor: String) {
        details.removeAll { it.bookName == bookName && it.bookAuthor == bookAuthor }
    }

    override suspend fun clearReadRecordDetails() {
        details.clear()
    }

    override suspend fun getDetailsByBook(
        deviceId: String,
        bookName: String,
        bookAuthor: String,
    ): List<ReadRecordDetail> = details.filter {
        it.deviceId == deviceId && it.bookName == bookName && it.bookAuthor == bookAuthor
    }

    override suspend fun deleteDetailsByBook(deviceId: String, bookName: String, bookAuthor: String) {
        details.removeAll {
            it.deviceId == deviceId && it.bookName == bookName && it.bookAuthor == bookAuthor
        }
    }

    override suspend fun getSession(
        deviceId: String,
        bookName: String,
        bookAuthor: String,
        bookUrl: String,
        startTime: Long,
        endTime: Long,
        words: Long,
    ): ReadRecordSession? = sessions.firstOrNull {
        it.deviceId == deviceId && it.bookName == bookName && it.bookAuthor == bookAuthor &&
            it.bookUrl == bookUrl && it.startTime == startTime && it.endTime == endTime && it.words == words
    }

    override suspend fun updateSession(session: ReadRecordSession) {
        val index = sessions.indexOfFirst { it.id == session.id }
        if (index >= 0) sessions[index] = session else sessions.add(session)
    }

    override suspend fun deleteSession(session: ReadRecordSession) {
        sessions.removeAll { it.id == session.id }
    }

    override suspend fun deleteSessionByName(bookName: String, bookAuthor: String) {
        sessions.removeAll { it.bookName == bookName && it.bookAuthor == bookAuthor }
    }

    override suspend fun clearReadRecordSessions() {
        sessions.clear()
    }

    override suspend fun getSessionsByBook(
        deviceId: String,
        bookName: String,
        bookAuthor: String,
    ): List<ReadRecordSession> = sessions.filter {
        it.deviceId == deviceId && it.bookName == bookName && it.bookAuthor == bookAuthor
    }

    override suspend fun deleteDuplicateSessions() {
        dedupe(sessions)
    }

    override suspend fun deleteDuplicateSessionsByBook(deviceId: String, bookName: String, bookAuthor: String) {
        val scoped = sessions.filter {
            it.deviceId == deviceId && it.bookName == bookName && it.bookAuthor == bookAuthor
        }
        val keepIds = dedupeIds(scoped)
        sessions.removeAll {
            it.deviceId == deviceId && it.bookName == bookName && it.bookAuthor == bookAuthor &&
                it.id !in keepIds
        }
    }

    private fun dedupe(target: MutableList<ReadRecordSession>) {
        val keepIds = dedupeIds(target)
        target.removeAll { it.id !in keepIds }
    }

    private fun dedupeIds(rows: List<ReadRecordSession>): Set<Long> =
        rows.groupBy {
            listOf(it.bookName, it.bookAuthor, it.bookUrl, it.startTime, it.endTime, it.words)
        }.values.map { group -> group.minOf { it.id } }.toSet()

    private fun putRecord(record: ReadRecord) {
        val index = records.indexOfFirst {
            it.deviceId == record.deviceId && it.bookName == record.bookName && it.bookAuthor == record.bookAuthor
        }
        if (index >= 0) records[index] = record else records.add(record)
    }

    /** 供 harness 播种：直接写内存表，保留插入顺序。 */
    fun seedRecords(vararg rows: ReadRecord) {
        rows.forEach { putRecord(it) }
    }

    fun seedDetails(vararg rows: ReadRecordDetail) {
        rows.forEach { row ->
            val index = details.indexOfFirst {
                it.deviceId == row.deviceId && it.bookName == row.bookName &&
                    it.bookAuthor == row.bookAuthor && it.date == row.date
            }
            if (index >= 0) details[index] = row else details.add(row)
        }
    }

    fun seedSessions(vararg rows: ReadRecordSession) {
        rows.forEach { sessions.add(it) }
    }
}
