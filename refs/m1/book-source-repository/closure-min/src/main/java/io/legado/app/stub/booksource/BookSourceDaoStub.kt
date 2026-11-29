/*
 * 边界桩：BookSourceDao（上游 419 行 interface，闭包内是**真身逐字节照抄**）的内存实现。
 *
 * 分工：DAO 的 13 个带函数体的默认方法（delete(List)、moveToTop、moveToBottom、enable(Boolean,List)、
 * enableExplore(Boolean,List)、upOrder(List)、upOrder(BookSourcePart)、upGroup(List)、dealGroups、
 * allGroups、allEnabledGroups、flowGroups、flowExploreGroups、flowEnabledGroups）在闭包内是**上游字节**，
 * 本文件不重写它们；这里只实现 @Query / @Insert / @Update / @Delete 标注的**抽象成员**，
 * 即上游交给 Room 生成 SQL 的那一层。
 *
 * @Query 的 SQL 语义按下列口径在本文件里显式复刻（README「证据边界」逐条登记）：
 *  1. 排序：`order by customOrder asc` → sortedBy(customOrder)（Kotlin sortedBy 稳定，平序保留插入序；
 *     SQLite 无 tiebreak 时顺序未定义，故平序**不**在本证据范围）。
 *  2. LIKE：SQLite 的 LIKE 对 ASCII 大小写不敏感 → sqlLikeContains 做 ASCII 折叠加 contains；
 *     非 ASCII（汉字）按码点精确匹配。
 *  3. 聚合：`min(customOrder)`/`max(customOrder)` 在空表上 SQL 返回 NULL，Room 映射到非空 Int 的行为未定义
 *     → 本桩空表返回 0，且 README 声明「空表 min/max」不在证据范围。
 *  4. book_sources_part 是 DATABASE VIEW：view() 按上游 DDL 的投影式把 BookSource 折成 BookSourcePart，
 *     其中 hasLoginUrl / hasExploreUrl = `x is not null and trim(x) <> ''`。
 *  5. `select distinct` 无 ORDER BY → 首次出现序（虚线口径，README 登记）。
 */
package io.legado.app.stub.booksource

import io.legado.app.data.dao.BookSourceDao
import io.legado.app.data.entities.BookSource
import io.legado.app.data.entities.BookSourcePart
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.FlowCollector

class BookSourceDaoStub : BookSourceDao {

    private val rows: MutableList<BookSource> = mutableListOf()

    /** @Query("delete from book_sources where bookSourceUrl = :key") 被调用的 key 序列。 */
    val deleteByKeyCalls: MutableList<String> = mutableListOf()

    fun seed(vararg sources: BookSource) {
        sources.forEach { insert(it) }
    }

    fun dump(): String = rows.sortedBy { it.customOrder }.joinToString(";") {
        it.bookSourceUrl + "|" + it.customOrder + "|" + it.enabled + "|" + it.enabledExplore + "|" + (it.bookSourceGroup ?: "")
    }

    fun reset() {
        rows.clear()
        deleteByKeyCalls.clear()
    }

    // ---------- 内部工具 ----------

    private fun sorted(): List<BookSource> = rows.sortedBy { it.customOrder }

    private fun copyOf(source: BookSource): BookSource = source.copy()

    private fun put(source: BookSource) {
        val index = rows.indexOfFirst { it.bookSourceUrl == source.bookSourceUrl }
        if (index >= 0) rows[index] = source else rows.add(source)
    }

    private fun removeByUrl(url: String) {
        rows.removeAll { it.bookSourceUrl == url }
    }

    private fun view(source: BookSource): BookSourcePart = BookSourcePart(
        bookSourceUrl = source.bookSourceUrl,
        bookSourceName = source.bookSourceName,
        bookSourceGroup = source.bookSourceGroup,
        customOrder = source.customOrder,
        enabled = source.enabled,
        enabledExplore = source.enabledExplore,
        hasLoginUrl = !source.loginUrl.isNullOrEmpty() && source.loginUrl!!.trim().isNotEmpty(),
        lastUpdateTime = source.lastUpdateTime,
        respondTime = source.respondTime,
        weight = source.weight,
        hasExploreUrl = !source.exploreUrl.isNullOrEmpty() && source.exploreUrl!!.trim().isNotEmpty(),
    )

    private fun hasLogin(source: BookSource): Boolean =
        !source.loginUrl.isNullOrEmpty() && source.loginUrl!!.trim().isNotEmpty()

    private fun hasExplore(source: BookSource): Boolean =
        !source.exploreUrl.isNullOrEmpty() && source.exploreUrl!!.trim().isNotEmpty()

    private fun hasPattern(source: BookSource): Boolean {
        val pattern = source.bookUrlPattern ?: return false
        return pattern.trim().isNotEmpty()
    }

    private fun sqlLikeContains(haystack: String?, needle: String): Boolean {
        if (haystack == null) return false
        return asciiLower(haystack).contains(asciiLower(needle))
    }

    private fun asciiLower(value: String): String {
        val builder = StringBuilder(value.length)
        for (ch in value) {
            builder.append(if (ch in 'A'..'Z') ch + 32 else ch)
        }
        return builder.toString()
    }

    private fun groupBoundaryMatch(group: String?, key: String): Boolean {
        if (group == null) return false
        if (group == key) return true
        return group.split(",").any { it == key }
    }

    private fun unprocessedGroups(sources: List<BookSource>): List<String> {
        val out = mutableListOf<String>()
        for (source in sources) {
            val group = source.bookSourceGroup ?: continue
            if (group.trim().isEmpty()) continue
            if (!out.contains(group)) out.add(group)
        }
        return out
    }

    private fun <T> flowOf(block: () -> T): Flow<T> = object : Flow<T> {
        override suspend fun collect(collector: FlowCollector<T>) {
            collector.emit(block())
        }
    }

    // ---------- Flow 查询 ----------

    override fun flowAll(): Flow<List<BookSourcePart>> = flowOf { sorted().map { view(it) } }

    override fun flowSearch(searchKey: String): Flow<List<BookSourcePart>> = flowOf {
        sorted().filter { source ->
            sqlLikeContains(source.bookSourceName, searchKey) ||
                sqlLikeContains(source.bookSourceGroup, searchKey) ||
                sqlLikeContains(source.bookSourceUrl, searchKey) ||
                sqlLikeContains(source.bookSourceComment, searchKey)
        }.map { view(it) }
    }

    override fun flowSearchEnabled(searchKey: String): Flow<List<BookSourcePart>> = flowOf {
        sorted().filter { source ->
            source.enabled && (
                sqlLikeContains(source.bookSourceName, searchKey) ||
                    sqlLikeContains(source.bookSourceGroup, searchKey) ||
                    sqlLikeContains(source.bookSourceUrl, searchKey) ||
                    sqlLikeContains(source.bookSourceComment, searchKey)
                )
        }.map { view(it) }
    }

    override fun flowGroupSearch(searchKey: String): Flow<List<BookSourcePart>> = flowOf {
        sorted().filter { groupBoundaryMatch(it.bookSourceGroup, searchKey) }.map { view(it) }
    }

    override fun flowEnabled(): Flow<List<BookSourcePart>> = flowOf {
        sorted().filter { it.enabled }.map { view(it) }
    }

    override fun flowDisabled(): Flow<List<BookSourcePart>> = flowOf {
        sorted().filter { !it.enabled }.map { view(it) }
    }

    override fun flowHomepageModules(): Flow<List<BookSource>> = flowOf {
        sorted().filter { it.enabled && it.enabledExplore && it.homepageModules != null }.map { copyOf(it) }
    }

    override fun flowExploreSources(): Flow<List<BookSource>> = flowOf {
        sorted().filter { it.enabled && it.enabledExplore }.map { copyOf(it) }
    }

    override fun flowExploreSourceParts(): Flow<List<BookSourcePart>> = flowOf {
        sorted().filter { it.enabled && it.enabledExplore }.map { view(it) }
    }

    override fun flowExplore(): Flow<List<BookSourcePart>> = flowOf {
        sorted().filter { it.enabledExplore && hasExplore(it) }.map { view(it) }
    }

    override fun flowLogin(): Flow<List<BookSourcePart>> = flowOf {
        sorted().filter { hasLogin(it) }.map { view(it) }
    }

    override fun flowNoGroup(): Flow<List<BookSourcePart>> = flowOf {
        sorted().filter {
            it.bookSourceGroup.isNullOrEmpty() || sqlLikeContains(it.bookSourceGroup, "未分组")
        }.map { view(it) }
    }

    override fun flowEnabledExplore(): Flow<List<BookSourcePart>> = flowOf {
        sorted().filter { it.enabledExplore }.map { view(it) }
    }

    override fun flowDisabledExplore(): Flow<List<BookSourcePart>> = flowOf {
        sorted().filter { !it.enabledExplore }.map { view(it) }
    }

    override fun flowExplore(key: String): Flow<List<BookSourcePart>> = flowOf {
        sorted().filter {
            it.enabledExplore && hasExplore(it) &&
                (sqlLikeContains(it.bookSourceGroup, key) || sqlLikeContains(it.bookSourceName, key))
        }.map { view(it) }
    }

    override fun flowGroupExplore(key: String): Flow<List<BookSourcePart>> = flowOf {
        sorted().filter {
            it.enabledExplore && hasExplore(it) && groupBoundaryMatch(it.bookSourceGroup, key)
        }.map { view(it) }
    }

    override fun flowGroupsUnProcessed(): Flow<List<String>> = flowOf {
        unprocessedGroups(sorted())
    }

    override fun flowEnabledGroupsUnProcessed(): Flow<List<String>> = flowOf {
        unprocessedGroups(sorted().filter { it.enabled })
    }

    override fun flowExploreGroupsUnProcessed(): Flow<List<String>> = flowOf {
        unprocessedGroups(sorted().filter { it.enabledExplore && hasExplore(it) })
    }

    // ---------- 列表查询 ----------

    override fun search(searchKey: String): List<BookSource> = sorted().filter { source ->
        sqlLikeContains(source.bookSourceName, searchKey) ||
            sqlLikeContains(source.bookSourceGroup, searchKey) ||
            sqlLikeContains(source.bookSourceUrl, searchKey) ||
            sqlLikeContains(source.bookSourceComment, searchKey)
    }.map { copyOf(it) }

    override fun groupSearch(searchKey: String): List<BookSource> = sorted()
        .filter { groupBoundaryMatch(it.bookSourceGroup, searchKey) }
        .map { copyOf(it) }

    override fun getByGroup(group: String): List<BookSource> = sorted()
        .filter { sqlLikeContains(it.bookSourceGroup, group) }
        .map { copyOf(it) }

    override fun getEnabledByGroup(group: String): List<BookSource> = sorted()
        .filter { it.enabled && groupBoundaryMatch(it.bookSourceGroup, group) }
        .map { copyOf(it) }

    override fun getEnabledPartByGroup(group: String): List<BookSourcePart> = sorted()
        .filter { it.enabled && groupBoundaryMatch(it.bookSourceGroup, group) }
        .map { view(it) }

    override fun getPartByGroup(group: String): List<BookSourcePart> = sorted()
        .filter { groupBoundaryMatch(it.bookSourceGroup, group) }
        .map { view(it) }

    override fun getEnabledByType(type: Int): List<BookSource> = sorted()
        .filter { hasPattern(it) && it.bookUrlPattern != "NONE" && it.bookSourceType == type }
        .map { copyOf(it) }

    override fun getBookSourceAddBook(baseUrl: String): BookSource? =
        sorted().firstOrNull { it.enabled && it.bookSourceUrl == baseUrl }?.let { copyOf(it) }

    override fun getBookSource(key: String): BookSource? =
        sorted().firstOrNull { it.bookSourceUrl == key }?.let { copyOf(it) }

    override fun getBookSourcePart(key: String): BookSourcePart? =
        sorted().firstOrNull { it.bookSourceUrl == key }?.let { view(it) }

    override fun allCount(): Int = rows.size

    override fun has(key: String): Boolean = rows.any { it.bookSourceUrl == key }

    // ---------- 全表投影 ----------

    override val hasBookUrlPattern: List<BookSourcePart>
        get() = sorted()
            .filter { it.enabled && hasPattern(it) && it.bookUrlPattern != "NONE" }
            .map { view(it) }

    override val noGroup: List<BookSource>
        get() = sorted().filter { it.bookSourceGroup.isNullOrEmpty() }.map { copyOf(it) }

    override val all: List<BookSource>
        get() = sorted().map { copyOf(it) }

    override val allPart: List<BookSourcePart>
        get() = sorted().map { view(it) }

    override val allEnabled: List<BookSource>
        get() = sorted().filter { it.enabled }.map { copyOf(it) }

    override val allEnabledPart: List<BookSourcePart>
        get() = sorted().filter { it.enabled }.map { view(it) }

    override val allDisabled: List<BookSource>
        get() = sorted().filter { !it.enabled }.map { copyOf(it) }

    override val allNoGroup: List<BookSource>
        get() = sorted().filter {
            it.bookSourceGroup.isNullOrEmpty() || sqlLikeContains(it.bookSourceGroup, "未分组")
        }.map { copyOf(it) }

    override val allEnabledExplore: List<BookSource>
        get() = sorted().filter { it.enabledExplore }.map { copyOf(it) }

    override val allDisabledExplore: List<BookSource>
        get() = sorted().filter { !it.enabledExplore }.map { copyOf(it) }

    // 上游 L255 的 SQL 是 `where loginUrl is not null and loginUrl != ''`——**不 trim**，与 view 里
    // hasLoginUrl 的 `trim(loginUrl) <> ''` 是两个口径；"  " 在这里算「有登录地址」。
    override val allLogin: List<BookSource>
        get() = sorted().filter { it.loginUrl != null && it.loginUrl != "" }.map { copyOf(it) }

    override val allTextEnabledPart: List<BookSourcePart>
        get() = sorted().filter { it.enabled && it.bookSourceType == 0 }.map { view(it) }

    override val allGroupsUnProcessed: List<String>
        get() = unprocessedGroups(sorted())

    override val allEnabledGroupsUnProcessed: List<String>
        get() = unprocessedGroups(sorted().filter { it.enabled })

    // ---------- 写面 ----------

    override fun insert(vararg bookSource: BookSource) {
        bookSource.forEach { put(copyOf(it)) }
    }

    override fun update(vararg bookSource: BookSource) {
        bookSource.forEach { put(copyOf(it)) }
    }

    override fun delete(vararg bookSource: BookSource) {
        bookSource.forEach { removeByUrl(it.bookSourceUrl) }
    }

    override fun delete(key: String) {
        deleteByKeyCalls.add(key)
        removeByUrl(key)
    }

    override val minOrder: Int
        get() = rows.minOfOrNull { it.customOrder } ?: 0

    override val maxOrder: Int
        get() = rows.maxOfOrNull { it.customOrder } ?: 0

    override val hasDuplicateOrder: Boolean
        get() = rows.groupBy { it.customOrder }.any { it.value.size > 1 }

    override fun enable(bookSourceUrl: String, enable: Boolean) {
        val index = rows.indexOfFirst { it.bookSourceUrl == bookSourceUrl }
        if (index >= 0) rows[index] = rows[index].copy(enabled = enable)
    }

    override fun enableExplore(bookSourceUrl: String, enable: Boolean) {
        val index = rows.indexOfFirst { it.bookSourceUrl == bookSourceUrl }
        if (index >= 0) rows[index] = rows[index].copy(enabledExplore = enable)
    }

    override fun upOrder(bookSourceUrl: String, customOrder: Int) {
        val index = rows.indexOfFirst { it.bookSourceUrl == bookSourceUrl }
        if (index >= 0) rows[index] = rows[index].copy(customOrder = customOrder)
    }

    override fun upGroup(bookSourceUrl: String, bookSourceGroup: String) {
        val index = rows.indexOfFirst { it.bookSourceUrl == bookSourceUrl }
        if (index >= 0) rows[index] = rows[index].copy(bookSourceGroup = bookSourceGroup)
    }
}
