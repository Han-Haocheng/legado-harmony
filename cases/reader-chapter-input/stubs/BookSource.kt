package io.legado.app.data.entities

/** 边界替身：isPayable 只读 getContentRule()?.payAction；bookUrl 供 harness 投影。 */
class ContentRule(var payAction: String? = null)

class BookSource(
    val bookUrl: String = "",
    private val contentRule: ContentRule = ContentRule(),
) {
    fun getContentRule(): ContentRule = contentRule
}
