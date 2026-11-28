package io.legado.app.data.dao

import io.legado.app.data.entities.readRecord.ReadRecord
import io.legado.app.data.entities.readRecord.ReadRecordDetail
import io.legado.app.data.entities.readRecord.ReadRecordSession

/**
 * 边界替身：上游 data/dao/ReadRecordDao.kt 有 55 个方法，本切片【只声明 save 方法族真正点名的 14 个】。
 * 每个方法后面标出上游行号与语义来源；未点名的 41 个方法不在本切片内，绝不写「返回 0 / 空集合」的静默空实现
 * （那会让 golden 在错误语义上假绿）。语义由上游 SQL 的 @Query / @Insert / @Update / @Delete 定义。
 */
interface ReadRecordDao {
    /** L86-87：SELECT * FROM readRecord WHERE deviceId/bookName/bookAuthor 等值。 */
    suspend fun getReadRecord(deviceId: String, bookName: String, bookAuthor: String): ReadRecord?

    /** L89-90：@Insert(onConflict = REPLACE)，主键 (deviceId, bookName, bookAuthor)。 */
    suspend fun insert(vararg readRecord: ReadRecord)

    /** L92-93：@Update，按主键覆盖。 */
    suspend fun update(vararg record: ReadRecord)

    /** L107-108：@Insert(onConflict = REPLACE)，主键 (deviceId, bookName, bookAuthor, date)。 */
    suspend fun insertDetail(detail: ReadRecordDetail)

    /** L114-115：SELECT * FROM readRecordDetail WHERE 四列等值。 */
    suspend fun getDetail(deviceId: String, bookName: String, bookAuthor: String, date: String): ReadRecordDetail?

    /** L153-154：@Insert(onConflict = REPLACE)，主键 id（autoGenerate）。 */
    fun insertSession(session: ReadRecordSession)

    /** L296-317：SELECT * FROM readRecordSession WHERE 七列等值 LIMIT 1。 */
    suspend fun getSession(
        deviceId: String,
        bookName: String,
        bookAuthor: String,
        bookUrl: String,
        startTime: Long,
        endTime: Long,
        words: Long,
    ): ReadRecordSession?

    /** L267-268：SELECT * FROM readRecordSession WHERE 三元组等值（无 ORDER BY → SQLite 按 rowid 升序）。 */
    suspend fun getSessionsByBook(deviceId: String, bookName: String, bookAuthor: String): List<ReadRecordSession>

    /** L389-390：SELECT * FROM readRecordDetail WHERE 三元组等值。 */
    suspend fun getDetailsByBook(deviceId: String, bookName: String, bookAuthor: String): List<ReadRecordDetail>

    /** L247-248：SELECT * FROM readRecord WHERE bookName/bookAuthor 等值（跨设备）。 */
    suspend fun getReadRecordsByName(bookName: String, bookAuthor: String): List<ReadRecord>

    /** L147-148：@Update，按主键 id 覆盖（会话改挂）。 */
    suspend fun updateSession(session: ReadRecordSession)

    /** L371-372：@Delete，按主键 (deviceId, bookName, bookAuthor)。 */
    suspend fun deleteReadRecord(record: ReadRecord)

    /** L283-294：作用域内按六元组分组只保留 MIN(id) 的时段。 */
    suspend fun deleteDuplicateSessionsByBook(deviceId: String, bookName: String, bookAuthor: String)

    /** L383-384：DELETE FROM readRecordDetail WHERE 三元组等值。 */
    suspend fun deleteDetailsByBook(deviceId: String, bookName: String, bookAuthor: String)
}
