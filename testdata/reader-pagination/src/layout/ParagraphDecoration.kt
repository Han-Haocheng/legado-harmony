package io.legado.app.feature.reader.core.layout

enum class ReaderParagraphDecorationKind { QUOTE, BULLET }

data class ReaderParagraphDecoration(
    val kind: ReaderParagraphDecorationKind,
    val colorArgb: Int?,
    val sizePx: Float,
    val leadingOffsetPx: Float = 0f,
    val label: String? = null,
)

data class ReaderImageDimensions(val widthPx: Float, val heightPx: Float)

enum class ReaderImageLayoutMode { AUTO, INLINE, STANDALONE, FULL_WIDTH, SINGLE_PAGE }

enum class ReaderInlineImagePlaceholder(val placeholderChar: String) {
    SRC_REPLACE("袮"),
    REVIEW("꧁"),
}
