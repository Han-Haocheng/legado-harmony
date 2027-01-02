package io.legado.app.feature.reader.core.model

/**
 * 手工抽取副本（#792）：上游 ReaderChapterBlockMeasurer.kt:795-828 的
 * `private fun ReaderTextStyle.merge(override: ReaderCharacterStyle?)` 逐行照抄（仅去掉 private，
 * 供 harness 直接调用）。源 pin 2e2c63c3a7d2786719919fd0b11a197af9cf29bd。
 */
import io.legado.app.feature.reader.core.style.ReaderCharacterStyle

fun ReaderTextStyle.merge(override: ReaderCharacterStyle?): ReaderTextStyle {
    if (override == null) return this
    return copy(
        colorArgb = override.colorArgb ?: colorArgb,
        backgroundArgb = override.backgroundArgb ?: backgroundArgb,
        borderColorArgb = override.borderColorArgb ?: borderColorArgb,
        borderWidthPx = if (override.borderColorArgb != null) override.borderWidthPx else borderWidthPx,
        borderRadiusPx = if (override.borderColorArgb != null) override.borderRadiusPx else borderRadiusPx,
        underline = override.underline ?: underline,
        fontPath = override.fontPath ?: fontPath,
        fontWeight = override.fontWeight ?: fontWeight,
        italic = override.italic ?: italic,
        fontSizePx = (fontSizePx + override.fontSizeOffsetPx).coerceAtLeast(1f),
        backgroundImage = override.backgroundImage ?: backgroundImage,
        matchSpacingBeforePx = maxOf(matchSpacingBeforePx, override.matchSpacingBeforePx),
        matchSpacingAfterPx = maxOf(matchSpacingAfterPx, override.matchSpacingAfterPx),
        linePadTopPx = maxOf(linePadTopPx, override.linePadTopPx),
        linePadBottomPx = maxOf(linePadBottomPx, override.linePadBottomPx),
    )
}
