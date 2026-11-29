package io.legado.app.stub.readrecord

import io.legado.app.data.entities.readRecord.ReadRecordDetail
import io.legado.app.data.entities.readRecord.ReadRecordSession
import io.legado.app.stub.room.MemoryTable
import io.legado.app.stub.room.StubRoomDatabase

/**
 * readRecord 家族 DAO 替身：只建模 progress 需要的 4 个语义块，其余方法**不声明**。
 *
 * 为什么不是「实现整个 ReadRecordDao 接口再给未建模方法抛异常」：接口有 55 个方法，
 * 逐个抛出虽然 fail-loud，但会把 55 个与切片无关的签名拖进闭包、并让「哪些方法真建模了」
 * 变得不显眼。这里改为**只声明已建模的 4 个方法**，未建模部分按 s-tier 步 11b
 * 在 README「转写面」逐条点名（等价于把分支从切片里排除），不用空实现冒充。
 *
 * 复用 cases/_shared-stubs/room 的 MemoryTable / StubRoomDatabase（复制进闭包，不改共享目录）。
 */
class ReadRecordDaoStub(private val db: StubRoomDatabase) {
    val sessionTable: MemoryTable<ReadRecordSession> =
        db.table("readRecordSession") { session -> session.id.toString() }
    val detailTable: MemoryTable<ReadRecordDetail> =
        db.table("readRecordDetail") { detail -> detailId(detail) }

    /**
     * 上游：SELECT * FROM readRecordSession WHERE deviceId = ? AND bookName = ? AND bookAuthor = ?
     * （L267-268，无 ORDER BY；SQLite 实际返回 rowid 升序，这里用 LinkedHashMap 插入序模拟）
     */
    fun getSessionsByBook(deviceId: String, bookName: String, bookAuthor: String): List<ReadRecordSession> =
        sessionTable.find { session ->
            session.deviceId == deviceId && session.bookName == bookName && session.bookAuthor == bookAuthor
        }

    /**
     * 上游：@Insert(onConflict = OnConflictStrategy.REPLACE) suspend fun insertDetail(detail)
     * 主键 (deviceId, bookName, bookAuthor, date)（见 ReadRecordDetail.primaryKeys）→ 同主键覆盖
     */
    fun insertDetail(detail: ReadRecordDetail) {
        detailTable.upsert(detail)
    }

    /**
     * 上游：DELETE FROM readRecordSession WHERE id NOT IN (
     *          SELECT MIN(id) FROM readRecordSession
     *          WHERE deviceId = ? AND bookName = ? AND bookAuthor = ?
     *          GROUP BY bookName, bookAuthor, bookUrl, startTime, endTime, words)
     *        AND deviceId = ? AND bookName = ? AND bookAuthor = ?
     * 等价写法：在「设备+书」作用域内按六元组分组，保留每组最小 id，删其余。
     */
    fun deleteDuplicateSessionsByBook(deviceId: String, bookName: String, bookAuthor: String) {
        val inScope = sessionTable.find { session ->
            session.deviceId == deviceId && session.bookName == bookName && session.bookAuthor == bookAuthor
        }
        val minIdByGroup = LinkedHashMap<String, Long>()
        for (session in inScope) {
            val groupKey = groupKeyOf(session)
            val current = minIdByGroup[groupKey]
            if (current == null || session.id < current) {
                minIdByGroup[groupKey] = session.id
            }
        }
        val keepIds = minIdByGroup.values.toSet()
        sessionTable.deleteWhere { session ->
            session.deviceId == deviceId && session.bookName == bookName && session.bookAuthor == bookAuthor &&
                !keepIds.contains(session.id)
        }
    }

    fun detailId(detail: ReadRecordDetail): String =
        detail.deviceId + SEP + detail.bookName + SEP + detail.bookAuthor + SEP + detail.date

    fun groupKeyOf(session: ReadRecordSession): String = listOf(
        session.bookName,
        session.bookAuthor,
        session.bookUrl,
        session.startTime.toString(),
        session.endTime.toString(),
        session.words.toString(),
    ).joinToString(SEP)

    /** 对外暴露事务入口：上游是 AppDatabase.withTransaction，这里复用 StubRoomDatabase 的快照回滚 */
    fun <T> withTransaction(block: () -> T): T = db.runInTransaction(block)

    fun sessionDump(): String = sessionTable.all().joinToString(";") { session ->
        listOf(session.id.toString(), session.deviceId, session.bookName, session.bookAuthor, session.bookUrl,
            session.startTime.toString(), session.endTime.toString(), session.words.toString()).joinToString(",")
    }

    fun detailDump(): String = detailTable.all().joinToString(";") { detail ->
        listOf(detail.deviceId, detail.bookName, detail.bookAuthor, detail.date,
            detail.readTime.toString(), detail.readWords.toString(), detail.firstReadTime.toString(),
            detail.lastReadTime.toString()).joinToString(",")
    }

    companion object {
        /** 表内复合键分隔符：与黄金输出里的可见转义一致（vis 会转成 \u0001） */
        const val SEP: String = "\u0001"
    }
}
