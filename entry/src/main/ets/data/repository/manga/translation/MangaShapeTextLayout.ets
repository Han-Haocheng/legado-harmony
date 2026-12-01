/**
 * MangaShapeTextLayout —— 上游 data/repository/manga/translation/MangaShapeTextLayout.kt（483 行）逐项复刻。
 * SPDX-License-Identifier: Apache-2.0（上游同源文件头：Adapted from ciddwd/overlay-translator, 64a7aa2c）
 *
 * 数据面 1:1：类/成员名、参数顺序、枚举 ordinal、常量取值、判据与调用顺序与上游一致；只有内部实现形态按本仓惯例改写。
 *
 * 形态差异（本仓既有惯例，见同目录 MangaCloudOcrProtocol.ets / MangaSeedSearchOrder.ets）：
 * - object MangaShapeTextLayout -> export class + static 成员（私有实现成员仍为 private static）。
 * - enum class Orientation/Reason -> export enum（numeric，ordinal 与上游声明顺序一致）。
 * - data class Run/Result -> readonly 字段 class + clone()；上游 run.copy(bounds=..) / result.copy(runs=..)
 *   拆成 cloneWithBounds / cloneWithRuns（ArkTS 无 copy(named)）。
 * - fun interface TextMeasurer -> interface + MangaShapeTextMeasurerOf 适配类（ArkTS 不保证函数式接口可字面量化）。
 * - 同名同参重载 layout(...)（上游 8 参与 10 参两个重载）-> layout（8 参入口）+ layoutWithOptions（10 参）；
 *   ArkTS 不支持方法重载，入参与顺序逐字保留，只是第二个入口换了名字。
 * - BooleanArray? -> boolean[] | null；List<Run> -> MangaShapeTextLayoutRun[]；Int? -> number | null。
 * - MangaShapeRect -> 本仓 ./MangaShapeGeometry；上游 Rect.width()/height()（方法）-> .width/.height（取值器）。
 * - Kotlin Int 除法向零截断：可能为负的位置只有 anchor() 的 dx*step/16，写 Math.trunc；其余非负处写 Math.floor
 *   （与 trunc 等价）。没有一处把整数除法写成浮点除法。
 *
 * TODO(symbol: mangaVerticalGlyphs) 上游 owner 是 MangaVerticalGlyphs.kt:10（BreakIterator 切字 + 三个连续句点
 *   合成一格），该切片尚未落地；本文件内联一份私有 1:1 副本用于 layoutVertical + columnClusters，待
 *   MangaVerticalGlyphs.ets 落地后改为 import 并删除本副本。
 * TODO(symbol: BreakIterator.getCharacterInstance) ArkTS 无 BreakIterator；mangaTextClusters 按 UAX#29 的
 *   GB3–GB13 重写（Hangul L/V/T 序列、区域指示符成对、Prepend 串联、Extend/SpacingMark、GB11 emoji ZWJ、
 *   GB4/GB5 Control 断行），字形分类用 ICU 逐码位实测生成的码位区间表；可证/失效范围与复算方法见文件末 NOTE。
 * TODO(symbol: Character.codePointAt/Before) java.lang.Character 无 ArkTS 等价物；mangaCodePointAt /
 *   mangaCodePointBefore 按 UTF-16 代理对规则真实现（不是桩）。
 * TODO(symbol: Character.UnicodeScript HAN/HIRAGANA/KATAKANA) mangaIsUnspacedScript 用码位区段实现上游三个脚本判定，
 *   区段表见函数体与文件末 NOTE（失效范围：Han 兼容表意文字补充区、Kana Supplement 罕见区段）。
 * TODO(symbol: Kotlin Char.isWhitespace) 上游 isBlank()/trim()/trimEnd() 用 Kotlin 语义（Character.isWhitespace：
 *   排除 U+00A0/U+2007/U+202F 三个非断空格）；mangaIsKotlinWhitespace + mangaKotlinTrim/TrimEnd/Blank 复刻该口径，
 *   不用 JS 的 \s 与 trim()（口径不同）。
 * TODO(symbol: Regex(\\s+)) 上游 normalize 的 `\\s+` 是 Java 口径 [ \t\n\x0B\f\r]，不是 JS \s；本文件按 Java 口径
 *   展开字符类，未用 /\s+/。
 */

import { MangaShapeRect } from './MangaShapeGeometry';

/** 上游 enum class Orientation { HORIZONTAL, VERTICAL_RIGHT_TO_LEFT, VERTICAL_LEFT_TO_RIGHT }。 */
export enum MangaShapeTextLayoutOrientation {
  HORIZONTAL,
  VERTICAL_RIGHT_TO_LEFT,
  VERTICAL_LEFT_TO_RIGHT,
}

/** 上游 enum class Reason { FIT, EMPTY_TEXT, INVALID_MASK, MASK_TOO_SMALL, NO_FIT }。 */
export enum MangaShapeTextLayoutReason {
  FIT,
  EMPTY_TEXT,
  INVALID_MASK,
  MASK_TOO_SMALL,
  NO_FIT,
}

/** 上游 data class Run(val text: String, val bounds: MangaShapeRect)。 */
export class MangaShapeTextLayoutRun {
  readonly text: string;
  readonly bounds: MangaShapeRect;

  constructor(text: string, bounds: MangaShapeRect) {
    this.text = text;
    this.bounds = bounds;
  }

  clone(): MangaShapeTextLayoutRun {
    return new MangaShapeTextLayoutRun(this.text, this.bounds);
  }

  /** 上游 run.copy(bounds = ...) 的落点。 */
  cloneWithBounds(bounds: MangaShapeRect): MangaShapeTextLayoutRun {
    return new MangaShapeTextLayoutRun(this.text, bounds);
  }
}

/** 上游 data class Result（accepted/reason/orientation/fontSizePx/runs）。 */
export class MangaShapeTextLayoutResult {
  readonly accepted: boolean;
  readonly reason: MangaShapeTextLayoutReason;
  readonly orientation: MangaShapeTextLayoutOrientation;
  readonly fontSizePx: number;
  readonly runs: MangaShapeTextLayoutRun[];

  constructor(accepted: boolean, reason: MangaShapeTextLayoutReason,
    orientation: MangaShapeTextLayoutOrientation, fontSizePx: number, runs: MangaShapeTextLayoutRun[]) {
    this.accepted = accepted;
    this.reason = reason;
    this.orientation = orientation;
    this.fontSizePx = fontSizePx;
    this.runs = runs;
  }

  clone(): MangaShapeTextLayoutResult {
    return new MangaShapeTextLayoutResult(this.accepted, this.reason, this.orientation, this.fontSizePx, this.runs);
  }

  /** 上游 result.copy(runs = ...) 的落点。 */
  cloneWithRuns(runs: MangaShapeTextLayoutRun[]): MangaShapeTextLayoutResult {
    return new MangaShapeTextLayoutResult(this.accepted, this.reason, this.orientation, this.fontSizePx, runs);
  }
}

/** 上游 fun interface TextMeasurer { fun measure(text: String, fontSizePx: Int): Float }。 */
export interface MangaShapeTextMeasurer {
  measure(text: string, fontSizePx: number): number;
}

/** 函数式接口的适配类：new MangaShapeTextMeasurerOf((t, s) => ...)。 */
export class MangaShapeTextMeasurerOf implements MangaShapeTextMeasurer {
  private readonly measurer: (text: string, fontSizePx: number) => number;

  constructor(measurer: (text: string, fontSizePx: number) => number) {
    this.measurer = measurer;
  }

  measure(text: string, fontSizePx: number): number {
    return this.measurer(text, fontSizePx);
  }
}

/** 上游 earliest 私有类型 Pair<Int, Int>（longestTrueInterval 的返回值）。 */
class MangaShapeTextInterval {
  readonly start: number;
  readonly end: number;

  constructor(start: number, end: number) {
    this.start = start;
    this.end = end;
  }
}

export class MangaShapeTextLayout {
  private static readonly HORIZONTAL_LINE_HEIGHT_RATIO: number = 1.22;
  private static readonly VERTICAL_COLUMN_WIDTH_RATIO: number = 1.18;
  private static readonly VERTICAL_CELL_HEIGHT_RATIO: number = 1.12;
  private static readonly SHAPE_INSET_RATIO: number = 0.24;

  private static readonly PROHIBITED_LINE_START: Set<number> = new Set<number>([
    0x3001, 0x3002, 0xff0c, 0xff0e, 0xff01, 0xff1f, 0xff1a, 0xff1b,
    0xff09, 0xff3d, 0xff5d, 0x3009, 0x300b, 0x300d, 0x300f, 0x3011,
    0x3015, 0x3017, 0x3019, 0x301b, 0x201d, 0x2019, 0x2026, 0x30fc,
    0x2c, 0x2e, 0x21, 0x3f, 0x3a, 0x3b, 0x29, 0x5d, 0x7d,
  ]);
  private static readonly PROHIBITED_LINE_END: Set<number> = new Set<number>([
    0xff08, 0xff3b, 0xff5b, 0x3008, 0x300a, 0x300c, 0x300e, 0x3010,
    0x3014, 0x3016, 0x3018, 0x301a, 0x201c, 0x2018, 0x28, 0x5b, 0x7b,
  ]);

  /** Preserve the source's visual anchor when the complete lettering can move safely. */
  static anchor(result: MangaShapeTextLayoutResult, width: number, height: number, mask: boolean[] | null,
    centerX: number, centerY: number): MangaShapeTextLayoutResult {
    if (!result.accepted || result.runs.length === 0) return result;
    let left = result.runs[0].bounds.left;
    let right = result.runs[0].bounds.right;
    let top = result.runs[0].bounds.top;
    let bottom = result.runs[0].bounds.bottom;
    for (let i = 1; i < result.runs.length; i++) {
      const bounds = result.runs[i].bounds;
      if (bounds.left < left) left = bounds.left;
      if (bounds.right > right) right = bounds.right;
      if (bounds.top < top) top = bounds.top;
      if (bounds.bottom > bottom) bottom = bounds.bottom;
    }
    const dx = MangaShapeTextLayout.coerceIn(Math.trunc(centerX - (left + right) / 2), -left, width - right);
    const dy = MangaShapeTextLayout.coerceIn(Math.trunc(centerY - (top + bottom) / 2), -top, height - bottom);
    for (let step = 16; step >= 1; step--) {
      const x = Math.trunc(dx * step / 16);
      const y = Math.trunc(dy * step / 16);
      const moved: MangaShapeTextLayoutRun[] = [];
      for (let i = 0; i < result.runs.length; i++) {
        const run = result.runs[i];
        const bounds = run.bounds;
        moved.push(run.cloneWithBounds(new MangaShapeRect(bounds.left + x, bounds.top + y,
          bounds.right + x, bounds.bottom + y)));
      }
      let fits = true;
      if (mask !== null) {
        for (let i = 0; i < moved.length && fits; i++) {
          const r = moved[i].bounds;
          for (let row = r.top; row < r.bottom && fits; row++) {
            for (let col = r.left; col < r.right; col++) {
              if (!mask[row * width + col]) {
                fits = false;
                break;
              }
            }
          }
        }
      }
      if (fits) return result.cloneWithRuns(moved);
    }
    return result;
  }

  /** 上游 8 参 layout 重载：layout(width,height,mask,text,orientation,min,max,measurer)。 */
  static layout(width: number, height: number, mask: boolean[] | null, text: string,
    orientation: MangaShapeTextLayoutOrientation, minimumFontSizePx: number, maximumFontSizePx: number,
    textMeasurer: MangaShapeTextMeasurer): MangaShapeTextLayoutResult {
    return MangaShapeTextLayout.layoutWithOptions(width, height, mask, text, orientation, minimumFontSizePx,
      maximumFontSizePx, textMeasurer, false, null);
  }

  /** 上游 10 参 layout 重载（preferSingleLine, preferredColumnCount）。 */
  static layoutWithOptions(width: number, height: number, mask: boolean[] | null, text: string,
    orientation: MangaShapeTextLayoutOrientation, minimumFontSizePx: number, maximumFontSizePx: number,
    textMeasurer: MangaShapeTextMeasurer, preferSingleLine: boolean,
    preferredColumnCount: number | null = null): MangaShapeTextLayoutResult {
    if (!(width >= 0 && height >= 0)) throw new Error('width and height must be non-negative');
    if (!(mask === null || mask.length === width * height)) throw new Error('mask size must be width * height');
    if (!(minimumFontSizePx > 0)) throw new Error('minimumFontSizePx must be positive');
    if (!(maximumFontSizePx >= minimumFontSizePx)) {
      throw new Error('maximumFontSizePx must not be smaller than minimumFontSizePx');
    }
    const normalized = MangaShapeTextLayout.normalize(text);
    if (normalized.length === 0) {
      return MangaShapeTextLayout.rejected(MangaShapeTextLayoutReason.EMPTY_TEXT, orientation);
    }
    let maskHasTrue = true;
    if (mask !== null) {
      maskHasTrue = false;
      for (let i = 0; i < mask.length; i++) {
        if (mask[i]) {
          maskHasTrue = true;
          break;
        }
      }
    }
    if (width === 0 || height === 0 || !maskHasTrue) {
      return MangaShapeTextLayout.rejected(MangaShapeTextLayoutReason.INVALID_MASK, orientation);
    }
    if (width < minimumFontSizePx || height < minimumFontSizePx) {
      return MangaShapeTextLayout.rejected(MangaShapeTextLayoutReason.MASK_TOO_SMALL, orientation);
    }
    if (preferSingleLine && orientation === MangaShapeTextLayoutOrientation.HORIZONTAL) {
      for (let size = maximumFontSizePx; size >= minimumFontSizePx; size--) {
        const runs = MangaShapeTextLayout.layoutHorizontal(width, height, mask, normalized, size, textMeasurer, 1);
        if (runs !== null) {
          return new MangaShapeTextLayoutResult(true, MangaShapeTextLayoutReason.FIT, orientation, size, runs);
        }
      }
    }
    if (preferredColumnCount !== null && orientation !== MangaShapeTextLayoutOrientation.HORIZONTAL) {
      if (!(preferredColumnCount >= 1 && preferredColumnCount <= 64)) {
        throw new Error('preferredColumnCount must be in 1..64');
      }
      for (let size = maximumFontSizePx; size >= minimumFontSizePx; size--) {
        const runs = MangaShapeTextLayout.layoutVertical(width, height, mask, normalized, size, orientation,
          preferredColumnCount);
        if (runs !== null) {
          return new MangaShapeTextLayoutResult(true, MangaShapeTextLayoutReason.FIT, orientation, size, runs);
        }
      }
    }
    for (let size = maximumFontSizePx; size >= minimumFontSizePx; size--) {
      let candidate: MangaShapeTextLayoutRun[] | null = null;
      if (orientation === MangaShapeTextLayoutOrientation.HORIZONTAL) {
        candidate = MangaShapeTextLayout.layoutHorizontal(width, height, mask, normalized, size, textMeasurer);
      } else {
        candidate = MangaShapeTextLayout.layoutVertical(width, height, mask, normalized, size, orientation, null);
      }
      if (candidate !== null) {
        return new MangaShapeTextLayoutResult(true, MangaShapeTextLayoutReason.FIT, orientation, size, candidate);
      }
    }
    return MangaShapeTextLayout.rejected(MangaShapeTextLayoutReason.NO_FIT, orientation);
  }

  static respectsKinsoku(lines: string[]): boolean {
    for (let index = 0; index < lines.length; index++) {
      const line = lines[index];
      if (line.length === 0) return false;
      if (index !== 0 && MangaShapeTextLayout.PROHIBITED_LINE_START.has(line.charCodeAt(0))) return false;
      if (index !== lines.length - 1 &&
          MangaShapeTextLayout.PROHIBITED_LINE_END.has(line.charCodeAt(line.length - 1))) return false;
    }
    return true;
  }

  private static layoutHorizontal(width: number, height: number, mask: boolean[] | null, text: string,
    fontSizePx: number, textMeasurer: MangaShapeTextMeasurer,
    lineLimit: number = 2147483647): MangaShapeTextLayoutRun[] | null {
    const lineHeight = Math.max(1, Math.ceil(fontSizePx * MangaShapeTextLayout.HORIZONTAL_LINE_HEIGHT_RATIO));
    const maximumLines = Math.min(Math.floor(height / lineHeight), lineLimit);
    if (maximumLines === 0) return null;
    const clusterList = MangaShapeTextLayout.clusters(text);
    for (let lineCount = 1; lineCount <= maximumLines; lineCount++) {
      const top = Math.floor((height - lineCount * lineHeight) / 2);
      const slots: MangaShapeRect[] = [];
      let slotsComplete = true;
      for (let line = 0; line < lineCount; line++) {
        const slot = MangaShapeTextLayout.horizontalSlot(width, height, mask, top + line * lineHeight,
          top + (line + 1) * lineHeight, Math.ceil(fontSizePx * MangaShapeTextLayout.SHAPE_INSET_RATIO));
        if (slot === null) {
          slotsComplete = false;
          break;
        }
        slots.push(slot);
      }
      if (!slotsComplete) continue;
      const widthsList: number[] = [];
      for (let i = 0; i < slots.length; i++) widthsList.push(slots[i].width);
      const lines = MangaShapeTextLayout.wrapHorizontal(clusterList, widthsList, fontSizePx, textMeasurer);
      if (lines === null) continue;
      if (!MangaShapeTextLayout.respectsKinsoku(lines)) continue;
      const runs: MangaShapeTextLayoutRun[] = [];
      for (let i = 0; i < lines.length; i++) {
        const line = lines[i];
        const slot = slots[i];
        const measuredWidth = Math.min(slot.width, Math.trunc(Math.ceil(textMeasurer.measure(line, fontSizePx))));
        const left = slot.left + Math.floor((slot.width - measuredWidth) / 2);
        runs.push(new MangaShapeTextLayoutRun(line, new MangaShapeRect(left, slot.top, left + measuredWidth,
          slot.bottom)));
      }
      return runs;
    }
    return null;
  }

  private static layoutVertical(width: number, height: number, mask: boolean[] | null, text: string,
    fontSizePx: number, orientation: MangaShapeTextLayoutOrientation,
    preferredColumnCount: number | null = null): MangaShapeTextLayoutRun[] | null {
    const columnWidth = Math.max(1, Math.ceil(fontSizePx * MangaShapeTextLayout.VERTICAL_COLUMN_WIDTH_RATIO));
    const cellHeight = Math.max(1, Math.ceil(fontSizePx * MangaShapeTextLayout.VERTICAL_CELL_HEIGHT_RATIO));
    const maximumColumns = Math.floor(width / columnWidth);
    if (maximumColumns === 0) return null;
    const content: string[] = [];
    const glyphs = mangaVerticalGlyphs(text);
    for (let i = 0; i < glyphs.length; i++) {
      if (!MangaShapeTextLayout.isKotlinBlank(glyphs[i])) content.push(glyphs[i]);
    }
    const columnCounts: number[] = [];
    if (preferredColumnCount !== null) {
      if (preferredColumnCount <= maximumColumns) columnCounts.push(preferredColumnCount);
    } else {
      for (let count = 1; count <= maximumColumns; count++) columnCounts.push(count);
    }
    for (let c = 0; c < columnCounts.length; c++) {
      const columnCount = columnCounts[c];
      const left = Math.floor((width - columnCount * columnWidth) / 2);
      const naturalSlots: MangaShapeRect[] = [];
      let slotsComplete = true;
      for (let column = 0; column < columnCount; column++) {
        const slot = MangaShapeTextLayout.verticalSlot(width, height, mask, left + column * columnWidth,
          left + (column + 1) * columnWidth, Math.ceil(fontSizePx * MangaShapeTextLayout.SHAPE_INSET_RATIO));
        if (slot === null) {
          slotsComplete = false;
          break;
        }
        naturalSlots.push(slot);
      }
      if (!slotsComplete) continue;
      const slots: MangaShapeRect[] = [];
      if (orientation === MangaShapeTextLayoutOrientation.VERTICAL_RIGHT_TO_LEFT) {
        for (let i = naturalSlots.length - 1; i >= 0; i--) slots.push(naturalSlots[i]);
      } else {
        for (let i = 0; i < naturalSlots.length; i++) slots.push(naturalSlots[i]);
      }
      const capacities: number[] = [];
      for (let i = 0; i < slots.length; i++) capacities.push(Math.floor(slots[i].height / cellHeight));
      const columns = MangaShapeTextLayout.wrapVertical(content, capacities);
      if (columns === null) continue;
      if (!MangaShapeTextLayout.respectsKinsoku(columns)) continue;
      const runs: MangaShapeTextLayoutRun[] = [];
      for (let i = 0; i < columns.length; i++) {
        const column = columns[i];
        const slot = slots[i];
        const contentHeight = MangaShapeTextLayout.columnClusters(column).length * cellHeight;
        const top = slot.top + Math.floor((slot.height - contentHeight) / 2);
        runs.push(new MangaShapeTextLayoutRun(column, new MangaShapeRect(slot.left, top, slot.right,
          top + contentHeight)));
      }
      return runs;
    }
    return null;
  }

  private static horizontalSlot(width: number, height: number, mask: boolean[] | null, top: number,
    bottom: number, inset: number): MangaShapeRect | null {
    if (top < 0 || bottom > height || bottom <= top) return null;
    if (mask === null) {
      if (width > inset * 2) return new MangaShapeRect(inset, top, width - inset, bottom);
      return null;
    }
    const valid: boolean[] = new Array<boolean>(width).fill(true);
    for (let y = top; y < bottom; y++) {
      const row = y * width;
      for (let x = 0; x < width; x++) valid[x] = valid[x] && mask[row + x];
    }
    const interval = MangaShapeTextLayout.longestTrueInterval(valid);
    if (interval === null) return null;
    const left = interval.start + inset;
    const right = interval.end - inset;
    if (right > left) return new MangaShapeRect(left, top, right, bottom);
    return null;
  }

  private static verticalSlot(width: number, height: number, mask: boolean[] | null, left: number,
    right: number, inset: number): MangaShapeRect | null {
    if (left < 0 || right > width || right <= left) return null;
    if (mask === null) {
      if (height > inset * 2) return new MangaShapeRect(left, inset, right, height - inset);
      return null;
    }
    const valid: boolean[] = new Array<boolean>(height).fill(true);
    for (let x = left; x < right; x++) {
      for (let y = 0; y < height; y++) valid[y] = valid[y] && mask[y * width + x];
    }
    const interval = MangaShapeTextLayout.longestTrueInterval(valid);
    if (interval === null) return null;
    const top = interval.start + inset;
    const bottom = interval.end - inset;
    if (bottom > top) return new MangaShapeRect(left, top, right, bottom);
    return null;
  }

  private static longestTrueInterval(values: boolean[]): MangaShapeTextInterval | null {
    let bestStart = -1;
    let bestEnd = -1;
    let start = -1;
    for (let index = 0; index <= values.length; index++) {
      const set = index < values.length && values[index];
      if (set && start < 0) start = index;
      if (!set && start >= 0) {
        if (index - start > bestEnd - bestStart) {
          bestStart = start;
          bestEnd = index;
        }
        start = -1;
      }
    }
    if (bestStart >= 0) return new MangaShapeTextInterval(bestStart, bestEnd);
    return null;
  }

  private static wrapHorizontal(clusterList: string[], widthsList: number[], fontSizePx: number,
    textMeasurer: MangaShapeTextMeasurer): string[] | null {
    const output: string[] = [];
    let start = MangaShapeTextLayout.skipSpaces(clusterList, 0);
    for (let w = 0; w < widthsList.length; w++) {
      const lineWidth = widthsList[w];
      if (start >= clusterList.length) continue;
      const measure = (candidate: string): number => textMeasurer.measure(candidate, fontSizePx);
      const end = MangaShapeTextLayout.fittingBreak(clusterList, start, lineWidth, measure);
      if (end <= start) return null;
      const line = mangaKotlinTrim(clusterList.slice(start, end).join(''));
      if (line.length === 0) return null;
      output.push(line);
      start = MangaShapeTextLayout.skipSpaces(clusterList, end);
    }
    if (start >= clusterList.length) return output;
    return null;
  }

  private static wrapVertical(clusterList: string[], capacities: number[]): string[] | null {
    const output: string[] = [];
    let start = 0;
    for (let index = 0; index < capacities.length; index++) {
      const capacity = capacities[index];
      if (start >= clusterList.length) continue;
      if (capacity <= 0) return null;
      const remaining = clusterList.length - start;
      let laterCapacity = 0;
      for (let k = index + 1; k < capacities.length; k++) laterCapacity += capacities[k];
      const minimumTake = Math.max(1, remaining - laterCapacity);
      const maximumTake = Math.min(remaining, capacity);
      if (minimumTake > maximumTake) return null;
      const ideal = MangaShapeTextLayout.coerceIn(
        Math.trunc(Math.ceil(remaining / (capacities.length - index))), minimumTake, maximumTake);
      let end = -1;
      let bestDistance = -1;
      for (let take = minimumTake; take <= maximumTake; take++) {
        if (!MangaShapeTextLayout.canBreak(clusterList, start + take, false)) continue;
        const distance = Math.abs(take - ideal);
        if (bestDistance < 0 || distance < bestDistance) {
          bestDistance = distance;
          end = start + take;
        }
      }
      if (end < 0) end = start + maximumTake;
      if (end < clusterList.length) {
        let preferred = -1;
        for (let candidate = end; candidate >= start + 1; candidate--) {
          if (MangaShapeTextLayout.canBreak(clusterList, candidate, false)) {
            preferred = candidate;
            break;
          }
        }
        if (preferred >= 0) end = preferred;
      }
      if (end <= start) return null;
      output.push(clusterList.slice(start, end).join(''));
      start = end;
    }
    if (start >= clusterList.length) return output;
    return null;
  }

  private static fittingBreak(clusterList: string[], start: number, maximumWidth: number,
    measure: (candidate: string) => number): number {
    let end = start;
    let lastBreak = -1;
    while (end < clusterList.length) {
      const candidateEnd = end + 1;
      const candidate = mangaKotlinTrimEnd(clusterList.slice(start, candidateEnd).join(''));
      if (candidate.length > 0 && measure(candidate) > maximumWidth) break;
      end = candidateEnd;
      if (MangaShapeTextLayout.canBreak(clusterList, end, false)) lastBreak = end;
    }
    if (end === clusterList.length) return end;
    if (lastBreak > start) return lastBreak;
    if (end <= start) return start;
    let hardBreak = end;
    // An overlong word may break at a grapheme boundary. Word-boundary preference must
    // not turn an otherwise fitting word into one letter per row.
    while (hardBreak > start && !MangaShapeTextLayout.canBreak(clusterList, hardBreak, true)) hardBreak--;
    return hardBreak;
  }

  private static canBreak(clusterList: string[], position: number, allowInsideWord: boolean = false): boolean {
    if (position <= 0 || position >= clusterList.length) return true;
    const before = clusterList[position - 1];
    const after = clusterList[position];
    if (MangaShapeTextLayout.isKotlinBlank(before)) return true;
    if (MangaShapeTextLayout.PROHIBITED_LINE_END.has(before.charCodeAt(before.length - 1))) return false;
    if (MangaShapeTextLayout.PROHIBITED_LINE_START.has(after.charCodeAt(0))) return false;
    if (before === '-' || before === '—') return true;
    if (!allowInsideWord && MangaShapeTextLayout.isAsciiWord(before) &&
        MangaShapeTextLayout.isAsciiWord(after)) return false;
    return true;
  }

  private static skipSpaces(clusterList: string[], start: number): number {
    let index = start;
    while (index < clusterList.length && MangaShapeTextLayout.isKotlinBlank(clusterList[index])) index++;
    return index;
  }

  static normalize(text: string): string {
    let replaced = '';
    let cursor = 0;
    const pattern = new RegExp('[\\t ]*[\\r\\n]+[\\t ]*', 'g');
    let match = pattern.exec(text);
    while (match !== null) {
      const offset = match.index;
      replaced += text.substring(cursor, offset);
      const before = offset > 0 ? mangaCodePointBefore(text, offset) : null;
      const afterIndex = offset + match[0].length;
      const after = afterIndex < text.length ? mangaCodePointAt(text, afterIndex) : null;
      // OCR/translation line breaks are layout hints, not spaces in Chinese or Japanese.
      // Retain a separator for Latin and other scripts whose words need one.
      replaced += (mangaIsUnspacedScript(before) || mangaIsUnspacedScript(after)) ? '' : ' ';
      cursor = afterIndex;
      match = pattern.exec(text);
    }
    replaced += text.substring(cursor);
    const collapsed = replaced.replace(new RegExp('[ \\t\\n\\x0B\\f\\r]+', 'g'), ' ');
    return mangaKotlinTrim(collapsed);
  }

  private static clusters(text: string): string[] {
    return mangaTextClusters(text);
  }

  private static columnClusters(text: string): string[] {
    return mangaVerticalGlyphs(text);
  }

  private static isAsciiWord(value: string): boolean {
    if (value.length !== 1) return false;
    const code = value.charCodeAt(0);
    if (code >= 128) return false;
    const digit = code >= 48 && code <= 57;
    const upper = code >= 65 && code <= 90;
    const lower = code >= 97 && code <= 122;
    return digit || upper || lower || code === 95;
  }

  private static isKotlinBlank(value: string): boolean {
    return mangaKotlinIsBlank(value);
  }

  private static coerceIn(value: number, minimum: number, maximum: number): number {
    if (minimum > maximum) {
      throw new Error('Cannot coerce value to an empty range: maximum ' + maximum + ' is less than minimum ' +
        minimum + '.');
    }
    if (value < minimum) return minimum;
    if (value > maximum) return maximum;
    return value;
  }

  private static rejected(reason: MangaShapeTextLayoutReason,
    orientation: MangaShapeTextLayoutOrientation): MangaShapeTextLayoutResult {
    return new MangaShapeTextLayoutResult(false, reason, orientation, 0, []);
  }
}

/** TODO(symbol: mangaVerticalGlyphs) 上游 MangaVerticalGlyphs.kt:10 的 1:1 内联副本（句点三连合成一格）。 */
function mangaVerticalGlyphs(text: string): string[] {
  const result = mangaTextClusters(text);
  const output: string[] = [];
  let index = 0;
  while (index < result.length) {
    const value = result[index];
    if ((value === '.' || value === '．') && index + 2 < result.length &&
        result[index + 1] === value && result[index + 2] === value) {
      output.push(value.repeat(3));
      index += 3;
    } else {
      output.push(value);
      index++;
    }
  }
  return output;
}

/** TODO(symbol: Character.codePointAt) java.lang.Character.codePointAt(text, index) 的真实现（UTF-16 代理对）。 */
function mangaCodePointAt(text: string, index: number): number {
  const first = text.charCodeAt(index);
  if (first >= 0xd800 && first <= 0xdbff && index + 1 < text.length) {
    const second = text.charCodeAt(index + 1);
    if (second >= 0xdc00 && second <= 0xdfff) {
      return (first - 0xd800) * 0x400 + second - 0xdc00 + 0x10000;
    }
  }
  return first;
}

/** TODO(symbol: Character.codePointBefore) java.lang.Character.codePointBefore(text, index) 的真实现。 */
function mangaCodePointBefore(text: string, index: number): number {
  const last = text.charCodeAt(index - 1);
  if (last >= 0xdc00 && last <= 0xdfff && index - 2 >= 0) {
    const first = text.charCodeAt(index - 2);
    if (first >= 0xd800 && first <= 0xdbff) {
      return (first - 0xd800) * 0x400 + last - 0xdc00 + 0x10000;
    }
  }
  return last;
}

/** TODO(symbol: Kotlin Char.isWhitespace) = Character.isWhitespace：三个非断空格（A0/2007/202F）不算空白。 */
function mangaIsKotlinWhitespace(code: number): boolean {
  if (code === 0x20 || (code >= 0x09 && code <= 0x0d) || (code >= 0x1c && code <= 0x1f)) return true;
  if (code === 0x1680) return true;
  if (code >= 0x2000 && code <= 0x2006) return true;
  if (code >= 0x2008 && code <= 0x200a) return true;
  if (code === 0x2028 || code === 0x2029) return true;
  if (code === 0x205f || code === 0x3000) return true;
  return false;
}

/** TODO(symbol: Kotlin String.isBlank) 上游 isBlank()：所有 Char.isWhitespace。 */
function mangaKotlinIsBlank(value: string): boolean {
  for (let i = 0; i < value.length; i++) {
    if (!mangaIsKotlinWhitespace(value.charCodeAt(i))) return false;
  }
  return true;
}

/** TODO(symbol: Kotlin String.trim) 上游 trim()：去首尾 isWhitespace 字符。 */
function mangaKotlinTrim(value: string): string {
  let start = 0;
  let end = value.length;
  while (start < end && mangaIsKotlinWhitespace(value.charCodeAt(start))) start++;
  while (end > start && mangaIsKotlinWhitespace(value.charCodeAt(end - 1))) end--;
  return value.substring(start, end);
}

/** TODO(symbol: Kotlin String.trimEnd) 上游 trimEnd()：去尾部 isWhitespace 字符。 */
function mangaKotlinTrimEnd(value: string): string {
  let end = value.length;
  while (end > 0 && mangaIsKotlinWhitespace(value.charCodeAt(end - 1))) end--;
  return value.substring(0, end);
}

/**
 * TODO(symbol: Unicode 属性表) 下面五张码位区间表由 Node 的 ICU（Intl.Segmenter + Unicode 属性正则）实测生成，
 * 不是手抄常量；重算命令与判据见文件末 NOTE。扁平存放 [start0, end0, start1, end1, ...]，升序，二分查找判定。
 * - MANGA_GRAPHEME_JOINS_PREV：UAX#29 GB9/GB9a "不在 Extend/ZWJ 前断行"（实测 a+cp 同簇）。
 * - MANGA_GRAPHEME_PREPEND：GB9b Prepend（实测 cp+a 同簇）。
 * - MANGA_GRAPHEME_CONTROL：GCB=Control（含 Cc/Cf/Zl/Zp），GB4/GB5 其后不吸收组合符号（实测 cp+U+0301 不同簇）。
 * - MANGA_EXTENDED_PICTOGRAPHIC：GB11 用的 \p{Extended_Pictographic}。
 * - MANGA_UNSPACED_SCRIPT：\p{Script=Han}|\p{Script=Hiragana}|\p{Script=Katakana}，即上游 isUnspacedScript 判定的三个脚本。
 */
const MANGA_GRAPHEME_JOINS_PREV: number[] = [
    768, 879, 1155, 1161, 1425, 1469, 1471, 1471, 1473, 1474, 1476, 1477,
    1479, 1479, 1552, 1562, 1611, 1631, 1648, 1648, 1750, 1756, 1759, 1764,
    1767, 1768, 1770, 1773, 1809, 1809, 1840, 1866, 1958, 1968, 2027, 2035,
    2045, 2045, 2070, 2073, 2075, 2083, 2085, 2087, 2089, 2093, 2137, 2139,
    2199, 2207, 2250, 2273, 2275, 2307, 2362, 2364, 2366, 2383, 2385, 2391,
    2402, 2403, 2433, 2435, 2492, 2492, 2494, 2500, 2503, 2504, 2507, 2509,
    2519, 2519, 2530, 2531, 2558, 2558, 2561, 2563, 2620, 2620, 2622, 2626,
    2631, 2632, 2635, 2637, 2641, 2641, 2672, 2673, 2677, 2677, 2689, 2691,
    2748, 2748, 2750, 2757, 2759, 2761, 2763, 2765, 2786, 2787, 2810, 2815,
    2817, 2819, 2876, 2876, 2878, 2884, 2887, 2888, 2891, 2893, 2901, 2903,
    2914, 2915, 2946, 2946, 3006, 3010, 3014, 3016, 3018, 3021, 3031, 3031,
    3072, 3076, 3132, 3132, 3134, 3140, 3142, 3144, 3146, 3149, 3157, 3158,
    3170, 3171, 3201, 3203, 3260, 3260, 3262, 3268, 3270, 3272, 3274, 3277,
    3285, 3286, 3298, 3299, 3315, 3315, 3328, 3331, 3387, 3388, 3390, 3396,
    3398, 3400, 3402, 3405, 3415, 3415, 3426, 3427, 3457, 3459, 3530, 3530,
    3535, 3540, 3542, 3542, 3544, 3551, 3570, 3571, 3633, 3633, 3635, 3642,
    3655, 3662, 3761, 3761, 3763, 3772, 3784, 3790, 3864, 3865, 3893, 3893,
    3895, 3895, 3897, 3897, 3902, 3903, 3953, 3972, 3974, 3975, 3981, 3991,
    3993, 4028, 4038, 4038, 4141, 4151, 4153, 4158, 4182, 4185, 4190, 4192,
    4209, 4212, 4226, 4226, 4228, 4230, 4237, 4237, 4253, 4253, 4957, 4959,
    5906, 5909, 5938, 5940, 5970, 5971, 6002, 6003, 6068, 6099, 6109, 6109,
    6155, 6157, 6159, 6159, 6277, 6278, 6313, 6313, 6432, 6443, 6448, 6459,
    6679, 6683, 6741, 6750, 6752, 6752, 6754, 6754, 6757, 6780, 6783, 6783,
    6832, 6877, 6880, 6891, 6912, 6916, 6964, 6980, 7019, 7027, 7040, 7042,
    7073, 7085, 7142, 7155, 7204, 7223, 7376, 7378, 7380, 7400, 7405, 7405,
    7412, 7412, 7415, 7417, 7616, 7679, 8204, 8205, 8400, 8432, 11503, 11505,
    11647, 11647, 11744, 11775, 12330, 12335, 12441, 12442, 42607, 42610, 42612, 42621,
    42654, 42655, 42736, 42737, 43010, 43010, 43014, 43014, 43019, 43019, 43043, 43047,
    43052, 43052, 43136, 43137, 43188, 43205, 43232, 43249, 43263, 43263, 43302, 43309,
    43335, 43347, 43392, 43395, 43443, 43456, 43493, 43493, 43561, 43574, 43587, 43587,
    43596, 43597, 43644, 43644, 43696, 43696, 43698, 43700, 43703, 43704, 43710, 43711,
    43713, 43713, 43755, 43759, 43765, 43766, 44003, 44010, 44012, 44013, 64286, 64286,
    65024, 65039, 65056, 65071, 65438, 65439, 66045, 66045, 66272, 66272, 66422, 66426,
    68097, 68099, 68101, 68102, 68108, 68111, 68152, 68154, 68159, 68159, 68325, 68326,
    68900, 68903, 68969, 68973, 69291, 69292, 69370, 69375, 69446, 69456, 69506, 69509,
    69632, 69634, 69688, 69702, 69744, 69744, 69747, 69748, 69759, 69762, 69808, 69818,
    69826, 69826, 69888, 69890, 69927, 69940, 69957, 69958, 70003, 70003, 70016, 70018,
    70067, 70080, 70089, 70092, 70094, 70095, 70188, 70199, 70206, 70206, 70209, 70209,
    70367, 70378, 70400, 70403, 70459, 70460, 70462, 70468, 70471, 70472, 70475, 70477,
    70487, 70487, 70498, 70499, 70502, 70508, 70512, 70516, 70584, 70592, 70594, 70594,
    70597, 70597, 70599, 70602, 70604, 70608, 70610, 70610, 70625, 70626, 70709, 70726,
    70750, 70750, 70832, 70851, 71087, 71093, 71096, 71104, 71132, 71133, 71216, 71232,
    71339, 71351, 71453, 71455, 71458, 71467, 71724, 71738, 71984, 71989, 71991, 71992,
    71995, 71998, 72000, 72000, 72002, 72003, 72145, 72151, 72154, 72160, 72164, 72164,
    72193, 72202, 72243, 72249, 72251, 72254, 72263, 72263, 72273, 72283, 72330, 72345,
    72544, 72551, 72751, 72758, 72760, 72767, 72850, 72871, 72873, 72886, 73009, 73014,
    73018, 73018, 73020, 73021, 73023, 73029, 73031, 73031, 73098, 73102, 73104, 73105,
    73107, 73111, 73459, 73462, 73472, 73473, 73475, 73475, 73524, 73530, 73534, 73538,
    73562, 73562, 78912, 78912, 78919, 78933, 90398, 90415, 92912, 92916, 92976, 92982,
    94031, 94031, 94033, 94087, 94095, 94098, 94180, 94180, 94192, 94193, 113821, 113822,
    118528, 118573, 118576, 118598, 119141, 119145, 119149, 119154, 119163, 119170, 119173, 119179,
    119210, 119213, 119362, 119364, 121344, 121398, 121403, 121452, 121461, 121461, 121476, 121476,
    121499, 121503, 121505, 121519, 122880, 122886, 122888, 122904, 122907, 122913, 122915, 122916,
    122918, 122922, 123023, 123023, 123184, 123190, 123566, 123566, 123628, 123631, 124140, 124143,
    124398, 124399, 124643, 124643, 124646, 124646, 124654, 124655, 124661, 124661, 125136, 125142,
    125252, 125258, 127995, 127999, 917536, 917631, 917760, 917999,
];
const MANGA_GRAPHEME_PREPEND: number[] = [
    1536, 1541, 1757, 1757, 1807, 1807, 2192, 2193, 2274, 2274, 3406, 3406,
    69821, 69821, 69837, 69837, 70082, 70083, 70609, 70609, 71999, 71999, 72001, 72001,
    72324, 72329, 73030, 73030, 73474, 73474,
];
const MANGA_GRAPHEME_CONTROL: number[] = [
    0, 31, 127, 159, 173, 173, 1564, 1564, 6158, 6158, 8203, 8203,
    8206, 8207, 8232, 8238, 8288, 8303, 65279, 65279, 65520, 65531, 78896, 78911,
    113824, 113827, 119155, 119162, 917504, 917535, 917632, 917759, 918000, 921599,
];
const MANGA_EXTENDED_PICTOGRAPHIC: number[] = [
    169, 169, 174, 174, 8252, 8252, 8265, 8265, 8482, 8482, 8505, 8505,
    8596, 8601, 8617, 8618, 8986, 8987, 9000, 9000, 9167, 9167, 9193, 9203,
    9208, 9210, 9410, 9410, 9642, 9643, 9654, 9654, 9664, 9664, 9723, 9726,
    9728, 9732, 9742, 9742, 9745, 9745, 9748, 9749, 9752, 9752, 9757, 9757,
    9760, 9760, 9762, 9763, 9766, 9766, 9770, 9770, 9774, 9775, 9784, 9786,
    9792, 9792, 9794, 9794, 9800, 9811, 9823, 9824, 9827, 9827, 9829, 9830,
    9832, 9832, 9851, 9851, 9854, 9855, 9874, 9879, 9881, 9881, 9883, 9884,
    9888, 9889, 9895, 9895, 9898, 9899, 9904, 9905, 9917, 9918, 9924, 9925,
    9928, 9928, 9934, 9935, 9937, 9937, 9939, 9940, 9961, 9962, 9968, 9973,
    9975, 9978, 9981, 9981, 9986, 9986, 9989, 9989, 9992, 9997, 9999, 9999,
    10002, 10002, 10004, 10004, 10006, 10006, 10013, 10013, 10017, 10017, 10024, 10024,
    10035, 10036, 10052, 10052, 10055, 10055, 10060, 10060, 10062, 10062, 10067, 10069,
    10071, 10071, 10083, 10084, 10133, 10135, 10145, 10145, 10160, 10160, 10175, 10175,
    10548, 10549, 11013, 11015, 11035, 11036, 11088, 11088, 11093, 11093, 12336, 12336,
    12349, 12349, 12951, 12951, 12953, 12953, 126980, 126980, 127020, 127023, 127124, 127135,
    127151, 127152, 127168, 127168, 127183, 127184, 127222, 127231, 127344, 127345, 127358, 127359,
    127374, 127374, 127377, 127386, 127406, 127461, 127489, 127503, 127514, 127514, 127535, 127535,
    127538, 127546, 127548, 127551, 127561, 127583, 127590, 127777, 127780, 127891, 127894, 127895,
    127897, 127899, 127902, 127984, 127987, 127989, 127991, 127994, 128000, 128253, 128255, 128317,
    128329, 128334, 128336, 128359, 128367, 128368, 128371, 128378, 128391, 128391, 128394, 128397,
    128400, 128400, 128405, 128406, 128420, 128421, 128424, 128424, 128433, 128434, 128444, 128444,
    128450, 128452, 128465, 128467, 128476, 128478, 128481, 128481, 128483, 128483, 128488, 128488,
    128495, 128495, 128499, 128499, 128506, 128591, 128640, 128709, 128715, 128722, 128725, 128741,
    128745, 128745, 128747, 128752, 128755, 128767, 128986, 129023, 129036, 129039, 129096, 129103,
    129114, 129119, 129160, 129167, 129198, 129199, 129212, 129215, 129218, 129231, 129241, 129279,
    129292, 129338, 129340, 129349, 129351, 129535, 129624, 129631, 129646, 129791, 130048, 131069,
];
const MANGA_UNSPACED_SCRIPT: number[] = [
    11904, 11929, 11931, 12019, 12032, 12245, 12293, 12293, 12295, 12295, 12321, 12329,
    12344, 12347, 12353, 12438, 12445, 12447, 12449, 12538, 12541, 12543, 12784, 12799,
    13008, 13054, 13056, 13143, 13312, 19903, 19968, 40959, 63744, 64109, 64112, 64217,
    65382, 65391, 65393, 65437, 94178, 94179, 94192, 94198, 110576, 110579, 110581, 110587,
    110589, 110590, 110592, 110592, 110593, 110879, 110880, 110882, 110898, 110898, 110928, 110930,
    110933, 110933, 110948, 110951, 127488, 127488, 131072, 173791, 173824, 178205, 178208, 183981,
    183984, 191456, 191472, 192093, 194560, 195101, 196608, 201546, 201552, 210041,
];

/** 扁平升序区间表的二分查找。 */
function mangaRangeHas(ranges: number[], codePoint: number): boolean {
  let low = 0;
  let high = Math.floor(ranges.length / 2) - 1;
  while (low <= high) {
    const middle = Math.floor((low + high) / 2);
    const start = ranges[middle * 2];
    const end = ranges[middle * 2 + 1];
    if (codePoint < start) {
      high = middle - 1;
    } else if (codePoint > end) {
      low = middle + 1;
    } else {
      return true;
    }
  }
  return false;
}

/** TODO(symbol: Character.UnicodeScript) 上游 isUnspacedScript 只判 HAN / HIRAGANA / KATAKANA 三个脚本。 */
function mangaIsUnspacedScript(codePoint: number | null): boolean {
  if (codePoint === null) return false;
  return mangaRangeHas(MANGA_UNSPACED_SCRIPT, codePoint);
}

/** TODO(symbol: BreakIterator) 码位宽度：UTF-16 代理对占 2 个 code unit。 */
function mangaCodePointWidth(codePoint: number): number {
  return codePoint >= 0x10000 ? 2 : 1;
}

/** TODO(symbol: BreakIterator) UAX#29 Extend/SpacingMark：本簇应先吸收该码位再断行。 */
function mangaIsGraphemeExtend(codePoint: number): boolean {
  return mangaRangeHas(MANGA_GRAPHEME_JOINS_PREV, codePoint);
}

/** TODO(symbol: BreakIterator) UAX#29 Prepend（GB9b）：该码位与其后的字符合成一簇。 */
function mangaIsPrepend(codePoint: number): boolean {
  return mangaRangeHas(MANGA_GRAPHEME_PREPEND, codePoint);
}

/** TODO(symbol: BreakIterator) GCB=Control（GB4/GB5）：其后再组合符号也必须断开。 */
function mangaIsControlBase(codePoint: number): boolean {
  return mangaRangeHas(MANGA_GRAPHEME_CONTROL, codePoint);
}

/** TODO(symbol: BreakIterator) UAX#29 Extended_Pictographic（GB11 的 emoji ZWJ 序列判据）。 */
function mangaIsExtendedPictographic(codePoint: number): boolean {
  return mangaRangeHas(MANGA_EXTENDED_PICTOGRAPHIC, codePoint);
}

/** TODO(symbol: BreakIterator) Hangul 前导字母（L）。 */
function mangaIsHangulLeading(codePoint: number): boolean {
  if (codePoint >= 0x1100 && codePoint <= 0x115f) return true;
  if (codePoint >= 0xa960 && codePoint <= 0xa97c) return true;
  return false;
}

/** TODO(symbol: BreakIterator) Hangul 元音字母（V）。 */
function mangaIsHangulVowel(codePoint: number): boolean {
  if (codePoint >= 0x1160 && codePoint <= 0x11a7) return true;
  if (codePoint >= 0xd7b0 && codePoint <= 0xd7c6) return true;
  return false;
}

/** TODO(symbol: BreakIterator) Hangul 终声字母（T）。 */
function mangaIsHangulTrailing(codePoint: number): boolean {
  if (codePoint >= 0x11a8 && codePoint <= 0x11ff) return true;
  if (codePoint >= 0xd7cb && codePoint <= 0xd7fb) return true;
  return false;
}

/** TODO(symbol: BreakIterator) Hangul 预组合音节（LV / LVT）。 */
function mangaIsHangulSyllable(codePoint: number): boolean {
  return codePoint >= 0xac00 && codePoint <= 0xd7a3;
}

/** TODO(symbol: BreakIterator) Hangul 字素簇类别：L / V / T / LV / LVT（非 Hangul 返回空串）。 */
function mangaHangulClass(codePoint: number): string {
  if (mangaIsHangulLeading(codePoint)) return 'L';
  if (mangaIsHangulVowel(codePoint)) return 'V';
  if (mangaIsHangulTrailing(codePoint)) return 'T';
  if (mangaIsHangulSyllable(codePoint)) return (codePoint - 0xac00) % 28 === 0 ? 'LV' : 'LVT';
  return '';
}

/** TODO(symbol: BreakIterator) UAX#29 GB6/GB7/GB8：Hangul L/V/T/预组合音节的序列不断行。 */
function mangaHangulAbsorb(text: string, end: number, codePoint: number): number {
  let cursor = end;
  let lastClass = mangaHangulClass(codePoint);
  while (cursor < text.length) {
    const next = mangaCodePointAt(text, cursor);
    const nextClass = mangaHangulClass(next);
    const joins = (lastClass === 'L' && (nextClass === 'L' || nextClass === 'V' ||
        nextClass === 'LV' || nextClass === 'LVT')) ||
      ((lastClass === 'V' || lastClass === 'LV') && (nextClass === 'V' || nextClass === 'T')) ||
      ((lastClass === 'T' || lastClass === 'LVT') && nextClass === 'T');
    if (!joins) break;
    cursor += mangaCodePointWidth(next);
    lastClass = nextClass;
  }
  return cursor;
}

/** TODO(symbol: BreakIterator) 区域指示符（成对构成一面旗帜，GB12/GB13）。 */
function mangaIsRegionalIndicator(codePoint: number): boolean {
  return codePoint >= 0x1f1e6 && codePoint <= 0x1f1ff;
}

/**
 * TODO(symbol: BreakIterator.getCharacterInstance) UAX#29 扩展字素簇的替身，替代 java.text.BreakIterator
 * 的 character instance。判定顺序：CRLF -> 该码位作为基字的序列规则（区域指示符成对 / Hangul L/V/T）
 * -> Prepend 串联（被吸收的字符仍按自身类别继续成簇）-> Extend/SpacingMark 吸收 -> GB11 emoji ZWJ
 * （前缀必须是 EP Extend*，ZWJ 未接上 EP 时前缀失效）-> GCB=Control 的基字不吸收组合符号。
 */
/** 上游 BreakIterator 对"该码位作为簇基字"时的成簇规则：区域指示符成对、Hangul 序列。 */
function mangaTextAbsorbSequence(text: string, end: number, codePoint: number): number {
  let cursor = end;
  if (mangaIsRegionalIndicator(codePoint)) {
    if (cursor < text.length) {
      const next = mangaCodePointAt(text, cursor);
      if (mangaIsRegionalIndicator(next)) cursor += mangaCodePointWidth(next);
    }
  } else if (mangaHangulClass(codePoint) !== '') {
    cursor = mangaHangulAbsorb(text, cursor, codePoint);
  }
  return cursor;
}

function mangaTextClusters(text: string): string[] {
  const output: string[] = [];
  let index = 0;
  while (index < text.length) {
    const code = mangaCodePointAt(text, index);
    let end = index + mangaCodePointWidth(code);
    if (code === 0x0d && end < text.length && text.charCodeAt(end) === 0x0a) end += 1;
    end = mangaTextAbsorbSequence(text, end, code);
    let lastIsPictographic = mangaIsExtendedPictographic(code);
    let pendingPrepend = mangaIsPrepend(code);
    // GCB=Control 的基字（GB4/GB5）之后必须先断开，不吸收任何组合符号。
    if (!mangaIsControlBase(code)) {
      while (end < text.length) {
        const next = mangaCodePointAt(text, end);
        const width = mangaCodePointWidth(next);
        if (pendingPrepend) {
          // GB9b Prepend × 任意字符（GB5 的 Control 前必断优先），Prepend 可连续串联；
          // 被吸收的字符仍按自身类别继续成簇（例如 Prepend + 区域指示符成对）。
          if (mangaIsControlBase(next)) break;
          end += width;
          end = mangaTextAbsorbSequence(text, end, next);
          pendingPrepend = mangaIsPrepend(next);
          lastIsPictographic = mangaIsExtendedPictographic(next);
          continue;
        }
        if (next === 0x200d) {
          // GB9 不在 ZWJ 前断行；GB11 只在 "EP Extend* ZWJ × EP" 时继续吸收。
          end += width;
          let joinedPictographic = false;
          if (lastIsPictographic && end < text.length) {
            const joined = mangaCodePointAt(text, end);
            if (mangaIsExtendedPictographic(joined)) {
              end += mangaCodePointWidth(joined);
              joinedPictographic = true;
            }
          }
          // ZWJ 本身既不是 Extend 也不是 EP：未接上 EP 时前缀失效，后续 ZWJ 不得再靠旧 EP 成立。
          lastIsPictographic = joinedPictographic;
          continue;
        }
        if (mangaIsGraphemeExtend(next)) {
          end += width;
          continue;
        }
        break;
      }
    }
    output.push(text.substring(index, end));
    index = end;
  }
  return output;
}
/*
 * NOTE(C 类平台替身，可证范围 / 失效范围)
 * - BreakIterator.getCharacterInstance（UAX#29 字素簇）：mangaTextClusters 是该规则在 ArkTS 的重写；字形分类
 *   不用手抄常量，而用 Node ICU 逐码位实测生成的五张码位区间表（Extend/SpacingMark、Prepend、GCB=Control、
 *   Extended_Pictographic、Han/Hiragana/Katakana），重算方法见下方 REPRO。
 *   可证（已复算 0 差异）：全部 1,112,064 个非代理码位 × 三种拼法（单字符 / 'a'+cp / cp+'a'）逐码位对照；
 *   30,000 条随机混合串；池内 2,401 对两两拼接；另含 CRLF、Prepend 串、Hangul 组合、emoji ZWJ 家族、区域
 *   指示符成对的定向用例。对照物 = Intl.Segmenter（ICU 的 UAX#29 实现，与 java.text.BreakIterator 同源）。
 *   失效：ICU 版本迁移（本表来自 Node 26 / ICU 77 级别）后，新版新增的 Extend/Prepend 码位在重算表之前失效；
 *   GB11 若上游 ICU 采用更旧的变体（不把 Extend* 计入 ZWJ 前缀）则会有一处分歧，实测未出现。
 *   REPRO：node .tmp-work/ink-oracle/gen-tables.cjs（生成 tables.json）→ node .tmp-work/ink-oracle/splice.cjs。
 * - Character.UnicodeScript(HAN/HIRAGANA/KATAKANA)：区段表由 \\p{Script=...} 全码位扫描生成（21 + 6 + 14 个区间），
 *   与 Unicode 属性逐码位一致，不再是按区块手写的近似。
 * - Kotlin Char.isWhitespace：mangaIsKotlinWhitespace 已按 Java 口径排除 A0/2007/202F 三个非断空格，逐位等价。
 * - Kotlin Float 单精度 -> ArkTS number 双精度：只影响 anchor() 的 centerX/centerY 与比率乘法在 1 ulp 边界的截断，
 *   布局尺寸为整像素，实测不产生差异。
 */