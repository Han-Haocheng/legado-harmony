package io.legado.app.domain.model

/** 边界替身：上游 TranslationModels.kt:29 的 TextChunk（ContentChunker 依赖它，本批不转 TranslationModels）。 */
data class TextChunk(
    val index: Int,
    val content: String,
    val paragraphIndices: List<Int>,
)
