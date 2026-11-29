/*
 * 边界桩（C 类平台替身）：上游 help/source/SourceHelp.kt（175 行）在删书源时会跑
 * appDb.runInTransaction + cacheDao.deleteSourceVariables + SourceConfig.removeSource + AppCacheManager.clearSourceVariables，
 * 全部是 Android/Room/文件系统平台面。
 *
 * 替身可证范围：BookSourceRepository.deleteSourceParts / deleteSource 的**转发面**——收到几个书源、每个的
 *   bookSourceUrl 是什么、调用了几次；以及「仓储层不自己动表」这一事实。
 * 替身失效范围：删除行为本身、事务原子性、缓存失效、SourceConfig 清理，均无本 golden 覆盖。
 */
package io.legado.app.help.source

import io.legado.app.data.entities.BookSourcePart

object SourceHelp {

    /** 每次 deleteBookSourceParts 的入参（逐项 bookSourceUrl，保持入参顺序）。 */
    val deletePartsCalls: MutableList<List<String>> = mutableListOf()

    /** 每次 deleteBookSource 的入参 key。 */
    val deleteSourceCalls: MutableList<String> = mutableListOf()

    fun deleteBookSourceParts(sources: List<BookSourcePart>) {
        deletePartsCalls.add(sources.map { it.bookSourceUrl })
    }

    fun deleteBookSource(key: String) {
        deleteSourceCalls.add(key)
    }

    fun reset() {
        deletePartsCalls.clear()
        deleteSourceCalls.clear()
    }
}
