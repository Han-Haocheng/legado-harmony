package io.legado.app.data.dao

import io.legado.app.data.entities.Book

/**
 * 边界替身：上游 BookDao 有 140+ 方法（平台面）。save 路径只用 `getBook(bookUrl)`
 * 读 disableReadRecord（上游 ReadRecordRepository.kt L365）；其余方法不在本切片内，不做空实现。
 */
interface BookDao {
    fun getBook(bookUrl: String): Book?
}
