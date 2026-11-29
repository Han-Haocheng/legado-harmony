package io.legado.app.data.dao

import io.legado.app.data.entities.ShelfBookSummary
import kotlinx.coroutines.flow.Flow

/**
 * 边界桩：上游 BookDao 有近百个方法，本切片只用到两个读方法。
 *  - getShelfBookSummaries()（上游 L787）：SQL 只取 type & BookType.notShelf = 0 的在架书，
 *    投影 bookUrl/name/author/coverUrl/customCoverUrl/origin/originName/totalChapterNum/latestChapterTitle/durChapterTime；
 *  - flowBookCount()（上游 L796）：书架存量 Flow，getBookCopySessions 只拿它当失效信号，不读值。
 */
interface BookDao {
    fun getShelfBookSummaries(): List<ShelfBookSummary>

    fun flowBookCount(): Flow<Int>
}
