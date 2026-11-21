// Kotlin 源: .refs/pag-exp/src/style/ReaderBackgroundBounds.kt
//
// 约定同 model/ReaderPage.ts。Kotlin 用 Triple<Int, Float, Float> 当边框合并键（结构相等），
// 这里用三元素只读元组 + 逐项比较保持同一语义。

import type { ReaderElementText, ReaderRect } from "../model/ReaderPage.ts";
import { ReaderRect as ReaderRectClass } from "../model/ReaderPage.ts";

/** ReaderBackgroundBand 的构造参数。 */
export interface ReaderBackgroundBandOptions {
  fillColorArgb: number | null;
  bounds: ReaderRect;
  borderColorArgb?: number | null;
  borderWidthPx?: number;
  borderRadiusPx?: number;
}

/** ReaderBackgroundBand 的 copy 补丁（语义等同 Partial<ReaderBackgroundBand>，全部字段可选）。 */
export interface ReaderBackgroundBandPatch {
  fillColorArgb?: number | null;
  bounds?: ReaderRect;
  borderColorArgb?: number | null;
  borderWidthPx?: number;
  borderRadiusPx?: number;
}

/**
 * 一条合并后的背景色带：填充色可空（只描边不铺色的边框带），边框三件套只在
 * borderColorArgb 非空时参与绘制。
 */
export class ReaderBackgroundBand {
  readonly fillColorArgb: number | null;
  readonly bounds: ReaderRect;
  readonly borderColorArgb: number | null;
  readonly borderWidthPx: number;
  readonly borderRadiusPx: number;

  constructor(options: ReaderBackgroundBandOptions) {
    this.fillColorArgb = options.fillColorArgb;
    this.bounds = options.bounds;
    this.borderColorArgb = options.borderColorArgb !== undefined ? options.borderColorArgb : null;
    this.borderWidthPx = options.borderWidthPx ?? 0;
    this.borderRadiusPx = options.borderRadiusPx ?? 0;
  }

  copy(patch: ReaderBackgroundBandPatch): ReaderBackgroundBand {
    return new ReaderBackgroundBand({
      fillColorArgb: patch.fillColorArgb !== undefined ? patch.fillColorArgb : this.fillColorArgb,
      bounds: patch.bounds ?? this.bounds,
      borderColorArgb: patch.borderColorArgb !== undefined ? patch.borderColorArgb : this.borderColorArgb,
      borderWidthPx: patch.borderWidthPx ?? this.borderWidthPx,
      borderRadiusPx: patch.borderRadiusPx ?? this.borderRadiusPx,
    });
  }
}

/** 边框三件套合并键：颜色、粗细、圆角任意一项不同就是两条带。 */
type BorderKey = readonly [number, number, number] | null;

function bandBorder(band: ReaderBackgroundBand): BorderKey {
  return band.borderColorArgb !== null
    ? [band.borderColorArgb, band.borderWidthPx, band.borderRadiusPx]
    : null;
}

function borderEquals(left: BorderKey, right: BorderKey): boolean {
  if (left === null || right === null) return left === right;
  return left[0] === right[0] && left[1] === right[1] && left[2] === right[2];
}

function coerceIn(value: number, minimum: number, maximum: number): number {
  if (value < minimum) return minimum;
  if (value > maximum) return maximum;
  return value;
}

/**
 * Joins sequential same-color background boxes on the same visual line into one continuous band.
 * 带背景图的那一列只画图、不铺色，同时也是一道隔断。
 */
export function mergeBackgroundBounds(
  elements: ReaderElementText[],
  minimumLineOverlap: number = 0.5,
): ReaderBackgroundBand[] {
  if (elements.length === 0) return [];
  const bands: ReaderBackgroundBand[] = [];
  let brokenByImage = false;
  for (const element of elements) {
    if (element.style.backgroundImage !== null) {
      brokenByImage = true;
      continue;
    }
    const colorArgb = element.style.backgroundArgb;
    const border: BorderKey = element.style.borderWidthPx > 0 && element.style.borderColorArgb !== null
      ? [element.style.borderColorArgb, element.style.borderWidthPx, element.style.borderRadiusPx]
      : null;
    if (colorArgb === null && border === null) continue;
    const rect = element.bounds;
    const lastBand = bands.length > 0 ? bands[bands.length - 1] : null;
    const previous = brokenByImage ? null : lastBand;
    brokenByImage = false;
    const verticalOverlap = previous !== null
      ? Math.max(
        Math.min(previous.bounds.bottom, rect.bottom) - Math.max(previous.bounds.top, rect.top),
        0,
      )
      : 0;
    const sameLine = previous !== null && verticalOverlap >=
      Math.min(previous.bounds.height, rect.height) * coerceIn(minimumLineOverlap, 0, 1);
    const joinGapPx = previous !== null
      ? Math.min(previous.bounds.height, rect.height) * 0.5
      : 0;
    const horizontalGap = previous !== null
      ? Math.max(rect.left - previous.bounds.right, previous.bounds.left - rect.right, 0)
      : Number.POSITIVE_INFINITY;
    if (
      sameLine && previous !== null &&
      previous.fillColorArgb === colorArgb &&
      borderEquals(bandBorder(previous), border) &&
      horizontalGap <= joinGapPx
    ) {
      bands[bands.length - 1] = previous.copy({
        bounds: new ReaderRectClass(
          Math.min(previous.bounds.left, rect.left),
          Math.min(previous.bounds.top, rect.top),
          Math.max(previous.bounds.right, rect.right),
          Math.max(previous.bounds.bottom, rect.bottom),
        ),
      });
    } else {
      bands.push(new ReaderBackgroundBand({
        fillColorArgb: colorArgb,
        bounds: rect,
        borderColorArgb: border !== null ? border[0] : null,
        borderWidthPx: border !== null ? border[1] : 0,
        borderRadiusPx: border !== null ? border[2] : 0,
      }));
    }
  }
  return bands;
}
