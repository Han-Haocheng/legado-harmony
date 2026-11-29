package io.legado.app.data

import io.legado.app.stub.room.MemoryTable

/**
 * 边界替身：上游 AppDatabase 是 Room 数据库（平台面）。delete 方法族只需要 `withTransaction`：
 * 进入时对所有已注册表做行快照，块内抛异常则逐表恢复并重抛（对应 Room 的 runInTransaction）。
 * 与 save 切片的同名桩相比少了 bookDao —— 删除路径不读 Book，故不建模。
 */
class AppDatabase {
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
