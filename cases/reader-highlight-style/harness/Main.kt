package io.legado.app.feature.reader.legacy

import io.legado.app.data.entities.HighlightRule
import io.legado.app.feature.reader.core.model.ReaderElement
import io.legado.app.feature.reader.core.model.ReaderPage
import io.legado.app.feature.reader.core.model.ReaderPageId
import io.legado.app.feature.reader.core.model.ReaderRect
import io.legado.app.feature.reader.core.model.ReaderTextBackgroundImage
import io.legado.app.feature.reader.core.model.ReaderTextShadow
import io.legado.app.feature.reader.core.model.ReaderTextStyle
import io.legado.app.feature.reader.core.model.ReaderUnderline
import io.legado.app.feature.reader.core.model.frameBottomPx
import io.legado.app.feature.reader.core.model.frameLeftPx
import io.legado.app.feature.reader.core.model.frameRightPx
import io.legado.app.feature.reader.core.model.frameTopPx
import io.legado.app.feature.reader.core.model.merge
import io.legado.app.feature.reader.core.model.textBackgroundRuns
import io.legado.app.feature.reader.core.model.underlineRuns
import io.legado.app.feature.reader.core.style.ReaderCharacterStyle
import io.legado.app.feature.reader.core.style.ReaderCharacterStyleResolver
import io.legado.app.feature.reader.core.style.ReaderStyleRange
import io.legado.app.feature.reader.core.style.ReaderStyleTarget
import io.legado.app.feature.reader.core.style.mergeBackgroundBounds
import io.legado.app.help.config.ReadBookConfig
import java.util.Locale

/**
 * reader-highlight-style 的 JVM golden harness（#792 / 784-a）。
 * 只负责构造确定性输入与序列化被测上游实现输出；不含被测逻辑。
 * 字段编码与 src/scenarios.ts 逐项同构（浮点 %.3f / 颜色 x+8位hex / null=- / 文本转义）。
 */
object Main {
    private val scenarios = LinkedHashMap<String, MutableList<String>>()

    private fun rec(scenario: String, row: String) {
        scenarios.getOrPut(scenario) { mutableListOf() }.add(row)
    }

    private fun pad8(v: String): String = if (v.length >= 8) v else "0".repeat(8 - v.length) + v
    private fun f(v: Float): String = String.format(Locale.ROOT, "%.3f", v)
    private fun c(v: Int?): String = if (v == null) "-" else "x" + pad8(Integer.toHexString(v).uppercase())
    private fun n(v: Int?): String = if (v == null) "-" else v.toString()
    private fun b(v: Boolean?): String = if (v == null) "-" else if (v) "1" else "0"

    private fun esc(value: String): String {
        val out = StringBuilder()
        for (ch in value) {
            when {
                ch == '\\' -> out.append("\\\\")
                ch == '|' -> out.append("\\p")
                ch == ';' -> out.append("\\s")
                ch == ',' -> out.append("\\c")
                ch == '\n' -> out.append("\\n")
                ch == '\r' -> out.append("\\r")
                ch == '\t' -> out.append("\\t")
                else -> out.append(ch)
            }
        }
        return out.toString()
    }

    private fun str(v: String?): String = if (v == null) "-" else esc(v)
    private fun rect(r: ReaderRect): String = f(r.left) + "," + f(r.top) + "," + f(r.right) + "," + f(r.bottom)

    private fun underlineDump(u: ReaderUnderline?): String =
        if (u == null) "-" else listOf(
            n(u.mode), c(u.colorArgb), f(u.widthPx), f(u.offsetPx), esc(u.svgPath),
            f(u.dashOnPx), f(u.dashOffPx), f(u.waveAmplitudePx), f(u.waveLengthPx), f(u.doubleLineGapPx),
        ).joinToString(",")

    private fun imageDump(img: ReaderTextBackgroundImage?): String =
        if (img == null) "-" else listOf(
            esc(img.source), n(img.fit), f(img.scale), f(img.ninePatchLeft), f(img.ninePatchRight),
            f(img.ninePatchTop), f(img.ninePatchBottom), f(img.lengthOffsetLeftPx), f(img.lengthOffsetRightPx),
            f(img.contentInsetLeftPx), f(img.contentInsetRightPx), f(img.contentInsetTopPx), f(img.contentInsetBottomPx),
            f(img.contentBandHeightPx),
        ).joinToString(",")

    private fun shadowDump(s: ReaderTextShadow?): String =
        if (s == null) "-" else listOf(c(s.colorArgb), f(s.radiusPx), f(s.dxPx), f(s.dyPx)).joinToString(",")

    private fun charStyleDump(style: ReaderCharacterStyle?): String =
        if (style == null) "-" else listOf(
            c(style.colorArgb), c(style.backgroundArgb), c(style.borderColorArgb), f(style.borderWidthPx),
            f(style.borderRadiusPx), underlineDump(style.underline), str(style.fontPath), n(style.fontWeight),
            b(style.italic), f(style.fontSizeOffsetPx), str(style.markingId), imageDump(style.backgroundImage),
            f(style.matchSpacingBeforePx), f(style.matchSpacingAfterPx), f(style.linePadTopPx), f(style.linePadBottomPx),
        ).joinToString("|")

    private fun textStyleDump(style: ReaderTextStyle): String = listOf(
        c(style.colorArgb), f(style.fontSizePx), str(style.fontPath), n(style.fontWeight), b(style.italic),
        c(style.backgroundArgb), c(style.borderColorArgb), f(style.borderWidthPx), f(style.borderRadiusPx),
        underlineDump(style.underline), shadowDump(style.shadow), imageDump(style.backgroundImage),
        esc(style.fontFamily), b(style.linearText), b(style.strikeThrough), b(style.nativeUnderline),
        f(style.matchSpacingBeforePx), f(style.matchSpacingAfterPx), f(style.linePadTopPx), f(style.linePadBottomPx),
    ).joinToString("|")

    private fun rangeDump(r: ReaderStyleRange): String =
        r.start.toString() + "-" + r.endExclusive + "|" + r.target.name + "|" + r.priority + "|" + charStyleDump(r.style)

    private fun rule(
        pattern: String,
        targetScope: Int = 0,
        enabled: Boolean = true,
        textColor: Int? = null,
        bgColor: Int? = null,
        underlineMode: Int = 0,
        underlineColor: Int? = null,
        underlineWidth: Float = 1f,
        underlineOffset: Float = 2f,
        underlineSvgPath: String? = null,
        bgImage: String? = null,
        bgImageFit: Int = 0,
        bgImageScale: Float = 1f,
        fontPath: String? = null,
        fontWeight: Int = 400,
        isItalic: Boolean = false,
        fontSizeOffset: Int = 0,
        npLeft: Float = 0.1f,
        npRight: Float = 0.1f,
        npTop: Float = 0.1f,
        npBottom: Float = 0.1f,
        manualNineSlice: Boolean = true,
        letterSpacingBefore: Float = 0f,
        letterSpacingAfter: Float = 0f,
        lineSpacingTop: Float = 0f,
        lineSpacingBottom: Float = 0f,
        bgLengthOffsetLeft: Float = 0f,
        bgLengthOffsetRight: Float = 0f,
        borderColor: Int? = null,
        borderWidth: Float = 1f,
        borderRadius: Float = 4f,
    ): HighlightRule {
        val r = HighlightRule()
        r.pattern = pattern
        r.targetScope = targetScope
        r.enabled = enabled
        r.textColor = textColor
        r.bgColor = bgColor
        r.underlineMode = underlineMode
        r.underlineColor = underlineColor
        r.underlineWidth = underlineWidth
        r.underlineOffset = underlineOffset
        r.underlineSvgPath = underlineSvgPath
        r.bgImage = bgImage
        r.bgImageFit = bgImageFit
        r.bgImageScale = bgImageScale
        r.fontPath = fontPath
        r.fontWeight = fontWeight
        r.isItalic = isItalic
        r.fontSizeOffset = fontSizeOffset
        r.npLeft = npLeft
        r.npRight = npRight
        r.npTop = npTop
        r.npBottom = npBottom
        r.manualNineSlice = manualNineSlice
        r.letterSpacingBefore = letterSpacingBefore
        r.letterSpacingAfter = letterSpacingAfter
        r.lineSpacingTop = lineSpacingTop
        r.lineSpacingBottom = lineSpacingBottom
        r.bgLengthOffsetLeft = bgLengthOffsetLeft
        r.bgLengthOffsetRight = bgLengthOffsetRight
        r.borderColor = borderColor
        r.borderWidth = borderWidth
        r.borderRadius = borderRadius
        return r
    }

    @JvmStatic
    fun main(args: Array<String>) {
        ReadBookConfig.textColor = 0xFF112233.toInt()

        // s1_rule_style：规则 → ReaderCharacterStyle（styleOf 覆盖全部字段 + 命中字距）
        val rBasic = rule("甲", textColor = 0xFF112233.toInt(), bgColor = 0xFF445566.toInt(),
            borderColor = 0xFF778899.toInt(), borderWidth = 1f, borderRadius = 4f, underlineMode = 1)
        val rUnderlineColor = rule("乙", textColor = null, underlineMode = 2,
            underlineColor = 0xFFAA0000.toInt(), underlineWidth = 4f, underlineOffset = 0f,
            underlineSvgPath = "M0 0 L10 10")
        val rUnderlineTextFallback = rule("丙", textColor = 0xFF010203.toInt(), underlineMode = 3)
        val rUnderlineConfigFallback = rule("丁", textColor = null, underlineColor = null, underlineMode = 4,
            underlineWidth = 1.5f, underlineOffset = 2.5f, underlineSvgPath = "")
        val rFonts = rule("戊", fontPath = "fonts/custom.ttf", fontWeight = 700, isItalic = true,
            fontSizeOffset = 3, letterSpacingBefore = 2f, letterSpacingAfter = -1f,
            lineSpacingTop = 2f, lineSpacingBottom = 4f, borderColor = null, borderWidth = 2f, borderRadius = 6f)
        val rBgManual = rule("己", bgImage = "bg/manual.png", bgImageFit = 1, bgImageScale = 1.5f,
            manualNineSlice = true, npLeft = 0.2f, npRight = 0.3f, npTop = 0.4f, npBottom = 0.5f,
            bgLengthOffsetLeft = -1.5f, bgLengthOffsetRight = 2.5f)
        val rBgAuto = rule("庚", bgImage = "bg/auto.9.png", bgImageFit = 3, bgImageScale = 1f,
            manualNineSlice = false, npLeft = 0.9f, npRight = 0.9f, npTop = 0.9f, npBottom = 0.9f)
        val rBgManual9 = rule("辛", bgImage = "bg/manual9.png", bgImageFit = 3, bgImageScale = 2f,
            manualNineSlice = true, npLeft = 0.25f, npRight = 0.25f, npTop = 0.5f, npBottom = 0.25f)
        val rMisc = rule("壬", textColor = null, bgColor = null, underlineMode = 0, bgImage = "   ",
            fontPath = null, fontWeight = 400, isItalic = false, borderColor = null, borderWidth = 5f,
            borderRadius = 6f, letterSpacingBefore = -1f, letterSpacingAfter = -2f,
            lineSpacingTop = -1f, lineSpacingBottom = -2f)
        val rulesS1 = listOf(
            "basic" to rBasic, "underlineColor" to rUnderlineColor,
            "underlineTextFallback" to rUnderlineTextFallback,
            "underlineConfigFallback" to rUnderlineConfigFallback,
            "fonts" to rFonts, "bgManual" to rBgManual, "bgAuto" to rBgAuto,
            "bgManual9" to rBgManual9, "misc" to rMisc,
        )
        rulesS1.forEach { (name, r) ->
            rec("s1_rule_style", name + "=" + charStyleDump(LegacyReaderStyleRangeMapperHighlight.styleOf(r)))
        }

        // s1b_literal_ranges：rangesForLiteralRange 三段拆分 / 单字 / 空区间
        val rLiteral = rule("甲", textColor = 0xFF010101.toInt(), bgColor = 0xFF020202.toInt(),
            underlineMode = 1, underlineColor = 0xFF030303.toInt(), letterSpacingBefore = 2f,
            letterSpacingAfter = 1f, lineSpacingTop = 1f, lineSpacingBottom = 2f)
        val literalRange = LegacyReaderStyleRangeMapperHighlight.rangesForLiteralRange(
            rLiteral, 2, 5, ReaderStyleTarget.BODY, 7)
        rec("s1b_literal_ranges", "single=" + LegacyReaderStyleRangeMapperHighlight.rangesForLiteralRange(
            rLiteral, 4, 6, ReaderStyleTarget.BODY, 8).size)
        rec("s1b_literal_ranges", "empty=" + LegacyReaderStyleRangeMapperHighlight.rangesForLiteralRange(
            rLiteral, 3, 3, ReaderStyleTarget.BODY, 9).size)
        literalRange.forEachIndexed { i, r -> rec("s1b_literal_ranges", "r$i=" + rangeDump(r)) }

        // s2_map_ranges_compile：targetScope / 重叠优先级 / disabled / 非法正则 / 零长匹配 / compile 逐位解析
        val titleText = "序章 张三"
        val bodyText = "张三：我是李四。他惊了！他从没想过会在这里碰上老同学。"
        val rulesS2 = listOf(
            rule("张", textColor = 0xFF000009.toInt(), enabled = false),
            rule("张三", targetScope = 0, textColor = 0xFF000001.toInt(), bgColor = 0xFF000002.toInt(),
                underlineMode = 1, underlineColor = 0xFF000003.toInt(), letterSpacingBefore = 2f,
                letterSpacingAfter = 1f, lineSpacingTop = 1f, lineSpacingBottom = 2f),
            rule("李四", targetScope = 2, textColor = 0xFF000004.toInt(), bgColor = 0xFF000005.toInt(),
                bgImage = "bg/auto.9.png", bgImageFit = 3, bgImageScale = 1f, manualNineSlice = false),
            rule("序章", targetScope = 1, bgColor = 0xFF000006.toInt(), fontWeight = 700),
            rule("(", targetScope = 0, textColor = 0xFF00000A.toInt()),
            rule("老同学", targetScope = 0, textColor = 0xFF000007.toInt(), underlineMode = 2,
                underlineWidth = 2f),
            rule("同学", targetScope = 0, textColor = 0xFF000008.toInt()),
            rule("z*", targetScope = 2, textColor = 0xFF00000B.toInt()),
        )
        val rangesS2 = LegacyReaderStyleRangeMapperHighlight.mapForRules(titleText, bodyText, rulesS2)
        rec("s2_map_ranges_compile", "ranges=" + rangesS2.size)
        rangesS2.forEachIndexed { i, r -> rec("s2_map_ranges_compile", "r$i=" + rangeDump(r)) }
        val compiledS2 = ReaderCharacterStyleResolver.compile(rangesS2)
        for (pos in 0 until bodyText.length) {
            rec("s2_map_ranges_compile", "b:" + pos + "=" + charStyleDump(compiledS2.resolve(pos, false)))
        }
        for (pos in 0 until titleText.length) {
            rec("s2_map_ranges_compile", "t:" + pos + "=" + charStyleDump(compiledS2.resolve(pos, true)))
        }
        rec("s2_map_ranges_compile", "bEnd=" + charStyleDump(compiledS2.resolve(bodyText.length, false)))
        rec("s2_map_ranges_compile", "tEnd=" + charStyleDump(compiledS2.resolve(titleText.length, true)))

        // s3_merge_text_style：ReaderTextStyle.merge(ReaderCharacterStyle?)（空覆盖 / 部分字段 / 边框成对 / 字号下限）
        val base = ReaderTextStyle(
            colorArgb = 0xFF101010.toInt(), fontSizePx = 20f, fontPath = "base.ttf", fontWeight = 500,
            italic = true, backgroundArgb = 0xFFABABAB.toInt(), borderColorArgb = 0xFFCDCDCD.toInt(),
            borderWidthPx = 2f, borderRadiusPx = 3f,
            underline = ReaderUnderline(mode = 1, colorArgb = 0xFFEEEEEE.toInt(), widthPx = 2f, offsetPx = 3f,
                svgPath = "base"),
            shadow = ReaderTextShadow(colorArgb = 0xFF121212.toInt(), radiusPx = 1f, dxPx = 2f, dyPx = 3f),
            backgroundImage = ReaderTextBackgroundImage("base.png", 0, 1f, 0.1f, 0.1f, 0.1f, 0.1f),
            fontFamily = "serif", linearText = true, strikeThrough = true, nativeUnderline = false,
            matchSpacingBeforePx = 1f, matchSpacingAfterPx = 2f, linePadTopPx = 3f, linePadBottomPx = 4f,
        )
        val cEmpty = ReaderCharacterStyle()
        val cPartial = ReaderCharacterStyle(
            colorArgb = 0xFF000001.toInt(), backgroundArgb = 0xFF000002.toInt(), borderColorArgb = null,
            underline = null, fontPath = null, fontWeight = 700, italic = false, fontSizeOffsetPx = 5f,
            backgroundImage = ReaderTextBackgroundImage("overlay.png", 3, 1f, 0.2f, 0.2f, 0.2f, 0.2f),
            matchSpacingBeforePx = 4f, matchSpacingAfterPx = 0f, linePadTopPx = 0f, linePadBottomPx = 6f,
        )
        val cBorder = ReaderCharacterStyle(
            colorArgb = null, backgroundArgb = null, borderColorArgb = 0xFF000003.toInt(),
            borderWidthPx = 1.5f, borderRadiusPx = 7f,
            underline = ReaderUnderline(mode = 2, colorArgb = 0xFF000004.toInt(), widthPx = 4f, offsetPx = 1f),
            fontPath = "override.ttf", fontSizeOffsetPx = -50f,
        )
        rec("s3_merge_text_style", "null=" + textStyleDump(base.merge(null)))
        rec("s3_merge_text_style", "empty=" + textStyleDump(base.merge(cEmpty)))
        rec("s3_merge_text_style", "partial=" + textStyleDump(base.merge(cPartial)))
        rec("s3_merge_text_style", "border=" + textStyleDump(base.merge(cBorder)))

        // s4_runs_non_empty：规则 → compile → 逐字 merge → ReaderPage → 三个 run 函数非空
        val bodyRuns = "甲乙丙丁戊己庚"
        val rulesS4 = listOf(
            rule("甲乙丙", targetScope = 2, bgImage = "bg/auto.9.png", bgImageFit = 3, bgImageScale = 1f,
                manualNineSlice = false, lineSpacingTop = 1f, lineSpacingBottom = 2f,
                letterSpacingBefore = 1.5f, letterSpacingAfter = 2f, textColor = 0xFF000001.toInt()),
            rule("丁戊", targetScope = 2, bgColor = 0xFF223344.toInt(), borderColor = 0xFF556677.toInt(),
                borderWidth = 1f, borderRadius = 4f, textColor = 0xFF000002.toInt()),
            rule("己庚", targetScope = 2, underlineMode = 1, underlineColor = 0xFF8899AA.toInt(),
                underlineWidth = 1f, underlineOffset = 2f, textColor = 0xFF000003.toInt()),
        )
        val compiledS4 = ReaderCharacterStyleResolver.compile(
            LegacyReaderStyleRangeMapperHighlight.mapForRules("", bodyRuns, rulesS4))
        val baseRuns = ReaderTextStyle(colorArgb = 0xFF111111.toInt(), fontSizePx = 20f)
        val elements = mutableListOf<ReaderElement>()
        var previousImage: ReaderTextBackgroundImage? = null
        for (i in bodyRuns.indices) {
            val style = baseRuns.merge(compiledS4.resolve(i, false))
            val image = style.backgroundImage
            val bounds = ReaderRect(i * 10f, 100f, (i + 1) * 10f, 120f)
            elements += ReaderElement.Text(
                bounds = bounds,
                baselinePx = 116f,
                value = bodyRuns[i].toString(),
                style = style,
                selected = false,
                emphasized = false,
                chapterPosition = i,
                paragraphIndex = 0,
                backgroundFrameTopPx = if (image != null) image.frameTopPx(20f) else 0f,
                backgroundFrameBottomPx = if (image != null) image.frameBottomPx(20f) else 0f,
                backgroundFrameLeftPx = if (image != null) image.frameLeftPx(20f) else 0f,
                backgroundFrameRightPx = if (image != null) image.frameRightPx(20f) else 0f,
                continuesBackgroundRun = image != null && i > 0 && previousImage == image,
            )
            previousImage = image
        }
        val page = ReaderPage(
            id = ReaderPageId(0, 0),
            chapterTitle = "标题",
            text = bodyRuns,
            widthPx = 400,
            heightPx = 800,
            contentTopPx = 80f,
            contentBottomPx = 720f,
            elements = elements,
            revision = 1L,
        )
        val tbg = page.textBackgroundRuns()
        val textElements = elements.filterIsInstance<ReaderElement.Text>()
        val bands = textElements.mergeBackgroundBounds()
        val uls = page.underlineRuns()
        rec("s4_runs_non_empty", "counts=" + tbg.size + "/" + bands.size + "/" + uls.size)
        tbg.forEach { run ->
            rec("s4_runs_non_empty", "tbg=" + rect(run.bounds) + "|" + rect(run.contentBounds) + "|" + imageDump(run.image))
        }
        bands.forEach { band ->
            rec("s4_runs_non_empty", "band=" + c(band.fillColorArgb) + "|" + rect(band.bounds) + "|" +
                c(band.borderColorArgb) + "|" + f(band.borderWidthPx) + "|" + f(band.borderRadiusPx))
        }
        uls.forEach { run ->
            rec("s4_runs_non_empty", "ul=" + rect(run.bounds) + "|" + underlineDump(run.underline))
        }

        // s5_page_underline_config：ReadBookConfig.underline 几何 → ReaderPageUnderline
        data class PageCfg(
            val name: String,
            val underline: Boolean,
            val underlineHeight: Int,
            val underlinePadding: Int,
            val underlineExtend: Boolean,
            val dottedLine: Boolean,
            val dottedBase: Float,
            val dottedRatio: Float,
            val isEInkMode: Boolean,
            val isNightTheme: Boolean,
            val dayColor: Int,
            val nightColor: Int,
            val isImageBook: Boolean,
        )
        val cfgs = listOf(
            PageCfg("c1", true, 1, 10, false, false, 6f, 6f, false, false, 0xFF112233.toInt(), 0xFF445566.toInt(), false),
            PageCfg("c2", true, 3, 11, true, true, 8.5f, 4.5f, false, true, 0xFF112233.toInt(), 0xFF445566.toInt(), false),
            PageCfg("c3", true, 2, 20, false, true, 6f, 6f, true, false, 0xFF112233.toInt(), 0xFF445566.toInt(), false),
            PageCfg("c4", false, 1, 10, false, false, 6f, 6f, false, false, 0xFF112233.toInt(), 0xFF445566.toInt(), false),
            PageCfg("c5", true, 1, 10, false, false, 6f, 6f, false, false, 0xFF112233.toInt(), 0xFF445566.toInt(), true),
            PageCfg("c6", true, 1, 10, false, true, 6f, 6f, false, true, 0xFF112233.toInt(), 0xFFAABBCC.toInt(), false),
        )
        cfgs.forEach { cfg ->
            val color = if (cfg.isNightTheme) cfg.nightColor else cfg.dayColor
            val u = legacyPageUnderlineFromConfig(
                cfg.underline, cfg.underlineHeight, cfg.underlinePadding, cfg.underlineExtend,
                cfg.dottedLine, cfg.dottedBase, cfg.dottedRatio, cfg.isEInkMode, color, cfg.isImageBook)
            val row = if (u == null) "-" else listOf(
                c(u.colorArgb), f(u.widthPx), f(u.offsetPx), b(u.extendToColumn), b(u.dashed),
                f(u.dashOnPx), f(u.dashOffPx),
            ).joinToString("|")
            rec("s5_page_underline_config", cfg.name + "=" + row)
        }

        print(render())
    }

    private fun jsonString(value: String): String {
        val out = StringBuilder()
        for (ch in value) {
            when {
                ch == '"' -> out.append("\\\"")
                ch == '\\' -> out.append("\\\\")
                ch.code < 0x20 || ch.code == 0x7F -> out.append("\\u%04x".format(ch.code))
                else -> out.append(ch)
            }
        }
        return out.toString()
    }

    private fun render(): String {
        val sb = StringBuilder("[")
        var first = true
        for ((name, rows) in scenarios) {
            if (!first) sb.append(',')
            first = false
            sb.append("{\"scenario\":\"").append(jsonString(name)).append("\",\"pages\":[")
            rows.forEachIndexed { i, row ->
                if (i > 0) sb.append(',')
                sb.append("{\"text\":\"").append(jsonString(row)).append("\"}")
            }
            sb.append("]}")
        }
        sb.append(']')
        return sb.toString()
    }
}
