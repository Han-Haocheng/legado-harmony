package io.legado.app.data.entities

import io.legado.app.data.entities.rule.ContentRule

/** 边界替身：ImageUtils 只读 BookSource.coverDecodeJs / getContentRule().imageDecode / evalJS。 */
class BookSource : BaseSource {
    var bookSourceUrl: String = ""
    var bookSourceName: String = ""
    var coverDecodeJs: String? = null
    var ruleContent: ContentRule = ContentRule()

    fun getContentRule(): ContentRule = ruleContent
}
