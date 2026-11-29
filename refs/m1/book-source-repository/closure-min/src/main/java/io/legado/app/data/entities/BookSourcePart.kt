/*
 * 边界桩：BookSourcePart 的裁剪版（DATABASE VIEW book_sources_part 的行模型）。
 *
 * 上游 data/entities/BookSourcePart.kt（81 行）依赖 @DatabaseView 注解、io.legado.app.data.appDb 全局单例、
 * android.text.TextUtils。
 *
 * 删除面：@DatabaseView(DATABASE VIEW 的 SQL 由 stubs/dao/BookSourceDaoStub.kt 的 view() 投影承担)、
 *   getBookSource()（要 appDb 全局单例）、文件末 `List<BookSourcePart>.toBookSource()` 扩展（同样要 appDb）。
 * 保留面：11 个字段名/类型/默认值/顺序与上游 L14-33 一致；hashCode/equals/getDisPlayNameGroup/addGroup/removeGroup
 *   方法体逐字照抄（L37-79）。
 */
package io.legado.app.data.entities

import android.text.TextUtils
import io.legado.app.constant.AppPattern
import io.legado.app.utils.splitNotBlank

@Suppress("unused")
data class BookSourcePart(
    // 地址，包括 http/https
    var bookSourceUrl: String = "",
    // 名称
    var bookSourceName: String = "",
    // 分组
    var bookSourceGroup: String? = null,
    // 手动排序编号
    var customOrder: Int = 0,
    // 是否启用
    var enabled: Boolean = true,
    // 启用发现
    var enabledExplore: Boolean = true,
    // 是否有登录地址
    var hasLoginUrl: Boolean = false,
    // 最后更新时间，用于排序
    var lastUpdateTime: Long = 0,
    // 响应时间，用于排序
    var respondTime: Long = 180000L,
    // 智能排序的权重
    var weight: Int = 0,
    // 是否有发现url
    var hasExploreUrl: Boolean = false
) {

    override fun hashCode(): Int {
        return bookSourceUrl.hashCode()
    }

    override fun equals(other: Any?): Boolean {
        return if (other is BookSourcePart) other.bookSourceUrl == bookSourceUrl else false
    }

    fun getDisPlayNameGroup(): String {
        return if (bookSourceGroup.isNullOrBlank()) {
            bookSourceName
        } else {
            String.format("%s (%s)", bookSourceName, bookSourceGroup)
        }
    }

    fun addGroup(groups: String) {
        bookSourceGroup?.splitNotBlank(AppPattern.splitGroupRegex)?.toHashSet()?.let {
            it.addAll(groups.splitNotBlank(AppPattern.splitGroupRegex))
            bookSourceGroup = TextUtils.join(",", it)
        }
        if (bookSourceGroup.isNullOrBlank()) bookSourceGroup = groups
    }

    fun removeGroup(groups: String) {
        bookSourceGroup?.splitNotBlank(AppPattern.splitGroupRegex)?.toHashSet()?.let {
            it.removeAll(groups.splitNotBlank(AppPattern.splitGroupRegex).toSet())
            bookSourceGroup = TextUtils.join(",", it)
        }
    }

}
