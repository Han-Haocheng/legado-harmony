package io.legado.app.feature.reader.legacy

/**
 * 手工抽取副本（#792）：上游 LegacyReaderPaginationStyleFactory.kt create() 的 pageUnderline 段，
 * 把 ReadBookConfig 单例读取与 book.isImage 判据展开为入参，公式逐项照抄。源 pin 2e2c63c。
 */
import io.legado.app.feature.reader.core.layout.ReaderPageUnderline
import io.legado.app.utils.dpToPx

fun legacyPageUnderlineFromConfig(
    underline: Boolean,
    underlineHeight: Int,
    underlinePadding: Int,
    underlineExtend: Boolean,
    dottedLine: Boolean,
    dottedBase: Float,
    dottedRatio: Float,
    isEInkMode: Boolean,
    colorArgb: Int,
    isImageBook: Boolean,
): ReaderPageUnderline? = underline.takeIf { it && !isImageBook }?.let {
    ReaderPageUnderline(
        colorArgb = colorArgb,
        widthPx = underlineHeight.toFloat(),
        offsetPx = (underlinePadding - 10).dpToPx().toFloat(),
        extendToColumn = underlineExtend,
        dashed = dottedLine && !isEInkMode,
        dashOnPx = dottedBase,
        dashOffPx = dottedRatio,
    )
}
