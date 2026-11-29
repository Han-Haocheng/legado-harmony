/*
 * 边界桩：BookSource 的裁剪版，只保留本切片消费的字段与纯字符串方法。
 *
 * 上游 data/entities/BookSource.kt（334 行）依赖 Parcelable / @Entity(-Room) / GSON / 六个规则实体
 * （SearchRule、ExploreRule、BookInfoRule、TocRule、ContentRule、ReviewRule），这些属平台面与规则解析面，
 * 不是本切片的证据对象。
 *
 * 删除面（README「转写面（重要）」逐条登记）：
 *   @Parcelize / @Suppress / @TypeConverters / @Entity / @Ignore / @IgnoredOnParcel、
 *   BaseSource 接口（其 6 个 override 字段保留、去掉 override 关键字）、rule* 六个规则字段与各自 getter、
 *   temporaryVariable + get/setTemporaryVariable、equal(BookSource)、Converters 内部类、
 *   getCheckKeyword(default: String)（依赖 SearchRule）。
 * 保留面：字段名 / 类型 / 默认值 / 声明顺序与上游 L33-105 一致；纯字符串方法体逐字照抄（L128-134、L178-226、L240-252），
 *   唯一改写是把 upstream 的 `equal(a,b)` 私有辅助（规则字段比较用）一并删掉。
 */
package io.legado.app.data.entities

import android.text.TextUtils
import io.legado.app.constant.AppPattern
import io.legado.app.utils.splitNotBlank

@Suppress("unused")
data class BookSource(
    // 地址，包括 http/https
    var bookSourceUrl: String = "",
    // 名称
    var bookSourceName: String = "",
    // 分组
    var bookSourceGroup: String? = null,
    // 类型，0 文本，1 音频, 2 图片, 3 文件（指的是类似知轩藏书只提供下载的网站）, 4 视频
    var bookSourceType: Int = 0,
    // 详情页url正则
    var bookUrlPattern: String? = null,
    // 手动排序编号
    var customOrder: Int = 0,
    // 是否启用
    var enabled: Boolean = true,
    // 启用发现
    var enabledExplore: Boolean = true,
    // js库
    var jsLib: String? = null,
    // 启用okhttp CookieJar 自动保存每次请求的cookie
    var enabledCookieJar: Boolean? = true,
    // 并发率
    var concurrentRate: String? = null,
    // 请求头
    var header: String? = null,
    // 登录地址
    var loginUrl: String? = null,
    // 登录UI
    var loginUi: String? = null,
    // 登录检测js
    var loginCheckJs: String? = null,
    // 封面解密js
    var coverDecodeJs: String? = null,
    // 注释
    var bookSourceComment: String? = null,
    // 自定义变量说明
    var variableComment: String? = null,
    // 最后更新时间，用于排序
    var lastUpdateTime: Long = 0,
    // 响应时间，用于排序
    var respondTime: Long = 180000L,
    // 智能排序的权重
    var weight: Int = 0,
    // 发现url
    var exploreUrl: String? = null,
    // 发现筛选规则
    var exploreScreen: String? = null,
    // 搜索url
    var searchUrl: String? = null,
    @ColumnInfoCompat
    var eventListener: Boolean = false, // 是否监听事件来执行回调规则
    @ColumnInfoCompat
    var customButton: Boolean = false, //由书源控制的自定义按钮
    // 首页模块定义，JSON数组。每个元素: key, type(banner/ranking/grid/card/filter), title, args?, url?
    var homepageModules: String? = null
) {

    override fun hashCode(): Int {
        return bookSourceUrl.hashCode()
    }

    override fun equals(other: Any?): Boolean {
        return if (other is BookSource) other.bookSourceUrl == bookSourceUrl else false
    }

    fun getDisPlayNameGroup(): String {
        return if (bookSourceGroup.isNullOrBlank()) {
            bookSourceName
        } else {
            String.format("%s (%s)", bookSourceName, bookSourceGroup)
        }
    }

    fun addGroup(groups: String): BookSource {
        bookSourceGroup?.splitNotBlank(AppPattern.splitGroupRegex)?.toHashSet()?.let {
            it.addAll(groups.splitNotBlank(AppPattern.splitGroupRegex))
            bookSourceGroup = TextUtils.join(",", it)
        }
        if (bookSourceGroup.isNullOrBlank()) bookSourceGroup = groups
        return this
    }

    fun removeGroup(groups: String): BookSource {
        bookSourceGroup?.splitNotBlank(AppPattern.splitGroupRegex)?.toHashSet()?.let {
            it.removeAll(groups.splitNotBlank(AppPattern.splitGroupRegex).toSet())
            bookSourceGroup = TextUtils.join(",", it)
        }
        return this
    }

    fun hasGroup(group: String): Boolean {
        bookSourceGroup?.splitNotBlank(AppPattern.splitGroupRegex)?.toHashSet()?.let {
            return it.indexOf(group) != -1
        }
        return false
    }

    fun removeInvalidGroups() {
        removeGroup(getInvalidGroupNames())
    }

    fun removeErrorComment() {
        bookSourceComment = bookSourceComment
            ?.split("\n\n")
            ?.filterNot {
                it.startsWith("// Error: ")
            }?.joinToString("\n")
    }

    fun getInvalidGroupNames(): String {
        return bookSourceGroup?.splitNotBlank(AppPattern.splitGroupRegex)?.toHashSet()?.filter {
            "失效" in it || it == "校验超时"
        }?.joinToString() ?: ""
    }

    fun getDisplayVariableComment(otherComment: String): String {
        return if (variableComment.isNullOrBlank()) {
            otherComment
        } else {
            "${variableComment}\n$otherComment"
        }
    }
}

/** 上游 @ColumnInfo(defaultValue = "0") 的语义替身：注解在本切片只影响 SQLite DDL，不参与任何计算。 */
@Retention(AnnotationRetention.BINARY)
@Target(AnnotationTarget.PROPERTY, AnnotationTarget.FIELD, AnnotationTarget.VALUE_PARAMETER)
annotation class ColumnInfoCompat(val defaultValue: String = "")
