// Kotlin 源: .refs/pag-exp/src/style/ReaderCharacterStyle.kt
//
// 约定同 model/ReaderPage.ts。

import type { ReaderTextBackgroundImage, ReaderUnderline } from "../model/ReaderPage";

export type ReaderStyleTargetValue = "ALL" | "TITLE" | "BODY";

/** ReaderStyleTarget 常量的声明类型：ArkTS 不接受 as const，改为显式 interface。 */
export interface ReaderStyleTargetMap {
  readonly ALL: ReaderStyleTargetValue;
  readonly TITLE: ReaderStyleTargetValue;
  readonly BODY: ReaderStyleTargetValue;
}

export const ReaderStyleTarget: ReaderStyleTargetMap = {
  ALL: "ALL",
  TITLE: "TITLE",
  BODY: "BODY",
};

/** ReaderCharacterStyle 的构造参数。 */
export interface ReaderCharacterStyleOptions {
  colorArgb?: number | null;
  backgroundArgb?: number | null;
  borderColorArgb?: number | null;
  borderWidthPx?: number;
  borderRadiusPx?: number;
  underline?: ReaderUnderline | null;
  fontPath?: string | null;
  fontWeight?: number | null;
  italic?: boolean | null;
  fontSizeOffsetPx?: number;
  markingId?: string | null;
  backgroundImage?: ReaderTextBackgroundImage | null;
  matchSpacingBeforePx?: number;
  matchSpacingAfterPx?: number;
  linePadTopPx?: number;
  linePadBottomPx?: number;
}

/** ReaderCharacterStyle 的 copy 补丁（语义等同 Partial<ReaderCharacterStyle>，全部字段可选）。 */
export interface ReaderCharacterStylePatch {
  colorArgb?: number | null;
  backgroundArgb?: number | null;
  borderColorArgb?: number | null;
  borderWidthPx?: number;
  borderRadiusPx?: number;
  underline?: ReaderUnderline | null;
  fontPath?: string | null;
  fontWeight?: number | null;
  italic?: boolean | null;
  fontSizeOffsetPx?: number;
  markingId?: string | null;
  backgroundImage?: ReaderTextBackgroundImage | null;
  matchSpacingBeforePx?: number;
  matchSpacingAfterPx?: number;
  linePadTopPx?: number;
  linePadBottomPx?: number;
}

export class ReaderCharacterStyle {
  readonly colorArgb: number | null;
  readonly backgroundArgb: number | null;
  /** 边框颜色：null = 不描边；粗细与圆角只在颜色非空时参与绘制。 */
  readonly borderColorArgb: number | null;
  readonly borderWidthPx: number;
  readonly borderRadiusPx: number;
  readonly underline: ReaderUnderline | null;
  readonly fontPath: string | null;
  readonly fontWeight: number | null;
  readonly italic: boolean | null;
  readonly fontSizeOffsetPx: number;
  readonly markingId: string | null;
  readonly backgroundImage: ReaderTextBackgroundImage | null;
  /** 命中排版四条：见 ReaderTextStyle 上的同名注释。 */
  readonly matchSpacingBeforePx: number;
  readonly matchSpacingAfterPx: number;
  readonly linePadTopPx: number;
  readonly linePadBottomPx: number;

  constructor(options: ReaderCharacterStyleOptions = {}) {
    this.colorArgb = options.colorArgb !== undefined ? options.colorArgb : null;
    this.backgroundArgb = options.backgroundArgb !== undefined ? options.backgroundArgb : null;
    this.borderColorArgb = options.borderColorArgb !== undefined ? options.borderColorArgb : null;
    this.borderWidthPx = options.borderWidthPx ?? 0;
    this.borderRadiusPx = options.borderRadiusPx ?? 0;
    this.underline = options.underline !== undefined ? options.underline : null;
    this.fontPath = options.fontPath !== undefined ? options.fontPath : null;
    this.fontWeight = options.fontWeight !== undefined ? options.fontWeight : null;
    this.italic = options.italic !== undefined ? options.italic : null;
    this.fontSizeOffsetPx = options.fontSizeOffsetPx ?? 0;
    this.markingId = options.markingId !== undefined ? options.markingId : null;
    this.backgroundImage = options.backgroundImage !== undefined ? options.backgroundImage : null;
    this.matchSpacingBeforePx = options.matchSpacingBeforePx ?? 0;
    this.matchSpacingAfterPx = options.matchSpacingAfterPx ?? 0;
    this.linePadTopPx = options.linePadTopPx ?? 0;
    this.linePadBottomPx = options.linePadBottomPx ?? 0;
  }

  copy(patch: ReaderCharacterStylePatch): ReaderCharacterStyle {
    return new ReaderCharacterStyle({
      colorArgb: patch.colorArgb !== undefined ? patch.colorArgb : this.colorArgb,
      backgroundArgb: patch.backgroundArgb !== undefined ? patch.backgroundArgb : this.backgroundArgb,
      borderColorArgb: patch.borderColorArgb !== undefined ? patch.borderColorArgb : this.borderColorArgb,
      borderWidthPx: patch.borderWidthPx ?? this.borderWidthPx,
      borderRadiusPx: patch.borderRadiusPx ?? this.borderRadiusPx,
      underline: patch.underline !== undefined ? patch.underline : this.underline,
      fontPath: patch.fontPath !== undefined ? patch.fontPath : this.fontPath,
      fontWeight: patch.fontWeight !== undefined ? patch.fontWeight : this.fontWeight,
      italic: patch.italic !== undefined ? patch.italic : this.italic,
      fontSizeOffsetPx: patch.fontSizeOffsetPx ?? this.fontSizeOffsetPx,
      markingId: patch.markingId !== undefined ? patch.markingId : this.markingId,
      backgroundImage: patch.backgroundImage !== undefined ? patch.backgroundImage : this.backgroundImage,
      matchSpacingBeforePx: patch.matchSpacingBeforePx ?? this.matchSpacingBeforePx,
      matchSpacingAfterPx: patch.matchSpacingAfterPx ?? this.matchSpacingAfterPx,
      linePadTopPx: patch.linePadTopPx ?? this.linePadTopPx,
      linePadBottomPx: patch.linePadBottomPx ?? this.linePadBottomPx,
    });
  }
}

/** ReaderStyleRange 的构造参数。 */
export interface ReaderStyleRangeOptions {
  start: number;
  endExclusive: number;
  target: ReaderStyleTargetValue;
  style: ReaderCharacterStyle;
  priority?: number;
}

/** ReaderStyleRange 的 copy 补丁（语义等同 Partial<ReaderStyleRange>，全部字段可选）。 */
export interface ReaderStyleRangePatch {
  start?: number;
  endExclusive?: number;
  target?: ReaderStyleTargetValue;
  style?: ReaderCharacterStyle;
  priority?: number;
}

export class ReaderStyleRange {
  readonly start: number;
  readonly endExclusive: number;
  readonly target: ReaderStyleTargetValue;
  readonly style: ReaderCharacterStyle;
  readonly priority: number;

  constructor(options: ReaderStyleRangeOptions) {
    this.start = options.start;
    this.endExclusive = options.endExclusive;
    this.target = options.target;
    this.style = options.style;
    this.priority = options.priority ?? 0;
  }

  contains(position: number, isTitle: boolean): boolean {
    if (!(position >= this.start && position < this.endExclusive)) return false;
    if (this.target === ReaderStyleTarget.ALL) return true;
    if (this.target === ReaderStyleTarget.TITLE) return isTitle;
    return !isTitle;
  }

  copy(patch: ReaderStyleRangePatch): ReaderStyleRange {
    return new ReaderStyleRange({
      start: patch.start ?? this.start,
      endExclusive: patch.endExclusive ?? this.endExclusive,
      target: patch.target ?? this.target,
      style: patch.style ?? this.style,
      priority: patch.priority ?? this.priority,
    });
  }
}

export class ReaderCharacterStyleResolver {
  /** Build the winning style once per interval instead of scanning every range for each glyph. */
  static compile(ranges: ReaderStyleRange[]): ReaderCompiledStyleRanges {
    const boundarySet = new Set<number>();
    for (const range of ranges) {
      if (!(range.start < range.endExclusive)) continue;
      boundarySet.add(range.start);
      boundarySet.add(range.endExclusive);
    }
    const boundaries: number[] = Array.from(boundarySet);
    boundaries.sort((left: number, right: number): number => left - right);
    const bodyStyles: (ReaderCharacterStyle | null)[] = [];
    const bodyCount = Math.max(boundaries.length, 1) - 1;
    for (let index = 0; index < bodyCount; index++) {
      bodyStyles.push(ReaderCharacterStyleResolver.resolve(ranges, boundaries[index], false));
    }
    const titleStyles: (ReaderCharacterStyle | null)[] = [];
    for (let index = 0; index < bodyStyles.length; index++) {
      titleStyles.push(ReaderCharacterStyleResolver.resolve(ranges, boundaries[index], true));
    }
    return new ReaderCompiledStyleRanges(boundaries, bodyStyles, titleStyles);
  }

  static resolve(
    ranges: ReaderStyleRange[],
    position: number,
    isTitle: boolean,
  ): ReaderCharacterStyle | null {
    let winner: ReaderStyleRange | null = null;
    for (const range of ranges) {
      if (range.contains(position, isTitle) &&
        (winner === null || range.priority >= winner.priority)
      ) {
        // Equal priority keeps the later range, matching the original index tie-break.
        winner = range;
      }
    }
    return winner !== null ? winner.style : null;
  }
}

/**
 * 编译后单个逐字区间（鸿蒙投影补充，#793 / 784-b）：左闭右开 [start, endExclusive)，
 * bodyStyle/titleStyle 分别是 compile 已 resolve 的正文/标题 winner（可空）。
 * 只读视图，供 bridge 投影使用；不参与 compile/resolve 语义。
 */
export class ReaderCompiledStyleInterval {
  readonly start: number;
  readonly endExclusive: number;
  readonly bodyStyle: ReaderCharacterStyle | null;
  readonly titleStyle: ReaderCharacterStyle | null;

  constructor(
    start: number,
    endExclusive: number,
    bodyStyle: ReaderCharacterStyle | null,
    titleStyle: ReaderCharacterStyle | null,
  ) {
    this.start = start;
    this.endExclusive = endExclusive;
    this.bodyStyle = bodyStyle;
    this.titleStyle = titleStyle;
  }
}

export class ReaderCompiledStyleRanges {
  private readonly boundaries: number[];
  private readonly bodyStyles: (ReaderCharacterStyle | null)[];
  private readonly titleStyles: (ReaderCharacterStyle | null)[];
  /**
   * 上次命中的区间下标。每段内的字形位置单调递增，绝大多数查询会落回同一区间。
   * 非线程安全：一个实例只服务一次 measure。
   */
  private cursor: number = 0;

  constructor(
    boundaries: number[],
    bodyStyles: (ReaderCharacterStyle | null)[],
    titleStyles: (ReaderCharacterStyle | null)[],
  ) {
    this.boundaries = boundaries;
    this.bodyStyles = bodyStyles;
    this.titleStyles = titleStyles;
  }

  /**
   * 鸿蒙投影补充（#793 / 784-b）：把 compile 产出的边界切分只读导出为区间列表。
   * 不移动 cursor、不改 resolve 语义；相邻区间即便 winner 相同也照原样给出（不合并）。
   */
  intervals(): ReaderCompiledStyleInterval[] {
    const result: ReaderCompiledStyleInterval[] = [];
    const count: number = Math.max(this.boundaries.length - 1, 0);
    for (let index = 0; index < count; index++) {
      result.push(new ReaderCompiledStyleInterval(
        this.boundaries[index],
        this.boundaries[index + 1],
        this.bodyStyles[index],
        this.titleStyles[index],
      ));
    }
    return result;
  }

  resolve(position: number, isTitle: boolean): ReaderCharacterStyle | null {
    if (this.boundaries.length < 2) return null;
    const last = this.cursor;
    if (position >= this.boundaries[last] && position < this.boundaries[last + 1]) {
      return isTitle ? this.titleStyles[last] : this.bodyStyles[last];
    }
    let low = 0;
    let high = this.boundaries.length - 2;
    while (low <= high) {
      // Kotlin: (low + high) ushr 1
      const middle = (low + high) >>> 1;
      if (position < this.boundaries[middle]) {
        high = middle - 1;
      } else if (position >= this.boundaries[middle + 1]) {
        low = middle + 1;
      } else {
        this.cursor = middle;
        return isTitle ? this.titleStyles[middle] : this.bodyStyles[middle];
      }
    }
    return null;
  }
}
