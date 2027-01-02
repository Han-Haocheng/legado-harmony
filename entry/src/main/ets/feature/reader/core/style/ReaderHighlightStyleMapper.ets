// Kotlin 源: app/src/main/java/io/legado/app/feature/reader/legacy/LegacyReaderStyleRangeMapper.kt
//          + app/src/main/java/io/legado/app/feature/reader/core/layout/ReaderChapterBlockMeasurer.kt
//          （ReaderTextStyle.merge(ReaderCharacterStyle?) 段）
//
// 阅读器高亮数据生产层（#792 / 784-a）：
//   高亮规则 → ReaderCharacterStyle / ReaderStyleRange → ReaderCharacterStyleResolver.compile()
//   → 逐字样式合并 → 分页页元素 → textBackgroundRuns / mergeBackgroundBounds / underlineRuns。
//
// 范围（与上游逐行对齐的部分）：
//   - 高亮规则循环（rules.filter(enabled) + 正则 + targetScope + matchRanges）；
//   - HighlightRule.matchRanges 的「首字 / 段内 / 末字」三段拆分与 priority；
//   - HighlightRule.toReaderStyle 的全部字段换算（dp/sp、边框成对、下划线兜底色、九宫格等）；
//   - styleOf / rangesForLiteralRange（规则编辑预览/角色气泡同源入口）；
//   - ReaderTextStyle.merge(ReaderCharacterStyle?)（上游 ReaderChapterBlockMeasurer.kt 私有扩展）。
// 不在本卡范围：上游 map() 的用户标记（BookContentProcess）与角色气泡（castBubbles）两条支路。
// 平台依赖：背景图位图尺寸 / .9.png 切线 / dp-sp 换算经 ReaderHighlightStyleMetrics 与
// ReaderHighlightBackgroundPort 注入；无位图尺寸时 withBitmapSize(0 宽) 走上游同一短路分支。

import type { HighlightRule } from '../../../../data/entities/HighlightRule';
import {
  ReaderCharacterStyle,
  ReaderCharacterStyleResolver,
  ReaderCompiledStyleRanges,
  ReaderStyleRange,
  ReaderStyleTarget,
} from './ReaderCharacterStyle';
import type { ReaderStyleTargetValue } from './ReaderCharacterStyle';
import {
  ReaderElementText,
  ReaderPage,
  ReaderTextBackgroundImage,
  ReaderTextStyle,
  ReaderUnderline,
  withBitmapSize,
} from '../model/ReaderPage';
import { textBackgroundRuns, ReaderTextBackgroundRun } from '../model/ReaderTextBackgroundRun';
import { underlineRuns, ReaderUnderlineRun } from '../model/ReaderUnderlineRun';
import { mergeBackgroundBounds, ReaderBackgroundBand } from './ReaderBackgroundBounds';

/** 上游 HighlightRule.TARGET_*（实体本卡不改，常量落在这里并保持数值 1:1）。 */
const HIGHLIGHT_TARGET_TITLE: number = 1;
const HIGHLIGHT_TARGET_BODY: number = 2;

/** 上游 ReaderTextBackgroundLoader.NineSliceFractions（平台 loader 的数据面替身形状）。 */
export interface ReaderNineSliceFractions {
  left: number;
  right: number;
  top: number;
  bottom: number;
}

/** 上游 ReaderTextBackgroundLoader.dimensions(source) 的返回值。 */
export interface ReaderBackgroundDimensions {
  widthPx: number;
  heightPx: number;
}

/**
 * 平台背景图端口（C 类平台替身）：上游 LegacyReaderStyleRangeMapper 直接调
 * ReaderTextBackgroundLoader.nineSliceFractions / load / dimensions；本端以端口注入，
 * 未注入时 automatic = null、dimensions = 0×0（withBitmapSize 原样返回，与上游拿不到位图同分支）。
 */
export interface ReaderHighlightBackgroundPort {
  dimensions(source: string): ReaderBackgroundDimensions;
  nineSliceFractions(source: string): ReaderNineSliceFractions | null;
}

/** 换算口径：densityPx = 上游 Float.dpToPx() 的密度，scaledDensityPx = spToPx 的缩放密度。 */
export interface ReaderHighlightStyleMetricsOptions {
  densityPx: number;
  scaledDensityPx: number;
  fallbackTextColorArgb: number;
}

/** 高亮样式换算的平台口径（dp→px / sp→px / 下划线兜底正文字色）。 */
export class ReaderHighlightStyleMetrics {
  readonly densityPx: number;
  readonly scaledDensityPx: number;
  readonly fallbackTextColorArgb: number;

  constructor(options: ReaderHighlightStyleMetricsOptions) {
    this.densityPx = options.densityPx;
    this.scaledDensityPx = options.scaledDensityPx;
    this.fallbackTextColorArgb = options.fallbackTextColorArgb;
  }
}

/** 三个 run 产出（数据生产层对外的一次性读数）。 */
export interface ReaderHighlightRunsOptions {
  textBackgroundRuns: ReaderTextBackgroundRun[];
  backgroundBands: ReaderBackgroundBand[];
  underlineRuns: ReaderUnderlineRun[];
}

/** 一页的高亮 run 读数：textBackgroundRuns / mergeBackgroundBounds / underlineRuns。 */
export class ReaderHighlightRuns {
  readonly textBackgroundRuns: ReaderTextBackgroundRun[];
  readonly backgroundBands: ReaderBackgroundBand[];
  readonly underlineRuns: ReaderUnderlineRun[];

  constructor(options: ReaderHighlightRunsOptions) {
    this.textBackgroundRuns = options.textBackgroundRuns;
    this.backgroundBands = options.backgroundBands;
    this.underlineRuns = options.underlineRuns;
  }
}

export class ReaderHighlightStyleMapper {
  /** 上游 Float.dpToPx()（Float 扩展，不截断；Int.dpToPx() 的截断在页面下划线工厂里单独照抄）。 */
  static dpToPx(value: number, densityPx: number): number {
    return value * densityPx;
  }

  /** 上游 Float.spToPx()（fontSizeOffset 走 .toFloat().spToPx()）。 */
  static spToPx(value: number, scaledDensityPx: number): number {
    return value * scaledDensityPx;
  }

  /** 上游 LegacyReaderStyleRangeMapper.styleOf(rule)。 */
  static styleOf(
    rule: HighlightRule,
    metrics: ReaderHighlightStyleMetrics,
    background: ReaderHighlightBackgroundPort | null = null,
  ): ReaderCharacterStyle {
    const beforeRaw: number = ReaderHighlightStyleMapper.dpToPx(rule.letterSpacingBefore, metrics.densityPx);
    const afterRaw: number = ReaderHighlightStyleMapper.dpToPx(rule.letterSpacingAfter, metrics.densityPx);
    const before: number = beforeRaw > 0 ? beforeRaw : 0;
    const after: number = afterRaw > 0 ? afterRaw : 0;
    return ReaderHighlightStyleMapper.toReaderStyle(rule, metrics, background).copy({
      matchSpacingBeforePx: before,
      matchSpacingAfterPx: after,
    });
  }

  /** 上游 rangesForLiteralRange(rule, start, endExclusive, target, priority)。 */
  static rangesForLiteralRange(
    rule: HighlightRule,
    start: number,
    endExclusive: number,
    target: ReaderStyleTargetValue,
    priority: number,
    metrics: ReaderHighlightStyleMetrics,
    background: ReaderHighlightBackgroundPort | null = null,
  ): ReaderStyleRange[] {
    if (start < endExclusive) {
      return ReaderHighlightStyleMapper.matchRanges(rule, start, endExclusive, target, priority, metrics, background);
    }
    return [];
  }

  /**
   * 上游 LegacyReaderStyleRangeMapper.map() 的高亮规则循环（不含 processes / castBubbles）。
   * priority = 启用规则列表里的下标（与上游 rules.filter(enabled).forEachIndexed 同口径）。
   */
  static mapRules(
    titleText: string,
    bodyText: string,
    rules: HighlightRule[],
    metrics: ReaderHighlightStyleMetrics,
    background: ReaderHighlightBackgroundPort | null = null,
  ): ReaderStyleRange[] {
    const result: ReaderStyleRange[] = [];
    let enabledIndex: number = 0;
    for (const rule of rules) {
      if (!rule.enabled) continue;
      const priority: number = enabledIndex;
      enabledIndex += 1;
      let regex: RegExp;
      try {
        regex = new RegExp(rule.pattern, 'g');
      } catch (err) {
        continue;
      }
      if (rule.targetScope === HIGHLIGHT_TARGET_TITLE) {
        ReaderHighlightStyleMapper.collectMatches(
          rule, titleText, ReaderStyleTarget.TITLE, priority, regex, result, metrics, background);
      } else if (rule.targetScope === HIGHLIGHT_TARGET_BODY) {
        ReaderHighlightStyleMapper.collectMatches(
          rule, bodyText, ReaderStyleTarget.BODY, priority, regex, result, metrics, background);
      } else {
        ReaderHighlightStyleMapper.collectMatches(
          rule, titleText, ReaderStyleTarget.TITLE, priority, regex, result, metrics, background);
        ReaderHighlightStyleMapper.collectMatches(
          rule, bodyText, ReaderStyleTarget.BODY, priority, regex, result, metrics, background);
      }
    }
    return result;
  }

  /** 编译：mapRules → ReaderCharacterStyleResolver.compile（全仓 compile 的唯一接线点）。 */
  static compile(
    rules: HighlightRule[],
    titleText: string,
    bodyText: string,
    metrics: ReaderHighlightStyleMetrics,
    background: ReaderHighlightBackgroundPort | null = null,
  ): ReaderCompiledStyleRanges {
    return ReaderCharacterStyleResolver.compile(
      ReaderHighlightStyleMapper.mapRules(titleText, bodyText, rules, metrics, background));
  }

  /** 上游 ReaderChapterBlockMeasurer.kt 的 ReaderTextStyle.merge(ReaderCharacterStyle?) 逐行照抄。 */
  static mergeCharacterStyle(base: ReaderTextStyle, override: ReaderCharacterStyle | null): ReaderTextStyle {
    if (override === null) return base;
    return base.copy({
      colorArgb: override.colorArgb ?? base.colorArgb,
      backgroundArgb: override.backgroundArgb ?? base.backgroundArgb,
      borderColorArgb: override.borderColorArgb ?? base.borderColorArgb,
      borderWidthPx: override.borderColorArgb !== null ? override.borderWidthPx : base.borderWidthPx,
      borderRadiusPx: override.borderColorArgb !== null ? override.borderRadiusPx : base.borderRadiusPx,
      underline: override.underline ?? base.underline,
      fontPath: override.fontPath ?? base.fontPath,
      fontWeight: override.fontWeight ?? base.fontWeight,
      italic: override.italic ?? base.italic,
      fontSizePx: Math.max(base.fontSizePx + override.fontSizeOffsetPx, 1),
      backgroundImage: override.backgroundImage ?? base.backgroundImage,
      matchSpacingBeforePx: Math.max(base.matchSpacingBeforePx, override.matchSpacingBeforePx),
      matchSpacingAfterPx: Math.max(base.matchSpacingAfterPx, override.matchSpacingAfterPx),
      linePadTopPx: Math.max(base.linePadTopPx, override.linePadTopPx),
      linePadBottomPx: Math.max(base.linePadBottomPx, override.linePadBottomPx),
    });
  }

  /** 一页的 run 产出：三个 run 函数的唯一消费入口（数据生产层）。 */
  static buildRuns(page: ReaderPage): ReaderHighlightRuns {
    const textElements: ReaderElementText[] = [];
    for (const element of page.elements) {
      if (element.kind === 'Text') {
        const text: ReaderElementText = element;
        textElements.push(text);
      }
    }
    return new ReaderHighlightRuns({
      textBackgroundRuns: textBackgroundRuns(page),
      backgroundBands: mergeBackgroundBounds(textElements),
      underlineRuns: underlineRuns(page),
    });
  }

  private static collectMatches(
    rule: HighlightRule,
    text: string,
    target: ReaderStyleTargetValue,
    priority: number,
    regex: RegExp,
    result: ReaderStyleRange[],
    metrics: ReaderHighlightStyleMetrics,
    background: ReaderHighlightBackgroundPort | null,
  ): void {
    regex.lastIndex = 0;
    let match: RegExpExecArray | null = regex.exec(text);
    while (match !== null) {
      const start: number = match.index;
      const endExclusive: number = start + match[0].length;
      if (start < endExclusive) {
        const pieces: ReaderStyleRange[] = ReaderHighlightStyleMapper.matchRanges(
          rule, start, endExclusive, target, priority, metrics, background);
        for (const piece of pieces) result.push(piece);
      }
      if (match[0].length === 0) regex.lastIndex += 1;
      else if (regex.lastIndex <= start) regex.lastIndex = start + 1;
      match = regex.exec(text);
    }
  }

  /** 上游 HighlightRule.matchRanges：长度 1 一段；否则首字 / 段内 / 末字三段（长度 2 时中段为空段，仍保留）。 */
  private static matchRanges(
    rule: HighlightRule,
    start: number,
    endExclusive: number,
    target: ReaderStyleTargetValue,
    priority: number,
    metrics: ReaderHighlightStyleMetrics,
    background: ReaderHighlightBackgroundPort | null,
  ): ReaderStyleRange[] {
    const base: ReaderCharacterStyle = ReaderHighlightStyleMapper.toReaderStyle(rule, metrics, background);
    const beforeRaw: number = ReaderHighlightStyleMapper.dpToPx(rule.letterSpacingBefore, metrics.densityPx);
    const afterRaw: number = ReaderHighlightStyleMapper.dpToPx(rule.letterSpacingAfter, metrics.densityPx);
    const before: number = beforeRaw > 0 ? beforeRaw : 0;
    const after: number = afterRaw > 0 ? afterRaw : 0;
    if (endExclusive - start === 1) {
      return [
        new ReaderStyleRange({
          start: start,
          endExclusive: endExclusive,
          target: target,
          style: base.copy({ matchSpacingBeforePx: before, matchSpacingAfterPx: after }),
          priority: priority,
        }),
      ];
    }
    return [
      new ReaderStyleRange({
        start: start,
        endExclusive: start + 1,
        target: target,
        style: base.copy({ matchSpacingBeforePx: before }),
        priority: priority,
      }),
      new ReaderStyleRange({
        start: start + 1,
        endExclusive: endExclusive - 1,
        target: target,
        style: base,
        priority: priority,
      }),
      new ReaderStyleRange({
        start: endExclusive - 1,
        endExclusive: endExclusive,
        target: target,
        style: base.copy({ matchSpacingAfterPx: after }),
        priority: priority,
      }),
    ];
  }

  /** 上游 HighlightRule.toReaderStyle()（默认/换算来源逐项对齐）。 */
  private static toReaderStyle(
    rule: HighlightRule,
    metrics: ReaderHighlightStyleMetrics,
    background: ReaderHighlightBackgroundPort | null,
  ): ReaderCharacterStyle {
    const density: number = metrics.densityPx;
    const textColor: number | null = rule.textColor;
    const underlineMode: number = rule.underlineMode;
    const underline: ReaderUnderline | null = underlineMode !== 0
      ? new ReaderUnderline({
        mode: underlineMode,
        colorArgb: rule.underlineColor !== null ? rule.underlineColor
          : (textColor !== null ? textColor : metrics.fallbackTextColorArgb),
        widthPx: ReaderHighlightStyleMapper.dpToPx(rule.underlineWidth, density),
        offsetPx: ReaderHighlightStyleMapper.dpToPx(rule.underlineOffset, density),
        svgPath: rule.underlineSvgPath !== null ? rule.underlineSvgPath : '',
        dashOnPx: ReaderHighlightStyleMapper.dpToPx(8, density),
        dashOffPx: ReaderHighlightStyleMapper.dpToPx(5, density),
        waveAmplitudePx: ReaderHighlightStyleMapper.dpToPx(3, density),
        waveLengthPx: ReaderHighlightStyleMapper.dpToPx(12, density),
        doubleLineGapPx: ReaderHighlightStyleMapper.dpToPx(3, density),
      })
      : null;
    const borderColor: number | null = rule.borderColor;
    const linePadTopRaw: number = ReaderHighlightStyleMapper.dpToPx(rule.lineSpacingTop, density);
    const linePadBottomRaw: number = ReaderHighlightStyleMapper.dpToPx(rule.lineSpacingBottom, density);
    let backgroundImage: ReaderTextBackgroundImage | null = null;
    const bgSource: string | null = rule.bgImage;
    if (bgSource !== null && bgSource.trim().length > 0) {
      let automatic: ReaderNineSliceFractions | null = null;
      if (!rule.manualNineSlice && background !== null) {
        automatic = background.nineSliceFractions(bgSource);
      }
      const image: ReaderTextBackgroundImage = new ReaderTextBackgroundImage({
        source: bgSource,
        fit: rule.bgImageFit,
        scale: rule.bgImageScale,
        ninePatchLeft: automatic !== null ? automatic.left : rule.npLeft,
        ninePatchRight: automatic !== null ? automatic.right : rule.npRight,
        ninePatchTop: automatic !== null ? automatic.top : rule.npTop,
        ninePatchBottom: automatic !== null ? automatic.bottom : rule.npBottom,
        lengthOffsetLeftPx: ReaderHighlightStyleMapper.dpToPx(rule.bgLengthOffsetLeft, density),
        lengthOffsetRightPx: ReaderHighlightStyleMapper.dpToPx(rule.bgLengthOffsetRight, density),
      });
      let widthPx: number = 0;
      let heightPx: number = 0;
      if (background !== null) {
        const size: ReaderBackgroundDimensions = background.dimensions(bgSource);
        widthPx = size.widthPx;
        heightPx = size.heightPx;
      }
      backgroundImage = withBitmapSize(image, widthPx, heightPx);
    }
    return new ReaderCharacterStyle({
      colorArgb: textColor,
      backgroundArgb: rule.bgColor,
      borderColorArgb: borderColor,
      borderWidthPx: borderColor !== null ? ReaderHighlightStyleMapper.dpToPx(rule.borderWidth, density) : 0,
      borderRadiusPx: borderColor !== null ? ReaderHighlightStyleMapper.dpToPx(rule.borderRadius, density) : 0,
      underline: underline,
      fontPath: rule.fontPath,
      fontWeight: rule.fontWeight !== 400 ? rule.fontWeight : null,
      italic: rule.isItalic,
      fontSizeOffsetPx: ReaderHighlightStyleMapper.spToPx(rule.fontSizeOffset, metrics.scaledDensityPx),
      linePadTopPx: linePadTopRaw > 0 ? linePadTopRaw : 0,
      linePadBottomPx: linePadBottomRaw > 0 ? linePadBottomRaw : 0,
      backgroundImage: backgroundImage,
    });
  }
}
