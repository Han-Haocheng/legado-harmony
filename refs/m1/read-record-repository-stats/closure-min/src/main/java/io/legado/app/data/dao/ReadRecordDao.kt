package io.legado.app.data.dao

import io.legado.app.data.entities.readRecord.ReadRecord
import io.legado.app.data.entities.readRecord.ReadRecordDetail
import io.legado.app.data.entities.readRecord.ReadRecordSession
import kotlinx.coroutines.flow.Flow

/**
 * 边界桩：上游 ReadRecordDao 有 55 个方法，本切片【只声明统计方法族点名的 6 个】。
 * 其余 49 个不写空实现——空实现会让「编译过了」变成假象，也会让 trace 丢掉真实调用面。
 * SQL 语义由 harness 的 ReadRecordDaoStub 按下列上游 @Query 复现（含 SUM 无行返回 null）。
 */
interface ReadRecordDao {
    /** 上游 L156-158：SELECT * FROM readRecord ORDER BY lastRead DESC */
    fun getAllReadRecordsSortedByLastRead(): Flow<List<ReadRecord>>

    /** 上游 L160-162：书名或作者 LIKE '%' || :query || '%'，ORDER BY lastRead DESC */
    fun searchReadRecordsByLastRead(query: String): Flow<List<ReadRecord>>

    /** 上游 L254-255：SELECT * FROM readRecordDetail ORDER BY date DESC, lastReadTime DESC */
    fun getAllDetails(): Flow<List<ReadRecordDetail>>

    /** 上游 L257-258：书名或作者 LIKE，ORDER BY date DESC, lastReadTime DESC */
    fun searchDetails(query: String): Flow<List<ReadRecordDetail>>

    /** 上游 L263-265（零参重载）：SELECT * FROM readRecordSession ORDER BY startTime ASC */
    fun getAllSessions(): Flow<List<ReadRecordSession>>

    /** 上游 L346-347：SELECT SUM(readTime) → 无行时为 NULL，故返回 nullable */
    fun getReadTimeFlow(bookName: String, bookAuthor: String): Flow<Long?>
}
