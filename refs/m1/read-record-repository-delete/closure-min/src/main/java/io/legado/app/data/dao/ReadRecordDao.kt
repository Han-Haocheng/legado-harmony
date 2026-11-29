package io.legado.app.data.dao

import io.legado.app.data.entities.readRecord.ReadRecord
import io.legado.app.data.entities.readRecord.ReadRecordDetail
import io.legado.app.data.entities.readRecord.ReadRecordSession

/**
 * 边界替身：上游 data/dao/ReadRecordDao.kt 有 55 个方法，本切片【只声明 delete 方法族点名的 14 个】。
 * 语义由上游 SQL / 注解定义（行号见各条注释）；未点名的 41 个方法不在本切片内，绝不写静默空实现。
 */
interface ReadRecordDao {
    /** L22：SELECT * FROM readRecordDetail（全表）。 */
    val allDetail: List<ReadRecordDetail>

    /** L25：SELECT * FROM readRecordSession（全表，按 rowid 升序）。 */
    val allSession: List<ReadRecordSession>

    /** L86-87：SELECT * FROM readRecord WHERE 三元组等值。 */
    suspend fun getReadRecord(deviceId: String, bookName: String, bookAuthor: String): ReadRecord?

    /** L247-248：SELECT * FROM readRecord WHERE bookName/bookAuthor 等值（跨设备）。 */
    suspend fun getReadRecordsByName(bookName: String, bookAuthor: String): List<ReadRecord>

    /** L267-268：SELECT * FROM readRecordSession WHERE 三元组等值。 */
    suspend fun getSessionsByBook(deviceId: String, bookName: String, bookAuthor: String): List<ReadRecordSession>

    /** L389-390：SELECT * FROM readRecordDetail WHERE 三元组等值。 */
    suspend fun getDetailsByBook(deviceId: String, bookName: String, bookAuthor: String): List<ReadRecordDetail>

    /** L134-135：DELETE FROM readRecordDetail WHERE bookName/bookAuthor/date 等值（跨设备）。 */
    suspend fun deleteDetailByNameAndDate(bookName: String, bookAuthor: String, date: String)

    /** L352-366：DELETE FROM readRecordSession WHERE 三元组 + STRFTIME('%Y-%m-%d', datetime(startTime/1000,'unixepoch','localtime')) = date。 */
    suspend fun deleteSessionsByBookAndDate(deviceId: String, bookName: String, bookAuthor: String, date: String)

    /** L107-108：@Insert(onConflict = REPLACE)，主键 (deviceId, bookName, bookAuthor, date)。 */
    suspend fun insertDetail(detail: ReadRecordDetail)

    /** L89-90：@Insert(onConflict = REPLACE)，主键 (deviceId, bookName, bookAuthor)。 */
    suspend fun insert(vararg readRecord: ReadRecord)

    /** L92-93：@Update，按主键覆盖。 */
    suspend fun update(vararg record: ReadRecord)

    /** L371-372：@Delete，按主键 (deviceId, bookName, bookAuthor)。 */
    suspend fun deleteReadRecord(record: ReadRecord)

    /** L349-350：@Delete，按主键 (deviceId, bookName, bookAuthor, date)。 */
    suspend fun deleteDetail(detail: ReadRecordDetail)

    /** L368-369：@Delete，按主键 id。 */
    suspend fun deleteSession(session: ReadRecordSession)
}
