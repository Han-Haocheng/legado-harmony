package io.legado.app.stub.readrecord

import io.legado.app.data.AppDatabase
import io.legado.app.data.dao.ReadRecordDao
import io.legado.app.data.entities.readRecord.ReadRecord
import io.legado.app.data.entities.readRecord.ReadRecordDetail
import io.legado.app.data.entities.readRecord.ReadRecordSession
import io.legado.app.stub.room.MemoryTable

/**
 * readRecord DAO 的 save 路径替身：只实现本切片点名的 14 个方法，语义逐条对应上游 ReadRecordDao.kt 的
 * SQL/注解（见 README「替身三列表」）。`@Query` 字符串不被解析，所以等价语义在这里手写。
 *
 * 未点名的 41 个方法不在本切片内：不写空实现（空实现会让后续切片在同名方法上假绿）。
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

    /** 故障注入：让事务内抛异常，用来观测 save 的三表回滚（只在 harness 09 场景打开）。 */
    var failOnDetailInsert: Boolean = false

    private fun key(vararg parts: String): String = parts.joinToString("|")

    override suspend fun getReadRecord(deviceId: String, bookName: String, bookAuthor: String): ReadRecord? =
        recordTable.findOne { it.deviceId == deviceId && it.bookName == bookName && it.bookAuthor == bookAuthor }

    override suspend fun insert(vararg readRecord: ReadRecord) {
        readRecord.forEach { recordTable.upsert(it) }
    }

    override suspend fun update(vararg record: ReadRecord) {
        record.forEach { recordTable.upsert(it) }
    }

    override suspend fun insertDetail(detail: ReadRecordDetail) {
        if (failOnDetailInsert) throw IllegalStateException("stub: insertDetail failed")
        detailTable.upsert(detail)
    }

    override suspend fun getDetail(
        deviceId: String,
        bookName: String,
        bookAuthor: String,
        date: String,
    ): ReadRecordDetail? = detailTable.findOne {
        it.deviceId == deviceId && it.bookName == bookName && it.bookAuthor == bookAuthor && it.date == date
    }

    override fun insertSession(session: ReadRecordSession) {
        val id = if (session.id > 0L) {
            if (session.id > lastSessionId) lastSessionId = session.id
            session.id
        } else {
            lastSessionId = lastSessionId + 1
            lastSessionId
        }
        sessionTable.upsert(if (id == session.id) session else session.copy(id = id))
    }

    override suspend fun getSession(
        deviceId: String,
        bookName: String,
        bookAuthor: String,
        bookUrl: String,
        startTime: Long,
        endTime: Long,
        words: Long,
    ): ReadRecordSession? = sessionTable.findOne {
        it.deviceId == deviceId && it.bookName == bookName && it.bookAuthor == bookAuthor &&
            it.bookUrl == bookUrl && it.startTime == startTime && it.endTime == endTime && it.words == words
    }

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

    override suspend fun getReadRecordsByName(bookName: String, bookAuthor: String): List<ReadRecord> =
        recordTable.find { it.bookName == bookName && it.bookAuthor == bookAuthor }

    override suspend fun updateSession(session: ReadRecordSession) {
        sessionTable.upsert(session)
    }

    override suspend fun deleteReadRecord(record: ReadRecord) {
        recordTable.deleteWhere {
            it.deviceId == record.deviceId && it.bookName == record.bookName && it.bookAuthor == record.bookAuthor
        }
    }

    override suspend fun deleteDuplicateSessionsByBook(deviceId: String, bookName: String, bookAuthor: String) {
        val scoped = sessionTable.find {
            it.deviceId == deviceId && it.bookName == bookName && it.bookAuthor == bookAuthor
        }
        val minIdByGroup = linkedMapOf<String, Long>()
        scoped.forEach { session ->
            val groupKey = listOf(
                session.bookName, session.bookAuthor, session.bookUrl,
                session.startTime.toString(), session.endTime.toString(), session.words.toString(),
            ).joinToString("\u0001")
            val current = minIdByGroup[groupKey]
            if (current == null || session.id < current) minIdByGroup[groupKey] = session.id
        }
        val keepIds = minIdByGroup.values.toSet()
        sessionTable.deleteWhere {
            it.deviceId == deviceId && it.bookName == bookName && it.bookAuthor == bookAuthor && !keepIds.contains(it.id)
        }
    }

    override suspend fun deleteDetailsByBook(deviceId: String, bookName: String, bookAuthor: String) {
        detailTable.deleteWhere {
            it.deviceId == deviceId && it.bookName == bookName && it.bookAuthor == bookAuthor
        }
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
