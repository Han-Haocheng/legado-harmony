package io.legado.app.feature.reader.core.layout

import io.legado.app.feature.reader.core.model.ReaderElement
import io.legado.app.feature.reader.core.model.ReaderEmphasisUnderline
import io.legado.app.feature.reader.core.model.ReaderPage
import io.legado.app.feature.reader.core.model.ReaderPageDecoration
import io.legado.app.feature.reader.core.model.ReaderRect
import io.legado.app.feature.reader.core.model.ReaderTextBackgroundImage
import io.legado.app.feature.reader.core.model.ReaderTextShadow
import io.legado.app.feature.reader.core.model.ReaderTextStyle
import io.legado.app.feature.reader.core.model.ReaderUnderline
import io.legado.app.feature.reader.core.style.ReaderCharacterStyle

/**
 * reader-paginator 切片的 golden harness —— 只产证据，不含被测逻辑。
 *
 * 入口是 ReaderPaginator.paginateBlocks(blocks, config): block 全部由本文件手工构造,
 * 宽度全部钉死在构造器里(不读 Paint / StaticLayout / Canvas / 字体 / locale),
 * 因此同一输入跑多少次都逐字节一致。
 *
 * 元素字段集见 cases/reader-paginator/README.md 的「元素字段集」一节: 浮点一律输出 f32
 * 原始位模式(8 位小写十六进制, 前缀 h), 颜色一律 8 位无符号 ARGB 十六进制(前缀 x),
 * 整数十进制, 布尔 0/1, null 输出 "-"; 文本字段里的 \ | ; , 与控制字符按 esc() 转义。
 */
object Main {
    private val scenarios = LinkedHashMap<String, MutableList<String>>()

    private fun rec(scenario: String, row: String) {
        scenarios.getOrPut(scenario) { mutableListOf() }.add(row)
    }

    private fun pad8(value: String): String = if (value.length >= 8) value else "0".repeat(8 - value.length) + value

    private fun pad4(value: Int): String {
        val digits = "0123456789abcdef"
        return "" + digits[(value shr 12) and 0xF] + digits[(value shr 8) and 0xF] +
            digits[(value shr 4) and 0xF] + digits[value and 0xF]
    }

    /** f32 原始位模式: 8 位小写十六进制。 */
    private fun f(value: Float): String = "h" + pad8(Integer.toHexString(java.lang.Float.floatToRawIntBits(value)))

    private fun n(value: Int): String = value.toString()

    private fun nl(value: Long): String = value.toString()

    private fun b(value: Boolean): String = if (value) "1" else "0"

    private fun c(value: Int?): String = if (value == null) "-" else "x" + pad8(Integer.toHexString(value))

    /** 与 src/store.ts 的 esc() 逐字一致。 */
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
                ch.code < 0x20 || ch.code == 0x7F -> out.append("\\u").append(pad4(ch.code))
                else -> out.append(ch)
            }
        }
        return out.toString()
    }

    private fun rect(r: ReaderRect): String = f(r.left) + "," + f(r.top) + "," + f(r.right) + "," + f(r.bottom)

    private fun underline(u: ReaderUnderline?): String =
        if (u == null) "-" else listOf(
            n(u.mode), c(u.colorArgb), f(u.widthPx), f(u.offsetPx), esc(u.svgPath),
            f(u.dashOnPx), f(u.dashOffPx), f(u.waveAmplitudePx), f(u.waveLengthPx), f(u.doubleLineGapPx),
        ).joinToString(",")

    private fun shadow(s: ReaderTextShadow?): String =
        if (s == null) "-" else listOf(c(s.colorArgb), f(s.radiusPx), f(s.dxPx), f(s.dyPx)).joinToString(",")

    private fun background(g: ReaderTextBackgroundImage?): String =
        if (g == null) "-" else listOf(
            esc(g.source), n(g.fit), f(g.scale), f(g.ninePatchLeft), f(g.ninePatchRight),
            f(g.ninePatchTop), f(g.ninePatchBottom), f(g.lengthOffsetLeftPx), f(g.lengthOffsetRightPx),
            f(g.contentInsetLeftPx), f(g.contentInsetRightPx), f(g.contentInsetTopPx),
            f(g.contentInsetBottomPx), f(g.contentBandHeightPx),
        ).joinToString(",")

    private fun style(s: ReaderTextStyle): String = listOf(
        c(s.colorArgb), f(s.fontSizePx), esc(s.fontPath), n(s.fontWeight), b(s.italic),
        c(s.backgroundArgb), c(s.borderColorArgb), f(s.borderWidthPx), f(s.borderRadiusPx),
        underline(s.underline), shadow(s.shadow), background(s.backgroundImage),
        esc(s.fontFamily), b(s.linearText), b(s.strikeThrough), b(s.nativeUnderline),
        f(s.matchSpacingBeforePx), f(s.matchSpacingAfterPx), f(s.linePadTopPx), f(s.linePadBottomPx),
    ).joinToString(";")

    private fun runStyle(u: ReaderEmphasisUnderline?): String =
        if (u == null) "-" else listOf(c(u.colorArgb), f(u.widthPx), f(u.bottomOffsetPx)).joinToString(",")

    private fun emitElement(element: ReaderElement): String = when (element) {
        is ReaderElement.Text -> listOf(
            "T", rect(element.bounds), f(element.baselinePx), esc(element.value), style(element.style),
            b(element.selected), b(element.emphasized), b(element.readAloud), b(element.searchResult),
            runStyle(element.emphasisUnderline), esc(element.link ?: "-"),
            esc(element.markingId ?: "-"), n(element.chapterPosition), n(element.paragraphIndex),
            f(element.backgroundFrameTopPx), f(element.backgroundFrameBottomPx),
            f(element.backgroundFrameLeftPx), f(element.backgroundFrameRightPx),
            b(element.continuesBackgroundRun),
        ).joinToString("|")

        is ReaderElement.Image -> listOf(
            "I", rect(element.bounds), esc(element.source), esc(element.action ?: "-"),
            n(element.chapterPosition), b(element.inline), rect(element.touchBounds),
        ).joinToString("|")

        is ReaderElement.RoleCast -> listOf(
            "C", rect(element.bounds), esc(element.name), esc(element.voicePoolLabel),
            esc(element.avatarUri), b(element.assigned), b(element.voiceEffectMark),
            n(element.quoteOrdinal), esc(element.characterId), n(element.chapterPosition),
        ).joinToString("|")

        is ReaderElement.BgmScene -> listOf(
            "B", rect(element.bounds), n(element.paragraphIndex), esc(element.poolName),
            esc(element.trackName), n(element.chapterPosition),
        ).joinToString("|")

        is ReaderElement.Spacer -> listOf(
            "S", rect(element.bounds), n(element.chapterPosition), n(element.paragraphIndex),
            n(element.semanticLength),
        ).joinToString("|")

        is ReaderElement.ParagraphMarker -> listOf(
            "M", rect(element.bounds), c(element.colorArgb), f(element.strokeWidthPx),
            b(element.circular), esc(element.label ?: "-"), f(element.textSizePx),
        ).joinToString("|")

        is ReaderElement.Rule -> listOf(
            "U", rect(element.bounds), c(element.colorArgb), f(element.widthPx), b(element.dashed),
            f(element.dashOnPx), f(element.dashOffPx), b(element.overlayStyledUnderline),
        ).joinToString("|")

        is ReaderElement.Review -> listOf(
            "E", rect(element.bounds), n(element.count), n(element.paragraphIndex),
            f(element.baselinePx), f(element.textSizePx),
        ).joinToString("|")

        is ReaderElement.Action -> listOf("A", rect(element.bounds), esc(element.key)).joinToString("|")
    }

    private fun emitPage(scenario: String, page: ReaderPage) {
        rec(
            scenario,
            listOf(
                "P", n(page.id.chapterIndex), n(page.id.pageIndex), n(page.widthPx), n(page.heightPx),
                f(page.contentTopPx), f(page.contentBottomPx), f(page.contentLeftPx), f(page.contentRightPx),
                f(page.scrollExtentPx), nl(page.revision), nl(page.layoutRevision),
                esc(page.chapterTitle), esc(page.text), n(page.elements.size),
            ).joinToString("|"),
        )
        for (element in page.elements) rec(scenario, emitElement(element))
    }

    private fun run(scenario: String, blocks: List<ReaderMeasuredBlock>, config: ReaderPaginationConfig) {
        val pages = ReaderPaginator.paginateBlocks(blocks, config)
        for (page in pages) emitPage(scenario, page)
    }

    private fun textStyle(
        colorArgb: Int,
        fontSizePx: Float,
        weight: Int = 400,
        italic: Boolean = false,
        backgroundArgb: Int? = null,
        underline: ReaderUnderline? = null,
        shadow: ReaderTextShadow? = null,
        backgroundImage: ReaderTextBackgroundImage? = null,
        matchSpacingBeforePx: Float = 0f,
        matchSpacingAfterPx: Float = 0f,
        linePadTopPx: Float = 0f,
        linePadBottomPx: Float = 0f,
        strikeThrough: Boolean = false,
        nativeUnderline: Boolean = false,
    ): ReaderTextStyle = ReaderTextStyle(
        colorArgb = colorArgb,
        fontSizePx = fontSizePx,
        fontWeight = weight,
        italic = italic,
        backgroundArgb = backgroundArgb,
        underline = underline,
        shadow = shadow,
        backgroundImage = backgroundImage,
        matchSpacingBeforePx = matchSpacingBeforePx,
        matchSpacingAfterPx = matchSpacingAfterPx,
        linePadTopPx = linePadTopPx,
        linePadBottomPx = linePadBottomPx,
        strikeThrough = strikeThrough,
        nativeUnderline = nativeUnderline,
    )

    private val baseStyle = textStyle(0xff333333.toInt(), 100f)

    private fun glyph(
        value: String,
        widthPx: Float,
        chapterPosition: Int,
        style: ReaderTextStyle = baseStyle,
        link: String? = null,
        markingId: String? = null,
        lineHeightPx: Float? = null,
        baselineOffsetPx: Float? = null,
        baselineShiftPx: Float = 0f,
    ): ReaderMeasuredInlineItem = ReaderMeasuredInlineItem.Text(
        value = value,
        widthPx = widthPx,
        style = style,
        chapterPosition = chapterPosition,
        link = link,
        markingId = markingId,
        lineHeightPx = lineHeightPx,
        baselineOffsetPx = baselineOffsetPx,
        baselineShiftPx = baselineShiftPx,
    )

    /** 一段 CJK 文本切成逐字 cluster(宽 100), chapterPosition 连续递增。 */
    private fun cjkParagraph(
        text: String,
        startPosition: Int,
        style: ReaderTextStyle = baseStyle,
        charStyleAt: ((Int) -> ReaderTextStyle)? = null,
        linkAt: ((Int) -> String?)? = null,
        markingIdAt: ((Int) -> String?)? = null,
    ): List<ReaderMeasuredInlineItem> {
        val items = mutableListOf<ReaderMeasuredInlineItem>()
        text.forEachIndexed { index, ch ->
            items += glyph(
                value = ch.toString(),
                widthPx = 100f,
                chapterPosition = startPosition + index,
                style = charStyleAt?.invoke(index) ?: style,
                link = linkAt?.invoke(index),
                markingId = markingIdAt?.invoke(index),
            )
        }
        return items
    }

    /** 拉丁文本: 字母 50、空格 30。 */
    private fun latinParagraph(
        text: String,
        startPosition: Int,
        style: ReaderTextStyle = baseStyle,
    ): List<ReaderMeasuredInlineItem> {
        val items = mutableListOf<ReaderMeasuredInlineItem>()
        text.forEachIndexed { index, ch ->
            items += glyph(ch.toString(), if (ch == ' ') 30f else 50f, startPosition + index, style)
        }
        return items
    }

    private fun inline(
        items: List<ReaderMeasuredInlineItem>,
        indentCharacters: Int = 0,
        alignment: ReaderTextAlignment = ReaderTextAlignment.START,
        lineHeightPx: Float = 120f,
        baselineOffsetPx: Float = 96f,
        baseTextSizePx: Float = 100f,
        emphasized: Boolean = false,
        titleSpacingScale: Float = 1f,
        lineSpacingMultiplier: Float = 1f,
        letterSpacingPx: Float? = null,
        indentWidthPx: Float? = null,
        restLineIndentWidthPx: Float = 0f,
        leadingIndentItems: Int = 0,
        decorations: List<ReaderParagraphDecoration> = emptyList(),
        justifyAtWordBoundaries: Boolean = false,
    ): ReaderMeasuredBlock = ReaderMeasuredBlock.InlineParagraph(
        items = items,
        indentCharacters = indentCharacters,
        alignment = alignment,
        lineHeightPx = lineHeightPx,
        baselineOffsetPx = baselineOffsetPx,
        baseTextSizePx = baseTextSizePx,
        emphasized = emphasized,
        titleSpacingScale = titleSpacingScale,
        lineSpacingMultiplier = lineSpacingMultiplier,
        letterSpacingPx = letterSpacingPx,
        indentWidthPx = indentWidthPx,
        restLineIndentWidthPx = restLineIndentWidthPx,
        leadingIndentItems = leadingIndentItems,
        decorations = decorations,
        justifyAtWordBoundaries = justifyAtWordBoundaries,
    )

    private fun baseConfig(
        chapterIndex: Int = 0,
        chapterTitle: String = "第一章 起始",
    ): ReaderPaginationConfig = ReaderPaginationConfig(
        chapterIndex = chapterIndex,
        chapterTitle = chapterTitle,
        viewportWidthPx = 800,
        viewportHeightPx = 1200,
        paddingLeftPx = 20f,
        paddingTopPx = 40f,
        paddingRightPx = 20f,
        paddingBottomPx = 40f,
        lineHeightPx = 120f,
        baselineOffsetPx = 96f,
        paragraphSpacingPx = 20f,
    )

    @JvmStatic
    fun main(args: Array<String>) {
        // s01 单页纯文本: 一页装得下, 覆盖最基础的游标推进与元素落位
        run(
            "s01_single_page",
            listOf(inline(cjkParagraph("中文断行核心", 0), indentCharacters = 2)),
            baseConfig(),
        )

        // s02 多页分页: 90 字 / 每行 7 字 -> 共 13 行, 切成 2 页, 覆盖换页与 contentBottom 递减
        val longText = "阅读器分页核心是产品的心脏它决定一页能放多少字与每行的基线位置".repeat(3).take(90)
        run(
            "s02_multi_page",
            listOf(inline(cjkParagraph(longText, 0))),
            baseConfig(),
        )

        // s03 两端对齐: 拉丁词 + 空格, justifyAtWordBoundaries 让空格摊掉剩余宽度
        run(
            "s03_justify_words",
            listOf(
                inline(
                    latinParagraph("the quick brown fox jumps over the lazy dog", 0),
                    alignment = ReaderTextAlignment.JUSTIFY,
                    justifyAtWordBoundaries = true,
                ),
            ),
            baseConfig(),
        )

        // s04 标题段: 标题顶部/底部/段间三种间距 + 标题段与正文段的行推进
        run(
            "s04_title_segments",
            listOf(
                inline(cjkParagraph("卷一", 0), emphasized = true),
                inline(cjkParagraph("楔子", 2), emphasized = true, titleSpacingScale = 2f),
                inline(cjkParagraph("正文从这里开始，标题底部间距已经加过。", 4)),
            ),
            baseConfig().copy(
                titleTopSpacingPx = 30f,
                titleBottomSpacingPx = 25f,
                titleSegmentSpacingPx = 10f,
            ),
        )

        // s05 独立图: 三种 scaleMode + pageBreakBefore / pageBreakAfter 的单图路径
        run(
            "s05_images",
            listOf(
                ReaderMeasuredBlock.Image(
                    source = "cover.png",
                    intrinsicWidthPx = 400f,
                    intrinsicHeightPx = 300f,
                    chapterPosition = 0,
                    horizontalAlignment = ReaderTextAlignment.START,
                    scaleMode = ReaderImageScaleMode.CONTAIN_NO_UPSCALE,
                ),
                ReaderMeasuredBlock.Image(
                    source = "wide.png",
                    intrinsicWidthPx = 400f,
                    intrinsicHeightPx = 300f,
                    chapterPosition = 1,
                    horizontalAlignment = ReaderTextAlignment.END,
                    scaleMode = ReaderImageScaleMode.FIT_WIDTH,
                ),
                ReaderMeasuredBlock.Image(
                    source = "page.png",
                    intrinsicWidthPx = 400f,
                    intrinsicHeightPx = 300f,
                    chapterPosition = 2,
                    scaleMode = ReaderImageScaleMode.FIT_PAGE,
                    pageBreakBefore = true,
                    pageBreakAfter = true,
                ),
                ReaderMeasuredBlock.Image(
                    source = "tail.png",
                    intrinsicWidthPx = 900f,
                    intrinsicHeightPx = 1200f,
                    chapterPosition = 3,
                    scaleMode = ReaderImageScaleMode.FIT_PAGE,
                ),
            ),
            baseConfig().copy(chapterIndex = 2, chapterTitle = "第二章 图版"),
        )

        // s06 行内项: 行内图 / 角色胶囊 / 配乐胶囊各自撑行高, 胶囊按 profiles 补档案
        run(
            "s06_inline_items",
            listOf(
                inline(
                    listOf(
                        glyph("“", 100f, 0),
                        ReaderMeasuredInlineItem.RoleCast(
                            widthPx = 240f,
                            heightPx = 64f,
                            chapterPosition = 1,
                            raw = "<<林夕>>",
                            name = "林夕",
                            voicePoolLabel = "默认",
                            quoteOrdinal = 1,
                            voiceEffectMark = true,
                        ),
                        ReaderMeasuredInlineItem.BgmScene(
                            widthPx = 180f,
                            heightPx = 52f,
                            chapterPosition = 2,
                            paragraphIndex = 0,
                            poolName = "雨夜",
                            trackName = "钢琴",
                        ),
                        glyph("走吧", 200f, 3),
                        ReaderMeasuredInlineItem.Image(
                            source = "inline.png",
                            widthPx = 120f,
                            heightPx = 90f,
                            chapterPosition = 4,
                            action = "open",
                        ),
                        glyph("”", 100f, 5),
                    ),
                ),
            ),
            baseConfig().copy(
                chapterIndex = 1,
                chapterTitle = "第一章 对话",
                castOptions = ReaderCastOptions(
                    enabled = true,
                    profiles = mapOf(
                        "林夕" to ReaderCastProfile(characterId = "cast-1", avatarUri = "avatar/linxi.png"),
                    ),
                ),
            ),
        )

        // s07 空行 / 分隔线 / 段首装饰: QUOTE 竖线、BULLET 圆点与带 label 的圆点
        run(
            "s07_blank_rule_decoration",
            listOf(
                inline(
                    cjkParagraph("引用段落。", 0),
                    decorations = listOf(
                        ReaderParagraphDecoration(
                            kind = ReaderParagraphDecorationKind.QUOTE,
                            colorArgb = 0xff0088ff.toInt(),
                            sizePx = 8f,
                            leadingOffsetPx = 4f,
                        ),
                        ReaderParagraphDecoration(
                            kind = ReaderParagraphDecorationKind.BULLET,
                            colorArgb = null,
                            sizePx = 6f,
                            leadingOffsetPx = 10f,
                        ),
                    ),
                ),
                ReaderMeasuredBlock.BlankLine(
                    chapterPosition = 6,
                    lineHeightPx = 120f,
                    lineSpacingMultiplier = 1.25f,
                ),
                ReaderMeasuredBlock.Rule(
                    colorArgb = 0xff888888.toInt(),
                    widthPx = 2f,
                    verticalPaddingPx = 8f,
                    chapterPosition = 7,
                ),
                inline(
                    cjkParagraph("列表段落。", 8),
                    decorations = listOf(
                        ReaderParagraphDecoration(
                            kind = ReaderParagraphDecorationKind.BULLET,
                            colorArgb = 0xffcc0000.toInt(),
                            sizePx = 6f,
                            leadingOffsetPx = 10f,
                            label = "•",
                        ),
                    ),
                ),
                ReaderMeasuredBlock.Rule(
                    colorArgb = 0xff444444.toInt(),
                    widthPx = 1f,
                    verticalPaddingPx = 4f,
                    dashed = true,
                ),
            ),
            baseConfig().copy(chapterIndex = 3, chapterTitle = "第三章 装饰"),
        )

        // s08 双栏 + 页下划线: columnCount=2 的 stride/内容宽、PageBreak 推栏、下划线延伸整栏
        run(
            "s08_two_columns",
            listOf(
                inline(cjkParagraph("左栏第一段。", 0)),
                ReaderMeasuredBlock.PageBreak,
                inline(cjkParagraph("右栏第一段。", 6)),
                ReaderMeasuredBlock.PageBreak,
                inline(cjkParagraph("第二页左栏。", 12)),
            ),
            baseConfig().copy(
                chapterIndex = 4,
                chapterTitle = "第四章 双栏",
                columnCount = 2,
                pageUnderline = ReaderPageUnderline(
                    colorArgb = 0xff2266aa.toInt(),
                    widthPx = 2f,
                    offsetPx = 4f,
                    extendToColumn = true,
                    dashed = false,
                ),
            ),
        )

        // s09 连续滚动: 页高改为排版游标、章末页加 chapterEndPadding、底部对齐把行摊开
        run(
            "s09_continuous_scroll",
            listOf(
                inline(cjkParagraph("连续滚动第一段，行数偏多好让底部对齐有剩余空间。", 0)),
                inline(cjkParagraph("第二段继续推进游标，段落间距计入页高。", 24)),
            ),
            baseConfig().copy(
                chapterIndex = 5,
                chapterTitle = "第五章 滚动",
                continuousScroll = true,
                textBottomJustify = true,
                chapterEndPaddingPx = 52f,
                paragraphSpacingPx = 24f,
            ),
        )

        // s10 逐字富文本: 命中字距/命中行距/九宫格背景/下划线/阴影/链接/删除线
        run(
            "s10_rich_style",
            listOf(
                inline(
                    cjkParagraph(
                        "命中字距与行距都要进 golden。",
                        0,
                        charStyleAt = { index ->
                            when (index) {
                                0 -> textStyle(
                                    0xffaa0000.toInt(), 100f,
                                    matchSpacingBeforePx = 6f,
                                    matchSpacingAfterPx = 4f,
                                    linePadTopPx = 8f,
                                    linePadBottomPx = 12f,
                                )

                                3 -> textStyle(
                                    0xffaa0000.toInt(), 100f,
                                    backgroundArgb = 0x2200ff00,
                                    underline = ReaderUnderline(
                                        mode = 1,
                                        colorArgb = 0xff00aa00.toInt(),
                                        widthPx = 2f,
                                        offsetPx = 3f,
                                        dashOnPx = 9f,
                                        dashOffPx = 4f,
                                    ),
                                )

                                5 -> textStyle(
                                    0xff0000aa.toInt(), 80f,
                                    shadow = ReaderTextShadow(
                                        colorArgb = 0x44000000,
                                        radiusPx = 2f,
                                        dxPx = 1f,
                                        dyPx = 1f,
                                    ),
                                    strikeThrough = true,
                                    nativeUnderline = true,
                                )

                                7 -> textStyle(
                                    0xff005577.toInt(), 100f,
                                    backgroundImage = ReaderTextBackgroundImage(
                                        source = "bubble.9.png",
                                        fit = 3,
                                        scale = 1f,
                                        ninePatchLeft = 0.2f,
                                        ninePatchRight = 0.2f,
                                        ninePatchTop = 0.25f,
                                        ninePatchBottom = 0.25f,
                                        contentInsetLeftPx = 6f,
                                        contentInsetRightPx = 6f,
                                        contentInsetTopPx = 10f,
                                        contentInsetBottomPx = 10f,
                                        contentBandHeightPx = 40f,
                                    ),
                                )

                                else -> baseStyle
                            }
                        },
                        linkAt = { index -> if (index == 7) "note:1" else null },
                        markingIdAt = { index -> if (index == 7) "mark-1" else null },
                    ),
                ),
            ),
            baseConfig().copy(
                chapterIndex = 6,
                chapterTitle = "第六章 富文本",
                emphasisUnderlineStyle = ReaderEmphasisUnderline(0xff00cc00.toInt(), 2f, 3f),
                decoration = ReaderPageDecoration(),
            ),
        )

        // s11 竖排居中标题页: 整页只有标题时按字形占位整体下移
        run(
            "s11_title_page_center",
            listOf(
                inline(cjkParagraph("卷名", 0), emphasized = true, alignment = ReaderTextAlignment.CENTER),
            ),
            baseConfig().copy(
                chapterIndex = 7,
                chapterTitle = "卷名",
                titlePageCenterVertical = true,
            ),
        )

        println(render())
    }

    /** JSON 字符串转义(网关层, 与字段内的 esc() 无关)。 */
    private fun jsonString(value: String): String {
        val out = StringBuilder()
        for (ch in value) {
            when {
                ch == '"' -> out.append("\\\"")
                ch == '\\' -> out.append("\\\\")
                ch.code < 0x20 || ch.code == 0x7F -> out.append("\\u").append(pad4(ch.code))
                else -> out.append(ch)
            }
        }
        return out.toString()
    }

    private fun render(): String {
        val out = StringBuilder()
        out.append("[")
        scenarios.entries.forEachIndexed { scenarioIndex, entry ->
            if (scenarioIndex > 0) out.append(",")
            out.append("{\"scenario\":\"").append(jsonString(entry.key)).append("\",\"pages\":[")
            entry.value.forEachIndexed { rowIndex, row ->
                if (rowIndex > 0) out.append(",")
                out.append("{\"text\":\"").append(jsonString(row)).append("\"}")
            }
            out.append("]}")
        }
        out.append("]")
        return out.toString()
    }
}
