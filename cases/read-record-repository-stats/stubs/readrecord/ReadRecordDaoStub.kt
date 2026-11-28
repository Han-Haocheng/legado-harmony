package io.legado.app.stub.readrecord

import io.legado.app.data.dao.BookDao
import io.legado.app.data.dao.ReadRecordDao
import io.legado.app.data.entities.ShelfBookSummary
import io.legado.app.data.entities.readRecord.ReadRecord
import io.legado.app.data.entities.readRecord.ReadRecordDetail
import io.legado.app.data.entities.readRecord.ReadRecordSession
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.flow

/**
 * ReadRecordDao 的内存实现：按上游 @Query 的 SQL 语义复现读路径（见 stubs/boundary/ReadRecordDao.kt 的行号注释）。
 * 只实现本切片用到的 6 个方法，不写空实现。
 */
class ReadRecordDaoStub : ReadRecordDao {

    private val recordRows = mutableListOf<ReadRecord>()
    private val detailRows = mutableListOf<ReadRecordDetail>()
    private val sessionRows = mutableListOf<ReadRecordSession>()
    private var nextSessionId = 0L

    fun insert(record: ReadRecord) {
        recordRows.add(record)
    }

    fun insertDetail(detail: ReadRecordDetail) {
        detailRows.add(detail)
    }

    /** readRecordSession 的主键自增：id>0 视为已指定，否则分配下一个。 */
    fun seedSession(session: ReadRecordSession): ReadRecordSession {
        val row = if (session.id > 0L) session else session.copy(id = ++nextSessionId)
        sessionRows.add(row)
        if (row.id > nextSessionId) nextSessionId = row.id
        return row
    }

    /** 上游 L156-158：ORDER BY lastRead DESC。 */
    override fun getAllReadRecordsSortedByLastRead(): Flow<List<ReadRecord>> =
        flow { emit(recordRows.sortedByDescending { it.lastRead }) }

    /** 上游 L160-162：书名或作者 LIKE '%query%'，ORDER BY lastRead DESC。 */
    override fun searchReadRecordsByLastRead(query: String): Flow<List<ReadRecord>> = flow {
        emit(
            recordRows
                .filter { it.bookName.contains(query) || it.bookAuthor.contains(query) }
                .sortedByDescending { it.lastRead }
        )
    }

    /** 上游 L254-255：ORDER BY date DESC, lastReadTime DESC。 */
    override fun getAllDetails(): Flow<List<ReadRecordDetail>> =
        flow { emit(sortedDetails(detailRows)) }

    /** 上游 L257-258：书名或作者 LIKE，排序同 getAllDetails。 */
    override fun searchDetails(query: String): Flow<List<ReadRecordDetail>> = flow {
        emit(sortedDetails(detailRows.filter { it.bookName.contains(query) || it.bookAuthor.contains(query) }))
    }

    /** 上游 L263-265：ORDER BY startTime ASC。 */
    override fun getAllSessions(): Flow<List<ReadRecordSession>> =
        flow { emit(sessionRows.sortedBy { it.startTime }) }

    /** 上游 L346-347：SELECT SUM(readTime)；无行时 SQL 返回 NULL，故为 null。 */
    override fun getReadTimeFlow(bookName: String, bookAuthor: String): Flow<Long?> = flow {
        val hits = recordRows.filter { it.bookName == bookName && it.bookAuthor == bookAuthor }
        emit(if (hits.isEmpty()) null else hits.sumOf { it.readTime })
    }

    private fun sortedDetails(rows: List<ReadRecordDetail>): List<ReadRecordDetail> =
        rows.sortedWith(
            compareByDescending<ReadRecordDetail> { it.date }.thenByDescending { it.lastReadTime }
        )
}

/**
 * BookDao 的内存实现：书架投影与书架存量 Flow。
 * flowBookCount 只当 combine 的失效信号用（不读值），这里如实发一个 Int。
 */
class BookDaoStub : BookDao {

    private val shelfRows = mutableListOf<ShelfBookSummary>()

    var shelfCount: Int = 0

    fun seedShelf(name: String, author: String) {
        shelfRows.add(
            ShelfBookSummary(
                bookUrl = "shelf:" + name + "|" + author + "#" + shelfRows.size,
                name = name,
                author = author,
            )
        )
    }

    /** 上游 L787：只返回在架作品投影。 */
    override fun getShelfBookSummaries(): List<ShelfBookSummary> = shelfRows.toList()

    /** 上游 L796：书架存量。 */
    override fun flowBookCount(): Flow<Int> = flow { emit(shelfCount) }
}
