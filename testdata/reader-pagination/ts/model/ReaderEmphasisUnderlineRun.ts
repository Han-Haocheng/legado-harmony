// Kotlin 源: .refs/pag-exp/src/model/ReaderEmphasisUnderlineRun.kt
//
// 约定同 ReaderPage.ts。注意 Kotlin 的 groupBy 键是 Pair<Float, Float>（结构相等），
// 这里用 "top,bottom" 字符串键保持相同的插入顺序与分组语义。

import type { ReaderPage, ReaderElementText } from "./ReaderPage.ts";

/** ReaderEmphasisUnderline 的构造参数。 */
export interface ReaderEmphasisUnderlineOptions {
  colorArgb: number;
  widthPx: number;
  bottomOffsetPx: number;
}

/** ReaderEmphasisUnderline 的 copy 补丁（语义等同 Partial<ReaderEmphasisUnderline>，全部字段可选）。 */
export interface ReaderEmphasisUnderlinePatch {
  colorArgb?: number;
  widthPx?: number;
  bottomOffsetPx?: number;
}

export class ReaderEmphasisUnderline {
  readonly colorArgb: number;
  readonly widthPx: number;
  readonly bottomOffsetPx: number;

  constructor(options: ReaderEmphasisUnderlineOptions) {
    this.colorArgb = options.colorArgb;
    this.widthPx = options.widthPx;
    this.bottomOffsetPx = options.bottomOffsetPx;
  }

  copy(patch: ReaderEmphasisUnderlinePatch): ReaderEmphasisUnderline {
    return new ReaderEmphasisUnderline({
      colorArgb: patch.colorArgb ?? this.colorArgb,
      widthPx: patch.widthPx ?? this.widthPx,
      bottomOffsetPx: patch.bottomOffsetPx ?? this.bottomOffsetPx,
    });
  }
}

/** ReaderEmphasisUnderlineRun 的构造参数。 */
export interface ReaderEmphasisUnderlineRunOptions {
  startPx: number;
  endPx: number;
  yPx: number;
  style: ReaderEmphasisUnderline;
}

/** ReaderEmphasisUnderlineRun 的 copy 补丁（语义等同 Partial<ReaderEmphasisUnderlineRun>，全部字段可选）。 */
export interface ReaderEmphasisUnderlineRunPatch {
  startPx?: number;
  endPx?: number;
  yPx?: number;
  style?: ReaderEmphasisUnderline;
}

export class ReaderEmphasisUnderlineRun {
  readonly startPx: number;
  readonly endPx: number;
  readonly yPx: number;
  readonly style: ReaderEmphasisUnderline;

  constructor(options: ReaderEmphasisUnderlineRunOptions) {
    this.startPx = options.startPx;
    this.endPx = options.endPx;
    this.yPx = options.yPx;
    this.style = options.style;
  }

  copy(patch: ReaderEmphasisUnderlineRunPatch): ReaderEmphasisUnderlineRun {
    return new ReaderEmphasisUnderlineRun({
      startPx: patch.startPx ?? this.startPx,
      endPx: patch.endPx ?? this.endPx,
      yPx: patch.yPx ?? this.yPx,
      style: patch.style ?? this.style,
    });
  }
}

/** Restores the legacy whole-line underline used for search hits and read-aloud paragraphs. */
export function emphasisUnderlineRuns(page: ReaderPage): ReaderEmphasisUnderlineRun[] {
  return underlineRuns(
    page,
    (line: ReaderElementText[]): ReaderEmphasisUnderline | null => {
      for (const text of line) {
        const underline = text.emphasisUnderline;
        if (underline !== null) return underline;
      }
      return null;
    },
    (text: ReaderElementText): boolean => text.emphasisUnderline !== null,
  );
}

/**
 * 运行期命中（搜索结果、朗读段落）的整行下划线，命中判定由调用方提供。
 *
 * 对照旧 View TextLine.drawTextLine：命中位置只决定「哪一行要划线」，线的范围始终是整行
 * （首行缩进之后到行尾）。
 */
export function emphasisUnderlineRunsFor(
  page: ReaderPage,
  style: ReaderEmphasisUnderline,
  isHit: (text: ReaderElementText) => boolean,
): ReaderEmphasisUnderlineRun[] {
  return underlineRuns(page, (_line: ReaderElementText[]): ReaderEmphasisUnderline => style, isHit);
}

function underlineRuns(
  page: ReaderPage,
  styleSelector: (line: ReaderElementText[]) => ReaderEmphasisUnderline | null,
  isHit: (text: ReaderElementText) => boolean,
): ReaderEmphasisUnderlineRun[] {
  // Kotlin: elements.filterIsInstance<Text>().groupBy { it.bounds.top to it.bounds.bottom }
  const lines = new Map<string, ReaderElementText[]>();
  for (const element of page.elements) {
    if (element.kind !== "Text") continue;
    const key = element.bounds.top.toString() + "," + element.bounds.bottom.toString();
    const existing = lines.get(key);
    if (existing !== undefined) existing.push(element);
    else lines.set(key, [element]);
  }
  const runs: ReaderEmphasisUnderlineRun[] = [];
  for (const line of lines.values()) {
    let hit = false;
    for (const text of line) {
      if (isHit(text)) {
        hit = true;
        break;
      }
    }
    if (!hit) continue;
    const style = styleSelector(line);
    if (style === null) continue;
    runs.push(new ReaderEmphasisUnderlineRun({
      startPx: minOfBounds(line, (text: ReaderElementText): number => text.bounds.left),
      endPx: maxOfBounds(line, (text: ReaderElementText): number => text.bounds.right),
      yPx: maxOfBounds(line, (text: ReaderElementText): number => text.bounds.bottom) - style.bottomOffsetPx,
      style: style,
    }));
  }
  return runs;
}

function minOfBounds(line: ReaderElementText[], selector: (text: ReaderElementText) => number): number {
  let minimum = Number.POSITIVE_INFINITY;
  for (const text of line) {
    const value = selector(text);
    if (value < minimum) minimum = value;
  }
  return minimum;
}

function maxOfBounds(line: ReaderElementText[], selector: (text: ReaderElementText) => number): number {
  let maximum = Number.NEGATIVE_INFINITY;
  for (const text of line) {
    const value = selector(text);
    if (value > maximum) maximum = value;
  }
  return maximum;
}
