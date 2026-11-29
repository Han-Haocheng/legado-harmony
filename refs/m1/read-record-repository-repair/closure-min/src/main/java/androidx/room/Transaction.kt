package androidx.room

import io.legado.app.data.AppDatabase

/**
 * 边界桩：上游类头有 `import androidx.room.withTransaction`，调用点写作 `database.withTransaction { }`。
 * 这里保留同名扩展入口，语义委托给 AppDatabase 桩的事务模型。
 */
suspend fun <T> AppDatabase.withTransaction(block: suspend () -> T): T = runTransactionBlock(block)
