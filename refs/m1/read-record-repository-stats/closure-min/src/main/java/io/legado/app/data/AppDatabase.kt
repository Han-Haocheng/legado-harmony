package io.legado.app.data

import io.legado.app.data.dao.BookDao

/**
 * 边界桩：只交代 ReadRecordRepository 统计方法族真正用到的那一面。
 *
 * 上游 IoLegadoDatabase 是 ~85 版 Room 数据库，这里只有书架 DAO 访问器：
 *  - getBookCopySessions 用 `database.bookDao.flowBookCount()` 当 combine 的第二个上游（只做失效信号）；
 *  - countShelfCopies 用 `database.bookDao.getShelfBookSummaries()` 查书架副本数。
 * 本切片的 8 个方法块全是纯读，不碰事务、不碰表结构，因此不声明 withTransaction。
 */
class AppDatabase {
    /** 书架 DAO；由 harness/replay 注入内存实现。 */
    lateinit var bookDao: BookDao
}
