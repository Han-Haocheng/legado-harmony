package io.legado.app.data.entities

/**
 * 边界替身：BaseSource / BookSource / RssSource / BookContentProcess。
 * 上游实体带 Room/Parcelable/大量 Android 依赖，闭包只取 help/source/BaseSourceExtensions.kt 与
 * help/book/BookContent.kt 需要的字段（jsLib）与类型名；行为面不在本等价证据内。
 */
interface BaseSource {
    val jsLib: String?
}

data class BookSource(override val jsLib: String? = null) : BaseSource

data class RssSource(override val jsLib: String? = null) : BaseSource

data class BookContentProcess(val id: String = "p")
