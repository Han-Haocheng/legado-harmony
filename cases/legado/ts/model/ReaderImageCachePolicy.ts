// Kotlin 源: .refs/pag-exp/src/model/ReaderImageCachePolicy.kt
//
// 约定同 ReaderPage.ts。Kotlin Long -> number（安全整数范围内精确）。

import type { ReaderRect } from "./ReaderPage.ts";

export class ReaderImageCachePolicy {
  static key(element: { readonly source: string; readonly bounds: ReaderRect }): string {
    return element.source + "|" + Math.trunc(element.bounds.width).toString() +
      "x" + Math.trunc(element.bounds.height).toString();
  }

  static belongsToSource(key: string, source: string): boolean {
    return key.startsWith(source + "|");
  }

  static withGeneration(key: string, generation: number): string {
    return key + "|generation=" + Math.trunc(generation).toString();
  }

  /**
   * 单张图解码后的字节**上界**估计，按显示像素算。
   * BitmapFactory 的 inSampleSize 只能取 2 的幂，最坏按显示尺寸的 2 倍边长（4 倍面积），
   * ARGB_8888 又是 4 字节/像素。
   */
  static estimatedDecodedBytes(bounds: ReaderRect): number {
    // F32: bounds.width.coerceAtLeast(0f).toLong() —— Float 向零截断成 Long。
    return Math.trunc(Math.max(bounds.width, 0)) *
      Math.trunc(Math.max(bounds.height, 0)) *
      UPPER_BYTES_PER_DISPLAY_PIXEL;
  }

  /** 图片缓存的目标容量。 */
  static targetCapacityBytes(
    windowImageBounds: ReaderRect[],
    baseBytes: number,
    limitBytes: number,
  ): number {
    const ceiling = Math.max(limitBytes, baseBytes);
    if (windowImageBounds.length === 0) return baseBytes;
    let needed = 0;
    for (const bounds of windowImageBounds) {
      needed += ReaderImageCachePolicy.estimatedDecodedBytes(bounds);
    }
    const clamped = coerceIn(needed, baseBytes, ceiling);
    return Math.trunc(clamped);
  }
}

function coerceIn(value: number, minimum: number, maximum: number): number {
  if (value < minimum) return minimum;
  if (value > maximum) return maximum;
  return value;
}

/** 4 字节/像素 × 最坏 4 倍面积。 */
const UPPER_BYTES_PER_DISPLAY_PIXEL = 16;
