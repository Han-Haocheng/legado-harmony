package io.legado.app.data

/**
 * 边界桩：上游 AppDatabase 是 Room v85 平台面（约 22 个 DAO + 迁移），本切片只用到它的
 * `database.withTransaction { }` 事务边界，故按「快照 + 抛异常回滚」建模。
 * 真实 Room 的事务与这里同构：块内异常 -> 全部写入回滚；正常返回 -> 提交。
 */
class AppDatabase {
    /** 由 harness 注入：返回一个「把内存表恢复成快照」的动作。 */
    var snapshotProvider: (() -> () -> Unit)? = null

    var transactions: Int = 0
        private set

    var rollbacks: Int = 0
        private set

    suspend fun <T> runTransactionBlock(block: suspend () -> T): T {
        transactions += 1
        val restore = snapshotProvider?.invoke()
        try {
            return block()
        } catch (throwable: Throwable) {
            rollbacks += 1
            restore?.invoke()
            throw throwable
        }
    }
}
