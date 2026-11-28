package io.legado.app.data.dao

import io.legado.app.data.entities.BookGroup
import kotlinx.coroutines.flow.Flow

/**
 * 边界替身：去掉 @Dao/@Query/@Insert/@Update/@Delete/@Transaction 注解，保留成员与接口内默认实现
 * （replaceAll / isInRules / getUnusedId 的算法与上游逐字一致，它们是仓库层可观察行为的来源）。
 */
interface BookGroupDao {

    fun getByID(id: Long): BookGroup?

    fun getByName(groupName: String): BookGroup?

    fun flowAll(): Flow<List<BookGroup>>

    fun flowShow(): Flow<List<BookGroup>>

    fun flowSelect(): Flow<List<BookGroup>>

    val idsSum: Long

    val maxOrder: Int

    val all: List<BookGroup>

    val canAddGroup: Boolean

    fun enableGroup(groupId: Long)

    fun getGroupNames(id: Long): List<String>

    fun insert(vararg bookGroup: BookGroup)

    fun deleteAll()

    fun update(vararg bookGroup: BookGroup)

    fun delete(vararg bookGroup: BookGroup)

    fun clearCover(groupId: Long)

    fun replaceAll(bookGroups: List<BookGroup>) {
        deleteAll()
        if (bookGroups.isNotEmpty()) {
            insert(*bookGroups.toTypedArray())
        }
    }

    fun isInRules(id: Long): Boolean {
        if (id < 0) {
            return true
        }
        return id and (id - 1) == 0L
    }

    fun getUnusedId(): Long {
        var id = 1L
        val idsSum = idsSum
        while (id and idsSum != 0L) {
            id = id.shl(1)
        }
        return id
    }
}
