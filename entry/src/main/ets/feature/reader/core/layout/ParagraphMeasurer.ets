// 测量唯一入口（issue #366 W1；父卡 #360 目标架构 §6-2；上游对应 ReaderChapterBlockMeasurer.kt 的测量适配层）。
//
// 单一真值：UIContext.getMeasureUtils().getParagraphs(styledString, { constraintWidth })
//   → 离屏 Paragraph → 行盒（getLineMetrics）+ 整段读数（getHeight / getLongestLine）+ 行内图片占位。
// 回填：既有 ReaderMeasuredInlineItem / ReaderMeasuredBlock 结构，逐字宽度契约原样保留
//   （TextLayoutService 的逐字 measureText 值逐项搬来，分页器与 core/model/** 一行不动）。
//
// 线程：必须在 UI 线程调用 —— taskpool 把 UIContext 传进子线程会退化成普通对象（#361 W0 实测
//   TypeError: getMeasureUtils is not callable）；本层不做线程断言，由调用方（ReaderView，UI 线程）保证。
// 失效：同一 StyledString 实例在字号档位变化后重新 getParagraphs 会自动得到新读数（W0 实测
//   cachedGp == freshGp），本层不主动失效。
// 诚实口径：本层没有 golden（既有整页 oracle 只覆盖分页装箱算法，不覆盖测量适配层）；
//   lines / runs / images 在 W1 只产出不消费 —— 消费在 W2（段落高度对拍）/ W4（run rect 位置类功能）。

import { LengthMetrics, UIContext } from '@kit.ArkUI';
import { Logger } from '../../../../utils/AppLog';
import { ReaderTextStyle } from '../model/ReaderPage';
import type { ReaderCharacterStyle, ReaderCompiledStyleRanges } from '../style/ReaderCharacterStyle';
import { ReaderHighlightStyleMapper } from '../style/ReaderHighlightStyleMapper';
import { ReaderParagraphStyle, ReaderParagraphStyleFactory } from '../style/ReaderParagraphStyleFactory';
import { ReaderInlineImagePlaceholder } from './ParagraphDecoration';
import {
  ReaderMeasuredBlock,
  ReaderMeasuredBlockBlankLine,
  ReaderMeasuredBlockInlineParagraph,
  ReaderMeasuredInlineItemText,
  ReaderTextAlignmentValue
} from './ReaderPaginator';

/** 行内图片占位字符：对象替换字符 + 上游 ReaderInlineImagePlaceholder 两枚占位字。 */
const OBJECT_REPLACEMENT_CHAR: string = '\uFFFC';

/** ReaderParagraphLineBox 的构造参数。 */
export interface ReaderParagraphLineBoxOptions {
  lineIndex: number;
  startIndex: number;
  endIndex: number;
  widthPx: number;
  heightPx: number;
  baselinePx: number;
  ascentPx: number;
  descentPx: number;
}

/** 一个行盒（Paragraph.getLineMetrics() 的行级读数，px）。 */
export class ReaderParagraphLineBox {
  readonly lineIndex: number;
  readonly startIndex: number;
  readonly endIndex: number;
  readonly widthPx: number;
  readonly heightPx: number;
  readonly baselinePx: number;
  readonly ascentPx: number;
  readonly descentPx: number;

  constructor(options: ReaderParagraphLineBoxOptions) {
    this.lineIndex = options.lineIndex;
    this.startIndex = options.startIndex;
    this.endIndex = options.endIndex;
    this.widthPx = options.widthPx;
    this.heightPx = options.heightPx;
    this.baselinePx = options.baselinePx;
    this.ascentPx = options.ascentPx;
    this.descentPx = options.descentPx;
  }
}

/** ReaderParagraphRun 的构造参数。 */
export interface ReaderParagraphRunOptions {
  startIndex: number;
  endIndex: number;
  widthPx: number;
  heightPx: number;
  baselinePx: number;
}

/**
 * 一个样式 run：连续、同一份样式的文本范围。
 * W1 的段落只有一份样式（FONT / LETTER_SPACING / LINE_HEIGHT / PARAGRAPH_STYLE 全段同一），
 * 故 run 面就是「整段一个 run」，几何取该段的整段读数；逐 run rect（getRectsForRange）留 W4 接。
 */
export class ReaderParagraphRun {
  readonly startIndex: number;
  readonly endIndex: number;
  readonly widthPx: number;
  readonly heightPx: number;
  readonly baselinePx: number;

  constructor(options: ReaderParagraphRunOptions) {
    this.startIndex = options.startIndex;
    this.endIndex = options.endIndex;
    this.widthPx = options.widthPx;
    this.heightPx = options.heightPx;
    this.baselinePx = options.baselinePx;
  }
}

/** ReaderParagraphImageSpan 的构造参数。 */
export interface ReaderParagraphImageSpanOptions {
  startIndex: number;
  length: number;
  placeholderChar: string;
}

/** 段落内的行内图片占位（正文链目前把图片当独立块，产品路径恒为空；上游同族见 ReaderInlineImagePlaceholder）。 */
export class ReaderParagraphImageSpan {
  readonly startIndex: number;
  readonly length: number;
  readonly placeholderChar: string;

  constructor(options: ReaderParagraphImageSpanOptions) {
    this.startIndex = options.startIndex;
    this.length = options.length;
    this.placeholderChar = options.placeholderChar;
  }
}

/** ReaderParagraphMeasurement 的构造参数。 */
export interface ReaderParagraphMeasurementOptions {
  text: string;
  measured: boolean;
  lineCount: number;
  heightPx: number;
  longestLinePx: number;
  lines: ReaderParagraphLineBox[];
  runs: ReaderParagraphRun[];
  images: ReaderParagraphImageSpan[];
}

/**
 * 一段文本的测量读数：Paragraph 的对外导出面。
 * SDK 的 Paragraph 句柄不外传（跨模块只传读数），W2 要 getHeight 对拍时读这里的 heightPx。
 */
export class ReaderParagraphMeasurement {
  readonly text: string;
  /** 是否真的测到（false = 空串 / 约束宽 <= 0 / getParagraphs 抛错，读数全部为 0 与空数组）。 */
  readonly measured: boolean;
  /** 行数；未测得为 -1。 */
  readonly lineCount: number;
  readonly heightPx: number;
  readonly longestLinePx: number;
  readonly lines: ReaderParagraphLineBox[];
  readonly runs: ReaderParagraphRun[];
  readonly images: ReaderParagraphImageSpan[];

  constructor(options: ReaderParagraphMeasurementOptions) {
    this.text = options.text;
    this.measured = options.measured;
    this.lineCount = options.lineCount;
    this.heightPx = options.heightPx;
    this.longestLinePx = options.longestLinePx;
    this.lines = options.lines;
    this.runs = options.runs;
    this.images = options.images;
  }
}

/** ReaderMeasuredText 的构造参数。 */
export interface ReaderMeasuredTextOptions {
  blocks: ReaderMeasuredBlock[];
  paragraphs: ReaderParagraphMeasurement[];
}

/** 一次正文测量（buildTextBlocks）的产出：回填好的 block + 每段一份读数。 */
export class ReaderMeasuredText {
  readonly blocks: ReaderMeasuredBlock[];
  readonly paragraphs: ReaderParagraphMeasurement[];

  constructor(options: ReaderMeasuredTextOptions) {
    this.blocks = options.blocks;
    this.paragraphs = options.paragraphs;
  }
}

/** 段落测量唯一入口：StyledString → 离屏 Paragraph → 行盒 / run / 行内图片读数。 */
export class ParagraphMeasurer {
  /** 逐字宽度缓存上限，防止长书把内存吃满（沿用 TextLayoutService 的 4096）。 */
  private static readonly CACHE_LIMIT: number = 4096;
  private static charWidthCache: Map<string, number> = new Map<string, number>();

  /**
   * 段落测量（UI 线程）。失败只降级（measured = false）不抛：测量层故障不该让整屏空白。
   * @param constraintWidthPx 内容区约束宽（px，整数化后由调用方给出；本层不再取整）
   */
  static measureParagraph(
    ui: UIContext,
    text: string,
    style: ReaderParagraphStyle,
    constraintWidthPx: number
  ): ReaderParagraphMeasurement {
    const images: ReaderParagraphImageSpan[] = ParagraphMeasurer.imageSpansOf(text);
    if (text.length === 0 || constraintWidthPx <= 0) {
      return ParagraphMeasurer.notMeasured(text, images);
    }
    try {
      const paragraphs = ui.getMeasureUtils().getParagraphs(
        ReaderParagraphStyleFactory.styledString(text, style),
        { constraintWidth: LengthMetrics.px(constraintWidthPx) }
      );
      if (paragraphs.length === 0) {
        Logger.warn('getParagraphs empty len=' + text.length.toString());
        return ParagraphMeasurer.notMeasured(text, images);
      }
      const handle = paragraphs[0];
      const lineCount: number = handle.getLineCount();
      const heightPx: number = handle.getHeight();
      const longestLinePx: number = handle.getLongestLine();
      const lines: ReaderParagraphLineBox[] = [];
      let baselinePx: number = 0;
      try {
        const metrics = handle.getLineMetrics();
        for (let i = 0; i < metrics.length; i++) {
          const metric = metrics[i];
          if (i === 0) {
            baselinePx = metric.baseline;
          }
          lines.push(new ReaderParagraphLineBox({
            lineIndex: i,
            startIndex: metric.startIndex,
            endIndex: metric.endIndex,
            widthPx: metric.width,
            heightPx: metric.height,
            baselinePx: metric.baseline,
            ascentPx: metric.ascent,
            descentPx: metric.descent
          }));
        }
      } catch (err) {
        // 行盒不可得（SDK/beta 差异）：保留 lineCount 与整段读数，lines 为空
        Logger.warn('getLineMetrics failed: ' + (err as Error).message);
      }
      const runs: ReaderParagraphRun[] = [];
      runs.push(new ReaderParagraphRun({
        startIndex: 0,
        endIndex: text.length,
        widthPx: longestLinePx,
        heightPx: heightPx,
        baselinePx: baselinePx
      }));
      return new ReaderParagraphMeasurement({
        text: text,
        measured: true,
        lineCount: lineCount,
        heightPx: heightPx,
        longestLinePx: longestLinePx,
        lines: lines,
        runs: runs,
        images: images
      });
    } catch (err) {
      Logger.warn('paragraph measure failed: ' + (err as Error).message);
      return ParagraphMeasurer.notMeasured(text, images);
    }
  }

  /**
   * 正文块（一段纯文本，可含 '\n'）：逐段测量 + 回填既有 item / block。
   * 空行沿用旧口径产出 BlankLine（不占段落读数）。
   */
  static buildTextBlocks(
    ui: UIContext,
    text: string,
    style: ReaderParagraphStyle,
    alignment: ReaderTextAlignmentValue,
    constraintWidthPx: number,
    compiledStyleRanges: ReaderCompiledStyleRanges | null = null,
    basePosition: number = 0,
    isTitle: boolean = false
  ): ReaderMeasuredText {
    const blocks: ReaderMeasuredBlock[] = [];
    const paragraphs: ReaderParagraphMeasurement[] = [];
    const lines: string[] = text.split('\n');
    let position: number = basePosition;
    for (let i = 0; i < lines.length; i++) {
      const line: string = lines[i];
      if (line.length === 0) {
        blocks.push(new ReaderMeasuredBlockBlankLine({
          chapterPosition: position,
          lineHeightPx: style.lineHeightPx,
          lineSpacingMultiplier: 1
        }));
        position += 1;
        continue;
      }
      paragraphs.push(ParagraphMeasurer.measureParagraph(ui, line, style, constraintWidthPx));
      blocks.push(ParagraphMeasurer.buildInlineParagraph(
        ui, line, style, alignment, position, false, compiledStyleRanges, isTitle));
      position += line.length + 1;
    }
    return new ReaderMeasuredText({ blocks: blocks, paragraphs: paragraphs });
  }

  /**
   * 页 0 章节标题块（A2 / #142）：与渲染侧同源参数（titleSize fp、同字重、同对齐）测成
   * emphasized InlineParagraph；标题跨行时语义坐标连续（不补换行位，旧口径不变）。
   */
  static buildTitleBlock(
    ui: UIContext,
    title: string,
    style: ReaderParagraphStyle,
    alignment: ReaderTextAlignmentValue,
    constraintWidthPx: number,
    compiledStyleRanges: ReaderCompiledStyleRanges | null = null,
    basePosition: number = 0
  ): ReaderMeasuredBlock {
    void constraintWidthPx;
    const lines: string[] = title.split('\n');
    const items: ReaderMeasuredInlineItemText[] = [];
    const textStyle: ReaderTextStyle = new ReaderTextStyle({ colorArgb: style.colorArgb, fontSizePx: style.fontSizePx });
    let position: number = basePosition;
    let cachedRangeStyle: ReaderCharacterStyle | null = null;
    let cachedStyle: ReaderTextStyle = textStyle;
    let hasCachedStyle: boolean = false;
    for (let i = 0; i < lines.length; i++) {
      const line: string = lines[i];
      for (let j = 0; j < line.length; j++) {
        const ch: string = line.charAt(j);
        const rangeStyle: ReaderCharacterStyle | null = compiledStyleRanges !== null
          ? compiledStyleRanges.resolve(position, true) : null;
        if (!hasCachedStyle || rangeStyle !== cachedRangeStyle) {
          cachedRangeStyle = rangeStyle;
          cachedStyle = ReaderHighlightStyleMapper.mergeCharacterStyle(textStyle, rangeStyle);
          hasCachedStyle = true;
        }
        items.push(new ReaderMeasuredInlineItemText({
          value: ch,
          widthPx: ParagraphMeasurer.charWidthPx(ui, ch, style),
          style: cachedStyle,
          chapterPosition: position,
          markingId: rangeStyle !== null ? rangeStyle.markingId : null
        }));
        position += 1;
      }
    }
    return new ReaderMeasuredBlockInlineParagraph({
      items: items,
      indentCharacters: 0,
      alignment: alignment,
      lineHeightPx: style.lineHeightPx,
      baselineOffsetPx: style.lineHeightPx * 0.8,
      baseTextSizePx: style.fontSizePx,
      emphasized: true,
      lineSpacingMultiplier: 1
    });
  }

  /** 逐字宽度（px）：measureText 的数字入参自 API 12 起是 fp，故直接传样式的 textSizeFp。 */
  private static charWidthPx(ui: UIContext, ch: string, style: ReaderParagraphStyle): number {
    // 缓存键带上 fontSizePx：它随字号档位变，字距/字号档位切换后不会读到旧档位的宽度
    const key: string = style.fontSizePx.toString() + '|' + style.fontWeight.toString() + '|' + ch;
    const hit: number | undefined = ParagraphMeasurer.charWidthCache.get(key);
    if (hit !== undefined) {
      return hit;
    }
    let widthPx: number = style.fontSizePx;
    try {
      widthPx = ui.getMeasureUtils().measureText({
        textContent: ch,
        fontSize: style.textSizeFp,
        fontWeight: style.fontWeight
      });
    } catch (err) {
      Logger.warn('measureText failed: ' + (err as Error).message);
    }
    if (ParagraphMeasurer.charWidthCache.size > ParagraphMeasurer.CACHE_LIMIT) {
      ParagraphMeasurer.charWidthCache.clear();
    }
    ParagraphMeasurer.charWidthCache.set(key, widthPx);
    return widthPx;
  }

  /** 回填一段（单行）为既有 InlineParagraph：indentCharacters 固定 0（缩进由 ContentProcessor 拼真实字符）。 */
  private static buildInlineParagraph(
    ui: UIContext,
    line: string,
    style: ReaderParagraphStyle,
    alignment: ReaderTextAlignmentValue,
    basePosition: number,
    emphasized: boolean,
    compiledStyleRanges: ReaderCompiledStyleRanges | null = null,
    isTitle: boolean = false
  ): ReaderMeasuredBlock {
    const items: ReaderMeasuredInlineItemText[] = [];
    const textStyle: ReaderTextStyle = new ReaderTextStyle({ colorArgb: style.colorArgb, fontSizePx: style.fontSizePx });
    let cachedRangeStyle: ReaderCharacterStyle | null = null;
    let cachedStyle: ReaderTextStyle = textStyle;
    let hasCachedStyle: boolean = false;
    for (let i = 0; i < line.length; i++) {
      const ch: string = line.charAt(i);
      const rangeStyle: ReaderCharacterStyle | null = compiledStyleRanges !== null
        ? compiledStyleRanges.resolve(basePosition + i, isTitle) : null;
      if (!hasCachedStyle || rangeStyle !== cachedRangeStyle) {
        cachedRangeStyle = rangeStyle;
        cachedStyle = ReaderHighlightStyleMapper.mergeCharacterStyle(textStyle, rangeStyle);
        hasCachedStyle = true;
      }
      items.push(new ReaderMeasuredInlineItemText({
        value: ch,
        widthPx: ParagraphMeasurer.charWidthPx(ui, ch, style),
        style: cachedStyle,
        chapterPosition: basePosition + i,
        markingId: rangeStyle !== null ? rangeStyle.markingId : null
      }));
    }
    return new ReaderMeasuredBlockInlineParagraph({
      items: items,
      indentCharacters: 0,
      alignment: alignment,
      lineHeightPx: style.lineHeightPx,
      baselineOffsetPx: style.lineHeightPx * 0.8,
      baseTextSizePx: style.fontSizePx,
      emphasized: emphasized,
      lineSpacingMultiplier: 1
    });
  }

  /** 行内图片占位扫描：对象替换字符 + 上游 ReaderInlineImagePlaceholder 两枚占位字。 */
  private static imageSpansOf(text: string): ReaderParagraphImageSpan[] {
    const spans: ReaderParagraphImageSpan[] = [];
    ParagraphMeasurer.pushImageSpans(spans, text, OBJECT_REPLACEMENT_CHAR);
    ParagraphMeasurer.pushImageSpans(spans, text, ReaderInlineImagePlaceholder.SRC_REPLACE.placeholderChar);
    ParagraphMeasurer.pushImageSpans(spans, text, ReaderInlineImagePlaceholder.REVIEW.placeholderChar);
    return spans;
  }

  private static pushImageSpans(spans: ReaderParagraphImageSpan[], text: string, placeholder: string): void {
    let index: number = text.indexOf(placeholder);
    while (index >= 0) {
      spans.push(new ReaderParagraphImageSpan({
        startIndex: index,
        length: 1,
        placeholderChar: placeholder
      }));
      index = text.indexOf(placeholder, index + 1);
    }
  }

  private static notMeasured(text: string, images: ReaderParagraphImageSpan[]): ReaderParagraphMeasurement {
    return new ReaderParagraphMeasurement({
      text: text,
      measured: false,
      lineCount: -1,
      heightPx: 0,
      longestLinePx: 0,
      lines: [],
      runs: [],
      images: images
    });
  }
}
