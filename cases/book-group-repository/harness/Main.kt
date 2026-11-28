package io.legado.app.data.repository

import io.legado.app.data.dao.BookGroupDao
import io.legado.app.data.entities.BookGroup
import kotlinx.coroutines.flow.Flow
import kotlin.coroutines.Continuation
import kotlin.coroutines.EmptyCoroutineContext
import kotlin.coroutines.startCoroutine

/**
 * golden harness for BookGroupRepository。
 *
 * 观察面：仓库方法是 DAO 的薄转发，所以可比对的东西只有两样——
 *   1) 转发到了哪个 DAO 方法、带了什么参数（FakeDao.log）；
 *   2) 返回值本身（flow 的行数 / 查询结果 / 计算出的 id）。
 * DAO 侧的 @Query SQL、Room 会话、真实协程调度都在证据范围外（见 README 边界声明）。
 */
object Main {
    private val scenarios = LinkedHashMap<String, MutableList<String>>()

    private val Q: Char = 0x22.toChar()
    private val BQ: Char = 0x5C.toChar()

    private fun rec(scenario: String, s: String) {
        scenarios.getOrPut(scenario) { mutableListOf() }.add(s)
    }

    /** JSON 转义：不写字面反斜杠，全部用字符码拼，避免源码里的转义层级出错 */
    private fun esc(s: String): String {
        val out = StringBuilder()
        for (c in s) {
            val code = c.code
            if (code == 0x22) {
                out.append(BQ).append(Q)
            } else if (code == 0x5C) {
                out.append(BQ).append(BQ)
            } else if (code < 0x20) {
                out.append(BQ).append('u').append("%04x".format(code))
            } else {
                out.append(c)
            }
        }
        return out.toString()
    }

    private fun quote(s: String): String = Q + s + Q

    private fun render(): String {
        val sb = StringBuilder("[")
        var first = true
        for ((name, rows) in scenarios) {
            if (!first) sb.append(',')
            first = false
            sb.append('{').append(quote("scenario")).append(':').append(quote(esc(name)))
            sb.append(',').append(quote("pages")).append(':').append('[')
            rows.forEachIndexed { i, row ->
                if (i > 0) sb.append(',')
                sb.append('{').append(quote("text")).append(':').append(quote(esc(row))).append('}')
            }
            sb.append(']').append('}')
        }
        sb.append(']')
        return sb.toString()
    }

    private fun <T> runBlocking(block: suspend () -> T): T {
        var value: Any? = null
        var failure: Throwable? = null
        var done = false
        block.startCoroutine(
            Continuation(EmptyCoroutineContext) { result ->
                done = true
                if (result.isSuccess) value = result.getOrNull() else failure = result.exceptionOrNull()
            },
        )
        if (!done) throw IllegalStateException("suspended unexpectedly")
        val thrown = failure
        if (thrown != null) throw thrown
        @Suppress("UNCHECKED_CAST")
        return value as T
    }

    /** Flow 替身：只带行数，用来把「转发给哪个 DAO 方法、拿到几行」落成可比对文本 */
    private class FakeFlow(private val sizeValue: Int) : Flow<List<BookGroup>> {
        val size: Int
            get() = sizeValue
    }

    private class FakeDao(
        private val sumValue: Long,
        private val orderValue: Int,
        private val canAdd: Boolean = true
    ) : BookGroupDao {
        val log = mutableListOf<String>()

        // 读属性也要留痕：getUnusedId / getIdsSum / getMaxOrder 的可观察行为就是「读了哪个 DAO 属性」
        override val idsSum: Long
            get() {
                log.add("idsSum")
                return sumValue
            }

        override val maxOrder: Int
            get() {
                log.add("maxOrder")
                return orderValue
            }

        private val groups = listOf(
            BookGroup(groupId = 1L, groupName = "全部书籍", order = 0),
            BookGroup(groupId = 2L, groupName = "科幻", order = 1, show = false),
            BookGroup(groupId = 5L, groupName = "本地", order = 2, bookSort = 3),
        )

        override fun getByID(id: Long): BookGroup? {
            log.add("getByID(" + id + ")")
            return groups.firstOrNull { it.groupId == id }
        }

        override fun getByName(groupName: String): BookGroup? {
            log.add("getByName(" + groupName + ")")
            return groups.firstOrNull { it.groupName == groupName }
        }

        override fun flowAll(): Flow<List<BookGroup>> {
            log.add("flowAll()")
            return FakeFlow(groups.size)
        }

        override fun flowShow(): Flow<List<BookGroup>> {
            log.add("flowShow()")
            return FakeFlow(groups.count { it.show })
        }

        override fun flowSelect(): Flow<List<BookGroup>> {
            log.add("flowSelect()")
            return FakeFlow(groups.size)
        }

        override val all: List<BookGroup>
            get() {
                log.add("all")
                return groups
            }

        override val canAddGroup: Boolean
            get() {
                log.add("canAddGroup")
                return canAdd
            }

        override fun enableGroup(groupId: Long) {
            log.add("enableGroup(" + groupId + ")")
        }

        override fun getGroupNames(id: Long): List<String> {
            log.add("getGroupNames(" + id + ")")
            return groups.filter { it.groupId > 0 && (it.groupId and id) > 0L }.map { it.groupName }
        }

        override fun insert(vararg bookGroup: BookGroup) {
            log.add("insert(" + ids(bookGroup) + ")")
        }

        override fun deleteAll() {
            log.add("deleteAll()")
        }

        override fun update(vararg bookGroup: BookGroup) {
            log.add("update(" + ids(bookGroup) + ")")
        }

        override fun delete(vararg bookGroup: BookGroup) {
            log.add("delete(" + ids(bookGroup) + ")")
        }

        override fun clearCover(groupId: Long) {
            log.add("clearCover(" + groupId + ")")
        }

        private fun ids(bookGroup: Array<out BookGroup>): String =
            bookGroup.joinToString(",") { it.groupId.toString() }
    }

    private fun logOf(dao: FakeDao): String = dao.log.joinToString("|")

    private fun group(id: Long, name: String, order: Int = 0): BookGroup =
        BookGroup(groupId = id, groupName = name, order = order)

    @JvmStatic
    fun main(args: Array<String>) {
        run {
            val dao = FakeDao(sumValue = 0L, orderValue = -1)
            val repo = BookGroupRepository(dao)
            val all = repo.flowAll() as FakeFlow
            val show = repo.flowShow() as FakeFlow
            val select = repo.flowSelect() as FakeFlow
            rec("01 flow 三入口", "calls=" + logOf(dao))
            rec("01 flow 三入口", "sizes=" + all.size + "/" + show.size + "/" + select.size)
        }
        run {
            val dao = FakeDao(sumValue = 0L, orderValue = -1)
            val repo = BookGroupRepository(dao)
            runBlocking { repo.update(group(1L, "全部书籍"), group(2L, "科幻", 1)) }
            rec("02 update 转发", "calls=" + logOf(dao))
        }
        run {
            val dao = FakeDao(sumValue = 0L, orderValue = -1)
            val repo = BookGroupRepository(dao)
            runBlocking { repo.insert(group(9L, "新分组", 7)) }
            rec("03 insert 转发", "calls=" + logOf(dao))
        }
        run {
            val dao = FakeDao(sumValue = 0L, orderValue = -1)
            val repo = BookGroupRepository(dao)
            runBlocking { repo.delete(group(1L, "全部书籍"), group(5L, "本地", 2)) }
            rec("04 delete 转发", "calls=" + logOf(dao))
        }
        run {
            val empty = FakeDao(sumValue = 0L, orderValue = -1)
            val one = FakeDao(sumValue = 1L, orderValue = -1)
            val bits = FakeDao(sumValue = 11L, orderValue = -1)
            val r1 = runBlocking { BookGroupRepository(empty).getUnusedId() }
            val r2 = runBlocking { BookGroupRepository(one).getUnusedId() }
            val r3 = runBlocking { BookGroupRepository(bits).getUnusedId() }
            rec("05 getUnusedId（DAO 默认算法）", "idsSum=0 -> " + r1 + "; idsSum=1 -> " + r2 + "; idsSum=11 -> " + r3)
            rec("05 getUnusedId（DAO 默认算法）", "calls=" + logOf(bits))
        }
        run {
            val negative = FakeDao(sumValue = 0L, orderValue = -1)
            val positive = FakeDao(sumValue = 0L, orderValue = 7)
            rec("06 getMaxOrder 转发", "maxOrder=-1 -> " + BookGroupRepository(negative).getMaxOrder() +
                "; maxOrder=7 -> " + BookGroupRepository(positive).getMaxOrder())
        }
        run {
            val dao = FakeDao(sumValue = 0L, orderValue = -1)
            val repo = BookGroupRepository(dao)
            val hit = runBlocking { repo.getByID(1L) }
            val miss = runBlocking { repo.getByID(99L) }
            rec("07 getByID 转发", "hit=" + (hit?.groupName ?: "null") + "; miss=" + (miss?.groupName ?: "null"))
            rec("07 getByID 转发", "calls=" + logOf(dao))
        }
        run {
            val dao = FakeDao(sumValue = 11L, orderValue = -1)
            rec("08 getIdsSum 转发", "idsSum=11 -> " + runBlocking { BookGroupRepository(dao).getIdsSum() } +
                "; calls=" + logOf(dao))
        }
        run {
            val dao = FakeDao(sumValue = 0L, orderValue = -1)
            val repo = BookGroupRepository(dao)
            val some = runBlocking { repo.getGroupNames(3L) }
            val none = runBlocking { repo.getGroupNames(0L) }
            rec("09 getGroupNames 转发", "id=3 -> " + some.joinToString("/") + "; id=0 -> [" + none.joinToString("/") + "]")
            rec("09 getGroupNames 转发", "calls=" + logOf(dao))
        }
        run {
            val dao = FakeDao(sumValue = 0L, orderValue = -1)
            runBlocking { BookGroupRepository(dao).clearCover(5L) }
            rec("10 clearCover 转发", "calls=" + logOf(dao))
        }

        print(render())
    }
}
