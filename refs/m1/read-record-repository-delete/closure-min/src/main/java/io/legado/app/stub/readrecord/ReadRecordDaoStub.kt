package io.legado.app.stub.readrecord

import io.legado.app.data.AppDatabase
import io.legado.app.data.dao.ReadRecordDao
import io.legado.app.data.entities.readRecord.ReadRecord
import io.legado.app.data.entities.readRecord.ReadRecordDetail
import io.legado.app.data.entities.readRecord.ReadRecordSession
import io.legado.app.stub.room.MemoryTable
import kotlinx.datetime.Instant
import kotlinx.datetime.TimeZone
import kotlinx.datetime.toLocalDateTime

/**
 * readRecord DAO 的 delete 路径替身：只实现本切片点名的 14 个成员，语义逐条对应上游 SQL/注解
 * （见 README「替身三列表」）。`@Query` 字符串不被解析，等价语义在这里手写。
 *
 * `deleteSessionsByBookAndDate` 的上游 SQL 用 STRFTIME(..., 'localtime') 取本地日：
 * 替身的实现是「按 `startTime` 的本地日期字符串等值删除」，harness 把默认时区钉成 UTC，
 * 因此与 SQLite localtime 在 UTC 下的结果一致（非 UTC 时区不在 golden 覆盖面内）。
 */
class ReadRecordDaoStub(private val database: AppDatabase) : ReadRecordDao {

    val recordTable: MemoryTable<ReadRecord> = database.table<ReadRecord>("readRecord") { record ->
        key(record.deviceId, record.bookName, record.bookAuthor)
    }
    val detailTable: MemoryTable<ReadRecordDetail> = database.table<ReadRecordDetail>("readRecordDetail") { detail ->
        key(detail.deviceId, detail.bookName, detail.bookAuthor, detail.date)
    }
    val sessionTable: MemoryTable<ReadRecordSession> = database.table<ReadRecordSession>("readRecordSession") { session ->
        session.id.toString()
    }

    private var lastSessionId: Long = 0L

    /** 故障注入：让事务在「删完会话、重建明细」时抛异常，用来观测回滚（harness 07 场景）。 */
    var failOnInsertDetail: Boolean = false

    private fun key(vararg parts: String): String = parts.joinToString("|")

    private fun isoDate(epochMillis: Long): String =
        Instant.fromEpochMilliseconds(epochMillis)
            .toLocalDateTime(TimeZone.currentSystemDefault()).date.toString()

    override val allDetail: List<ReadRecordDetail>
        get() = detailTable.all()

    override val allSession: List<ReadRecordSession>
        get() = sessionTable.all()

    override suspend fun getReadRecord(deviceId: String, bookName: String, bookAuthor: String): ReadRecord? =
        recordTable.findOne { it.deviceId == deviceId && it.bookName == bookName && it.bookAuthor == bookAuthor }

    override suspend fun getReadRecordsByName(bookName: String, bookAuthor: String): List<ReadRecord> =
        recordTable.find { it.bookName == bookName && it.bookAuthor == bookAuthor }

    override suspend fun getSessionsByBook(
        deviceId: String,
        bookName: String,
        bookAuthor: String,
    ): List<ReadRecordSession> = sessionTable.find {
        it.deviceId == deviceId && it.bookName == bookName && it.bookAuthor == bookAuthor
    }

    override suspend fun getDetailsByBook(
        deviceId: String,
        bookName: String,
        bookAuthor: String,
    ): List<ReadRecordDetail> = detailTable.find {
        it.deviceId == deviceId && it.bookName == bookName && it.bookAuthor == bookAuthor
    }

    override suspend fun deleteDetailByNameAndDate(bookName: String, bookAuthor: String, date: String) {
        detailTable.deleteWhere { it.bookName == bookName && it.bookAuthor == bookAuthor && it.date == date }
    }

    override suspend fun deleteSessionsByBookAndDate(deviceId: String, bookName: String, bookAuthor: String, date: String) {
        sessionTable.deleteWhere {
            it.deviceId == deviceId && it.bookName == bookName && it.bookAuthor == bookAuthor &&
                isoDate(it.startTime) == date
        }
    }

    override suspend fun insertDetail(detail: ReadRecordDetail) {
        if (failOnInsertDetail) throw IllegalStateException("stub: insertDetail failed")
        detailTable.upsert(detail)
    }

    override suspend fun insert(vararg readRecord: ReadRecord) {
        readRecord.forEach { recordTable.upsert(it) }
    }

    override suspend fun update(vararg record: ReadRecord) {
        record.forEach { recordTable.upsert(it) }
    }

    override suspend fun deleteReadRecord(record: ReadRecord) {
        recordTable.deleteWhere {
            it.deviceId == record.deviceId && it.bookName == record.bookName && it.bookAuthor == record.bookAuthor
        }
    }

    override suspend fun deleteDetail(detail: ReadRecordDetail) {
        detailTable.deleteWhere {
            it.deviceId == detail.deviceId && it.bookName == detail.bookName &&
                it.bookAuthor == detail.bookAuthor && it.date == detail.date
        }
    }

    override suspend fun deleteSession(session: ReadRecordSession) {
        sessionTable.deleteWhere { it.id == session.id }
    }

    /** 只给 harness 造种子用：按插入序分配自增 id（模拟 Room autoGenerate）。 */
    fun seedSession(session: ReadRecordSession): ReadRecordSession {
        val id = if (session.id > 0L) {
            if (session.id > lastSessionId) lastSessionId = session.id
            session.id
        } else {
            lastSessionId = lastSessionId + 1
            lastSessionId
        }
        val stored = session.copy(id = id)
        sessionTable.upsert(stored)
        return stored
    }

    fun sessionDump(): String = sessionTable.all().joinToString(";") { session ->
        session.id.toString() + "|" + session.deviceId + "|" + session.bookName + "|" + session.bookAuthor +
            "|" + session.bookUrl + "|" + session.startTime.toString() + "|" + session.endTime.toString() +
            "|" + session.words.toString()
    }

    fun recordDump(): String = recordTable.all().joinToString(";") { record ->
        record.deviceId + "|" + record.bookName + "|" + record.bookAuthor + "|" + record.readTime.toString() +
            "|" + record.lastRead.toString()
    }

    fun detailDump(): String = detailTable.all().joinToString(";") { detail ->
        detail.deviceId + "|" + detail.bookName + "|" + detail.bookAuthor + "|" + detail.date + "|" +
            detail.readTime.toString() + "|" + detail.readWords.toString() + "|" +
            detail.firstReadTime.toString() + "|" + detail.lastReadTime.toString()
    }
}
