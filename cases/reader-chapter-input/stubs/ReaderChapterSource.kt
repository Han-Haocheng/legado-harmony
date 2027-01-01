package io.legado.app.feature.reader.core.source

/** 边界替身：ReaderChapterInput 只持有引用；harness 投影 chapterIndex/title。 */
class ReaderChapterSource(
    val chapterIndex: Int = 0,
    val title: String = "",
)
