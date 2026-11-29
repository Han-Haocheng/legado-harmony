/*
 * 由 cases/read-record-repository-stats/prepare.mjs 从上游行区间逐字节切出，勿手改。
 * 只含统计方法族：getLatestReadRecords / getAllRecordDetails / getBookSessions / getBookCopySessions
 * / countShelfCopies / getBookCopyTimelineDays / getBookReadTime / toTimelineDays 及其驱动块 toDateString。
 * 未包含的方法族见 case README「未覆盖」。
 */

package io.legado.app.data.repository

import io.legado.app.data.AppDatabase
import io.legado.app.data.dao.ReadRecordDao
import io.legado.app.data.entities.readRecord.ReadRecord
import io.legado.app.data.entities.readRecord.ReadRecordDetail
import io.legado.app.data.entities.readRecord.ReadRecordSession
import io.legado.app.data.entities.readRecord.ReadRecordTimelineDay
import io.legado.app.domain.model.BookMatchKey
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.flowOn
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.withContext
import kotlinx.datetime.Instant
import kotlinx.datetime.TimeZone
import kotlinx.datetime.toLocalDateTime

class ReadRecordRepository(
    private val dao: ReadRecordDao,
    private val database: AppDatabase,
) {
    private fun Long.toDateString(): String =
        Instant.fromEpochMilliseconds(this).toLocalDateTime(TimeZone.currentSystemDefault()).date.toString()

    /**
     * 根据搜索关键字获取跨设备聚合后的最新阅读书籍列表流。
     * 同一本书的各设备记录会合并阅读时长，并保留最新阅读时间。
     */
    fun getLatestReadRecords(query: String = ""): Flow<List<ReadRecord>> {
        return if (query.isBlank()) {
            dao.getAllReadRecordsSortedByLastRead()
        } else {
            dao.searchReadRecordsByLastRead(query)
        }
            .map { records ->
                records.groupBy { it.bookName to it.bookAuthor }
                    .values
                    .map { sameBook ->
                        sameBook.first().copy(
                            deviceId = "",
                            readTime = sameBook.sumOf { it.readTime },
                            lastRead = sameBook.maxOf { it.lastRead },
                        )
                    }
                    .sortedByDescending { it.lastRead }
            }
    }

    /**
     * 获取跨设备聚合后的每日统计详情流。
     * 同一本书同一天的各设备详情会合并阅读时长和字数。
     */
    fun getAllRecordDetails(query: String = ""): Flow<List<ReadRecordDetail>> {
        return if (query.isBlank()) {
            dao.getAllDetails()
        } else {
            dao.searchDetails(query)
        }
            .map { details ->
                details.groupBy { Triple(it.bookName, it.bookAuthor, it.date) }
                    .values
                    .map { sameDay ->
                        sameDay.first().copy(
                            deviceId = "",
                            readTime = sameDay.sumOf { it.readTime },
                            readWords = sameDay.sumOf { it.readWords },
                            firstReadTime = sameDay.map { it.firstReadTime }
                                .filter { it > 0L }
                                .minOrNull() ?: 0L,
                            lastReadTime = sameDay.maxOf { it.lastReadTime },
                        )
                    }
                    .sortedWith(compareByDescending<ReadRecordDetail> { it.date }.thenByDescending { it.lastReadTime })
            }
    }


    fun getBookSessions(bookName: String, bookAuthor: String): Flow<List<ReadRecordSession>> {
        // 时间线按书名、作者和阅读时段内容去重，避免同步副本重复计时。
        return dao.getAllSessions().map { sessions ->
            sessions.asSequence()
                .filter { it.bookName == bookName && it.bookAuthor == bookAuthor }
                .distinctBy {
                    listOf(
                        it.bookName,
                        it.bookAuthor,
                        it.bookUrl,
                        it.startTime,
                        it.endTime,
                        it.words
                    )
                }
                .toList()
        }
    }

    /**
     * 单个书籍副本的阅读时段。
     *
     * 书架允许同名作者作品共存，[getBookSessions] 返回的是作品维度（所有副本），而这里只取
     * 挂在指定 bookUrl 下的会话。
     *
     * 未归属会话（`bookUrl` 为空）是升级前写入的历史，本身不携带副本信息，按下面的规则处理：
     * - 作品在书架里只有这一个副本时，计入该副本。否则老用户升级后只要读一次，新会话就有归属，
     *   历史会话会从详情页凭空消失；
     * - 有多个副本时不计入任何副本，避免同一段历史在两个副本视图里各显示一次。
     * 作品维度口径（[getBookReadTime]）始终包含未归属会话，不受这里影响。
     */
    fun getBookCopySessions(
        bookUrl: String,
        bookName: String,
        bookAuthor: String,
    ): Flow<List<ReadRecordSession>> {
        if (bookUrl.isBlank()) return getBookSessions(bookName, bookAuthor)
        // 同时监听 books 表：副本的增删或改名必须让这里的「是否还有别的副本」重新判定，
        // 否则共存出第二个副本后，原书详情页会一直显示已不属于它的历史时长。
        return combine(dao.getAllSessions(), database.bookDao.flowBookCount()) { sessions, _ ->
            val scoped = sessions.filter { it.bookName == bookName && it.bookAuthor == bookAuthor }
            val owned = scoped.filter { it.bookUrl == bookUrl }
            val unowned = scoped.filter { it.bookUrl.isBlank() }
            val includeUnowned = unowned.isNotEmpty() &&
                    countShelfCopies(bookName, bookAuthor) <= 1
            (if (includeUnowned) owned + unowned else owned)
                .distinctBy {
                    listOf(it.bookName, it.bookAuthor, it.startTime, it.endTime, it.words)
                }
        }
            .flowOn(Dispatchers.IO)
    }

    /**
     * 书架中与 (bookName, bookAuthor) 视为同一作品的作品数。
     *
     * 走 [BookMatchKey] 的比对口径，与加入书架查重完全一致 —— 阅读记录的副本归属判断也依赖它，
     * 两处结论不能互相矛盾。这里连同 [getBookCopySessions] 一起构成「这部作品到底有几个副本」
     * 的唯一实现。
     */
    suspend fun countShelfCopies(bookName: String, bookAuthor: String): Int =
        withContext(Dispatchers.IO) {
            val name = BookMatchKey.of(bookName)
            if (name.isBlank()) return@withContext 0
            val author = BookMatchKey.of(bookAuthor)
            database.bookDao.getShelfBookSummaries()
                .count { candidate ->
                    BookMatchKey.of(candidate.name) == name &&
                            BookMatchKey.authorCompatible(author, BookMatchKey.of(candidate.author))
                }
        }

    /** 单个书籍副本按天聚合的阅读时间线。 */
    fun getBookCopyTimelineDays(
        bookUrl: String,
        bookName: String,
        bookAuthor: String,
    ): Flow<List<ReadRecordTimelineDay>> = getBookCopySessions(bookUrl, bookName, bookAuthor)
        .map { sessions -> sessions.toTimelineDays() }

    /** 作品维度的累计时长，包含同名作者共存的所有副本，用于阅读统计总览。 */
    fun getBookReadTime(bookName: String, bookAuthor: String): Flow<Long> {
        // 统计所有设备的汇总时长，与跨设备时间线保持一致。
        return dao.getReadTimeFlow(bookName, bookAuthor).map { it ?: 0L }
    }

    private fun List<ReadRecordSession>.toTimelineDays(): List<ReadRecordTimelineDay> =
        groupBy { it.startTime.toDateString() }
            .toSortedMap(compareByDescending { it })
            .map { (date, daySessions) ->
                ReadRecordTimelineDay(
                    date = date,
                    sessions = daySessions.sortedByDescending { it.startTime }
                )
            }

}
