package io.legado.app.data.dao

import io.legado.app.data.entities.readRecord.ReadRecord
import io.legado.app.data.entities.readRecord.ReadRecordDetail
import io.legado.app.data.entities.readRecord.ReadRecordSession

/**
 * 边界桩：上游 ReadRecordDao 有 55 个方法（含 Flow / 分页 / 搜索），本切片【只声明转写方法族点名的 26 个】。
 * 未声明的 29 个方法（Flow 统计、分页查询、搜索、按 URL 查询等）不在本片转写面内，见 README「边界桩」。
 */
interface ReadRecordDao {
    /** 上游 L18-19：@get:Query("select * from readRecord") val all */
    val all: List<ReadRecord>

    /** 上游 L21-22：@get:Query("select * from readRecordDetail") val allDetail */
    val allDetail: List<ReadRecordDetail>

    /** 上游 L24-25：@get:Query("select * from readRecordSession") val allSession */
    val allSession: List<ReadRecordSession>

    /** 上游 L87：按三列主键取汇总记录 */
    suspend fun getReadRecord(deviceId: String, bookName: String, bookAuthor: String): ReadRecord?

    /** 上游 L248：按书名 + 作者取多设备记录 */
    suspend fun getReadRecordsByName(bookName: String, bookAuthor: String): List<ReadRecord>

    /** 上游 L90：@Insert(onConflict = REPLACE) */
    suspend fun insert(vararg records: ReadRecord)

    /** 上游 L93：@Update */
    suspend fun update(vararg records: ReadRecord)

    /** 上游 L372：@Delete 按三列主键删除 */
    suspend fun deleteReadRecord(record: ReadRecord)

    /** 上游 L102：按书名 + 作者删除汇总记录 */
    suspend fun deleteByName(bookName: String, bookAuthor: String)

    /** 上游 L375：清空汇总记录表 */
    suspend fun clearReadRecords()

    /** 上游 L115：按四列主键取日期明细 */
    suspend fun getDetail(deviceId: String, bookName: String, bookAuthor: String, date: String): ReadRecordDetail?

    /** 上游 L108：@Insert(onConflict = REPLACE) */
    suspend fun insertDetail(detail: ReadRecordDetail)

    /** 上游 L350：@Delete 按四列主键删除 */
    suspend fun deleteDetail(detail: ReadRecordDetail)

    /** 上游 L353：按书名 + 作者删除日期明细 */
    suspend fun deleteDetailByName(bookName: String, bookAuthor: String)

    /** 上游 L378：清空日期明细表 */
    suspend fun clearReadRecordDetails()

    /** 上游 L390：取某记录的全部日期明细 */
    suspend fun getDetailsByBook(deviceId: String, bookName: String, bookAuthor: String): List<ReadRecordDetail>

    /** 上游 L384：按记录键删除全部日期明细 */
    suspend fun deleteDetailsByBook(deviceId: String, bookName: String, bookAuthor: String)

    /** 上游 L296-317：七列全等匹配（含 bookUrl / startTime / endTime / words） */
    suspend fun getSession(
        deviceId: String,
        bookName: String,
        bookAuthor: String,
        bookUrl: String,
        startTime: Long,
        endTime: Long,
        words: Long,
    ): ReadRecordSession?

    /** 上游 L148：@Update 按自增 id 更新 */
    suspend fun updateSession(session: ReadRecordSession)

    /** 上游 L369：@Delete 按自增 id 删除 */
    suspend fun deleteSession(session: ReadRecordSession)

    /** 上游 L366：按书名 + 作者删除阅读时段 */
    suspend fun deleteSessionByName(bookName: String, bookAuthor: String)

    /** 上游 L381：清空阅读时段表 */
    suspend fun clearReadRecordSessions()

    /** 上游 L268：取某记录的全部阅读时段 */
    suspend fun getSessionsByBook(deviceId: String, bookName: String, bookAuthor: String): List<ReadRecordSession>

    /** 上游 L270-280：全表去除（书名, 作者, URL, 起, 止, 字数）重复行，保留 id 最小者 */
    suspend fun deleteDuplicateSessions()

    /** 上游 L282-294：同一记录键内去除重复行，保留 id 最小者 */
    suspend fun deleteDuplicateSessionsByBook(deviceId: String, bookName: String, bookAuthor: String)
}
