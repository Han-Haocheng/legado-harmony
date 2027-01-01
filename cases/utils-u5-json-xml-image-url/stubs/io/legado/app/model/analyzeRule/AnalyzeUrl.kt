package io.legado.app.model.analyzeRule

/** 边界替身：UrlUtil 只用 AnalyzeUrl.url / headerMap 与 companion paramPattern（CustomUrl.kt 用）。 */
class AnalyzeUrl(val url: String, val headerMap: Map<String, String>? = null) {
    companion object {
        val paramPattern: Regex = Regex("\\s*,\\s*(?=\\{)")
    }
}
