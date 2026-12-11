package io.legado.app.data.repository

import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.map

class ReadRecordSessionBlock(val startTime: Long, val endTime: Long)

class ReadRecordRepositoryBlockHost(private val dao: ReadRecordDaoBlock) {
    fun getBookCopySessions(bookUrl: String, bookName: String, bookAuthor: String): Flow<List<ReadRecordSessionBlock>> = dao.getBookCopySessions()

    /** 单个书籍副本的累计阅读时长（毫秒），口径与 [getBookCopySessions] 一致。 */
    fun getBookCopyReadTime(
        bookUrl: String,
        bookName: String,
        bookAuthor: String,
    ): Flow<Long> = getBookCopySessions(bookUrl, bookName, bookAuthor)
        .map { sessions -> sessions.sumOf { it.endTime - it.startTime } }


    fun sumFlow(flow: Flow<List<ReadRecordSessionBlock>>): Flow<Long> =
        flow.map { sessions -> sessions.sumOf { it.endTime - it.startTime } }
}
