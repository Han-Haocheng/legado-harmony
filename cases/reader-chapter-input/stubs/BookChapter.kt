package io.legado.app.data.entities

/** 边界替身：ReaderChapterInput 持有 + isPayable 读 isVip / isPay；index 用于 key 投影。 */
class BookChapter(
    val index: Int = 0,
    val title: String = "",
    val isVip: Boolean = false,
    val isPay: Boolean = false,
)
