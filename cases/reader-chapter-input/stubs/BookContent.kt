package io.legado.app.help.book

/** 边界替身：ReaderChapterInput 只持有引用；harness 投影 textList / sameTitleRemoved。 */
class BookContent(
    val sameTitleRemoved: Boolean = false,
    val textList: List<String> = emptyList(),
)
