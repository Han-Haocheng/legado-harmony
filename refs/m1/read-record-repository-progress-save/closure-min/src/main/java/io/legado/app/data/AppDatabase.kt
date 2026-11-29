package io.legado.app.data

import io.legado.app.data.dao.BookDao
import io.legado.app.stub.room.MemoryTable

/**
 * 边界替身：上游 AppDatabase 是 Room 数据库（平台面，设备/版本相关）。本切片只需要两件事：
 *   1) `bookDao`：save 路径读单本书的 disableReadRecord；
 *   2) `withTransaction { }`：save 的三表写入原子性。
 * 事务语义：进入时对所有已注册表做行快照，块内抛异常则逐表恢复并重抛（对应 Room 的 runInTransaction）。
 * 不建模：真实 SQLite、隔离级别、并发可见性、嵌套事务 —— 单线程内存模型下均不可观测。
 */
class AppDatabase(val bookDao: BookDao) {
    private val tables: MutableList<MemoryTable<*>> = mutableListOf()

    var transactions: Int = 0
        private set

    var rollbacks: Int = 0
        private set

    fun <T> table(name: String, idOf: (T) -> String): MemoryTable<T> {
        val created = MemoryTable(name, idOf)
        tables.add(created)
        return created
    }

    suspend fun <T> withTransaction(block: suspend () -> T): T {
        transactions = transactions + 1
        val snapshots: List<Pair<MemoryTable<*>, Map<String, Any?>>> =
            tables.map { it to it.snapshotRows() }
        try {
            return block()
        } catch (t: Throwable) {
            rollbacks = rollbacks + 1
            snapshots.forEach { (table, rows) -> table.restoreRows(rows) }
            throw t
        }
    }
}
