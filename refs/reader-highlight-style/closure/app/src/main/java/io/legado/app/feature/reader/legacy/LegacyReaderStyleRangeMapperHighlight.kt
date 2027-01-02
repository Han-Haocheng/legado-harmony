package io.legado.app.feature.reader.legacy

/**
 * 手工抽取副本（#792，上游 pin 2e2c63c3a7d2786719919fd0b11a197af9cf29bd）。
 * 源：app/src/main/java/io/legado/app/feature/reader/legacy/LegacyReaderStyleRangeMapper.kt
 *
 * 抽取范围：
 *   - styleOf / rangesForLiteralRange / matchRanges / toReaderStyle 逐行照抄；
 *   - mapForRules：上游 map() 里「高亮规则」那一段循环逐行照抄（用户标记 processes 与
 *     角色气泡 castBubbles 两条支路不在 #792 范围，未抽，见 README「转写面」）；
 *   - backgroundImageSize 逐行照抄（依赖平台读图替身 ReaderTextBackgroundLoader）。
 */
import io.legado.app.data.entities.HighlightRule
import io.legado.app.feature.reader.core.model.ReaderTextBackgroundImage
import io.legado.app.feature.reader.core.model.ReaderUnderline
import io.legado.app.feature.reader.core.model.withBitmapSize
import io.legado.app.feature.reader.core.style.ReaderCharacterStyle
import io.legado.app.feature.reader.core.style.ReaderStyleRange
import io.legado.app.feature.reader.core.style.ReaderStyleTarget
import io.legado.app.feature.reader.platform.ReaderTextBackgroundLoader
import io.legado.app.help.config.ReadBookConfig
import io.legado.app.utils.dpToPx
import io.legado.app.utils.spToPx

object LegacyReaderStyleRangeMapperHighlight {

    fun styleOf(rule: HighlightRule): ReaderCharacterStyle = rule.toReaderStyle().copy(
        matchSpacingBeforePx = rule.letterSpacingBefore.dpToPx().takeIf { it > 0f } ?: 0f,
        matchSpacingAfterPx = rule.letterSpacingAfter.dpToPx().takeIf { it > 0f } ?: 0f,
    )

    fun rangesForLiteralRange(
        rule: HighlightRule,
        start: Int,
        endExclusive: Int,
        target: ReaderStyleTarget,
        priority: Int,
    ): List<ReaderStyleRange> =
        if (start < endExclusive) rule.matchRanges(start, endExclusive, target, priority)
        else emptyList()

    /** 上游 map() 的高亮规则循环（不含 processes / castBubbles）。 */
    fun mapForRules(
        titleText: String,
        bodyText: String,
        rules: List<HighlightRule>,
    ): List<ReaderStyleRange> {
        val result = mutableListOf<ReaderStyleRange>()
        rules.filter(HighlightRule::enabled).forEachIndexed { index, rule ->
            val regex = runCatching { Regex(rule.pattern) }.getOrNull() ?: return@forEachIndexed
            val targets = when (rule.targetScope) {
                HighlightRule.TARGET_TITLE -> listOf(titleText to ReaderStyleTarget.TITLE)
                HighlightRule.TARGET_BODY -> listOf(bodyText to ReaderStyleTarget.BODY)
                else -> listOf(titleText to ReaderStyleTarget.TITLE, bodyText to ReaderStyleTarget.BODY)
            }
            targets.forEach { (text, target) ->
                regex.findAll(text).forEach { match ->
                    val start = match.range.first
                    val endExclusive = match.range.last + 1
                    if (start < endExclusive) {
                        result += rule.matchRanges(start, endExclusive, target, index)
                    }
                }
            }
        }
        return result
    }

    private fun HighlightRule.matchRanges(
        start: Int,
        endExclusive: Int,
        target: ReaderStyleTarget,
        priority: Int,
    ): List<ReaderStyleRange> {
        val base = toReaderStyle()
        val before = letterSpacingBefore.dpToPx().takeIf { it > 0f } ?: 0f
        val after = letterSpacingAfter.dpToPx().takeIf { it > 0f } ?: 0f
        if (endExclusive - start == 1) {
            return listOf(
                ReaderStyleRange(
                    start = start,
                    endExclusive = endExclusive,
                    target = target,
                    style = base.copy(
                        matchSpacingBeforePx = before,
                        matchSpacingAfterPx = after,
                    ),
                    priority = priority,
                )
            )
        }
        return buildList(3) {
            add(
                ReaderStyleRange(
                    start = start,
                    endExclusive = start + 1,
                    target = target,
                    style = base.copy(matchSpacingBeforePx = before),
                    priority = priority,
                )
            )
            add(
                ReaderStyleRange(
                    start = start + 1,
                    endExclusive = endExclusive - 1,
                    target = target,
                    style = base,
                    priority = priority,
                )
            )
            add(
                ReaderStyleRange(
                    start = endExclusive - 1,
                    endExclusive = endExclusive,
                    target = target,
                    style = base.copy(matchSpacingAfterPx = after),
                    priority = priority,
                )
            )
        }
    }

    private fun HighlightRule.toReaderStyle() = ReaderCharacterStyle(
        colorArgb = textColor,
        backgroundArgb = bgColor,
        // 边框是一个整体：颜色没给，粗细与圆角就不单独存在，样式里不会出现无主的三件套。
        borderColorArgb = borderColor,
        borderWidthPx = borderColor?.let { borderWidth.dpToPx() } ?: 0f,
        borderRadiusPx = borderColor?.let { borderRadius.dpToPx() } ?: 0f,
        underline = underlineMode.takeIf { it != 0 }?.let {
            ReaderUnderline(
                mode = it,
                colorArgb = underlineColor ?: textColor ?: ReadBookConfig.textColor,
                widthPx = underlineWidth.dpToPx(),
                offsetPx = underlineOffset.dpToPx(),
                svgPath = underlineSvgPath.orEmpty(),
                dashOnPx = 8f.dpToPx(),
                dashOffPx = 5f.dpToPx(),
                waveAmplitudePx = 3f.dpToPx(),
                waveLengthPx = 12f.dpToPx(),
                doubleLineGapPx = 3f.dpToPx(),
            )
        },
        fontPath = fontPath,
        fontWeight = fontWeight.takeIf { it != 400 },
        italic = isItalic,
        fontSizeOffsetPx = fontSizeOffset.toFloat().spToPx(),
        linePadTopPx = lineSpacingTop.dpToPx().takeIf { it > 0f } ?: 0f,
        linePadBottomPx = lineSpacingBottom.dpToPx().takeIf { it > 0f } ?: 0f,
        backgroundImage = bgImage?.takeIf(String::isNotBlank)?.let {
            val automatic = if (manualNineSlice) null else {
                ReaderTextBackgroundLoader.nineSliceFractions(it)
            }
            ReaderTextBackgroundImage(
                source = it,
                fit = bgImageFit,
                scale = bgImageScale,
                ninePatchLeft = automatic?.left ?: npLeft,
                ninePatchRight = automatic?.right ?: npRight,
                ninePatchTop = automatic?.top ?: npTop,
                ninePatchBottom = automatic?.bottom ?: npBottom,
                lengthOffsetLeftPx = bgLengthOffsetLeft.dpToPx(),
                lengthOffsetRightPx = bgLengthOffsetRight.dpToPx(),
            ).let { image ->
                val (width, height) = backgroundImageSize(it)
                image.withBitmapSize(width, height)
            }
        },
    )

    private fun backgroundImageSize(path: String): Pair<Int, Int> {
        val bitmap = ReaderTextBackgroundLoader.load(path)
        return if (bitmap == null) {
            ReaderTextBackgroundLoader.dimensions(path)
        } else {
            bitmap.width to bitmap.height
        }
    }
}
