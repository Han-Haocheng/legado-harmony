/**
 * MangaOverlayFontPolicy —— 上游 data/repository/manga/translation/MangaOverlayFontPolicy.kt（94 行）逐项复刻。
 * SPDX-License-Identifier: Apache-2.0（上游同源文件头：Adapted from ciddwd/overlay-translator, 64a7aa2c）
 *
 * 判类：**A 纯计算** —— 三个成员全部真实现：
 *  - translationSourceGlyphHeight：纯算术（正高度中位数 + 沿文上限 + 边界夹取）；
 *  - translationGlyphSizeRange：纯算术（校准比 + 目标/最小字号夹取）；
 *  - measureTranslationGlyphRange：上游先取字形样本，再调 Paint.getTextBounds 的**字体度量**（不是像素绘制）；
 *    按同目录 MangaAiTypesetter.ets 的既有判例把字体度量抽成 MangaAiTextMeasurer 注入（measureText + textBounds
 *    已落地、已被对拍覆盖），于是样本构造、Rect 高度取值与字号区间全部可脱离 Bitmap 计算、可对拍。
 *
 * 形态差异（本仓惯例，见同目录 MangaShapeTextLayout.ets / MangaAiTypesetter.ets）：
 * - internal -> export；顶层函数同名保留。
 * - data class MangaGlyphSizeRange -> readonly 字段 + clone()。
 * - Kotlin 同名 2 参 / 5 参重载 translationSourceGlyphHeight -> 单函数 + 默认参数，参数顺序逐字保留：
 *   (lineHeightsPx, fallbackPx, sourceGlyphCount = 0, sourceLineLengthsPx = [], maximumHeightPx = +Infinity)。
 *   上游 2 参重载的实现就是转调 5 参版并传 sourceGlyphCount = 0，因此默认参数语义等价（不是合并重载）。
 * - Paint(paint).apply { textSize = 100f } + getTextBounds(...).height() -> measurer.textBounds(sample, 100).height。
 *
 * 静默数值差异（不报错只会计错，审计先看这里）：
 *  1. 先 `filter { it > 0 }` 再 `sorted()`：0 与负数不进中位数；反过来先排序后过滤会让 middle 下标漂移。
 *  2. 偶数个高度取**相邻两个各半**（heights[middle-1]/2f + heights[middle]/2f），不是先求平均再取整。
 *  3. alongText 是 minOf 的**第二个上限**，只在 (sourceGlyphCount > 0 && lengths 非空) 时生效；不能与 thickness
 *     合成一条 max/min 链，也不能把 1.05 的除法挪到取 min 之后。
 *  4. `minOf(thickness, alongText, maximumHeightPx)` 之后才 `coerceAtLeast(1f)`：提前夹 1 会把「检测列高 0」变成 1px。
 *  5. translationGlyphSizeRange 在 measuredInk = false 时乘 `min(1f, calibration)` —— **只缩不放**；
 *     measuredInk = true 才用完整校准比放大。两种模式共用同一个 target 公式，别拆成两条分支。
 *  6. minPx 两个分支的基准**不同**：constrainToBounds 用 `sourceHeightPx * .35f`（源高度），
 *     否则用 `maxPx * .85f`（目标字号）；再 `ceil(...).toInt().coerceIn(1, maxPx)`。
 *  7. `Int.MAX_VALUE / 2f` 是 **Float 除法**：(float) Int.MAX_VALUE 先变成 2147483648f，再 /2f 得 1073741824f。
 *     按整数 2147483647 / 2 写成 1073741823.5，会让 target 恰好落在边界的输入得到不同结果。
 *  8. `roundToInt()` 是 Java Float 口径 `floor(x + 0.5)`（四舍五入朝向 +∞），不是银行家舍入。
 *  9. Float 单精度 -> ArkTS number 双精度：只在 target 恰在 .5 边界或接近 2^30 时可能差 1
 *     （与 MangaShapeTextLayout.ets 文件末「Float 单精度」条目同口径）。
 *
 * TODO(symbol: Character.codePointAt / Character.charCount) java.lang.Character 无 ArkTS 等价物；
 *   mangaOverlayCodePointAt / mangaOverlayCharCount 按 UTF-16 代理对规则真实现（不是桩）。
 * TODO(symbol: Character.isLetterOrDigit) 无等价 API；mangaOverlayIsLetterOrDigit 用 `/[\p{L}\p{Nd}]/u` 判类别
 *   —— 即 JVM 口径（isLetter = L*，isDigit = Nd），不是有界区段表；失效范围只剩 Unicode 版本差异。
 *   与 MangaAiTypesetter.ets 的私有有界表（mangaIsLetter）不同：那张表还捆了 CJK 脚本判定，本处只用类别判定，正则更贴上游。
 */
import { MangaAiTextMeasurer } from './MangaAiTypesetter';

/** 上游 TRANSLATION_TARGET_GLYPH_RATIO = 1f */
export const TRANSLATION_TARGET_GLYPH_RATIO: number = 1;
/** 上游 TRANSLATION_MIN_GLYPH_RATIO = .85f */
export const TRANSLATION_MIN_GLYPH_RATIO: number = 0.85;

/**
 * 上游 data class MangaGlyphSizeRange(val minPx: Int, val targetPx: Int)。
 * 注意字段名是 targetPx（不是 maxPx）：绘制侧按 targetPx 起字号，minPx 是下限。
 */
export class MangaGlyphSizeRange {
  readonly minPx: number;
  readonly targetPx: number;

  constructor(minPx: number, targetPx: number) {
    this.minPx = minPx;
    this.targetPx = targetPx;
  }

  clone(): MangaGlyphSizeRange {
    return new MangaGlyphSizeRange(this.minPx, this.targetPx);
  }
}

/** Kotlin 3 参 minOf(Float, Float, Float)：if (a <= b && a <= c) a else if (b <= c) b else c（NaN 传播一致）。 */
function mangaMinOf3(first: number, second: number, third: number): number {
  if (first <= second && first <= third) {
    return first;
  }
  return second <= third ? second : third;
}

/** Kotlin Float.coerceAtLeast(1f)：if (this < 1f) 1f else this（NaN 保持 NaN，不夹成 1）。 */
function mangaAtLeastOne(value: number): number {
  return value < 1 ? 1 : value;
}

/** Kotlin Int.coerceIn(1, maxPx)。 */
function mangaCoerceIn(value: number, minimum: number, maximum: number): number {
  if (value < minimum) {
    return minimum;
  }
  return value > maximum ? maximum : value;
}

/** Java Math.round(float) = floor(x + 0.5)：四舍五入朝向 +∞（上游 target 已通过有限性检查，不会到 NaN/±∞ 分支）。 */
function mangaFloatRoundToInt(value: number): number {
  if (!Number.isFinite(value)) {
    return value > 0 ? 2147483647 : (Number.isNaN(value) ? 0 : -2147483648);
  }
  return Math.trunc(Math.floor(value + 0.5));
}

/**
 * 上游 translationSourceGlyphHeight（2 参重载 + 5 参重载合并为默认参数）。
 * 上游注释（语义保留）：检测列包含边距、有时含注音，列宽不是字形尺寸；沿列方向的源文本量提供独立的上限。
 */
export function translationSourceGlyphHeight(lineHeightsPx: number[], fallbackPx: number,
  sourceGlyphCount: number = 0, sourceLineLengthsPx: number[] = [],
  maximumHeightPx: number = Number.POSITIVE_INFINITY): number {
  const heights: number[] = [];
  for (const height of lineHeightsPx) {
    if (height > 0) {
      heights.push(height);
    }
  }
  heights.sort((left: number, right: number): number => left - right);
  if (heights.length === 0) {
    // 上游 minOf(fallbackPx.coerceAtLeast(1).toFloat(), maximumHeightPx.coerceAtLeast(1f))
    return Math.min(Math.max(fallbackPx, 1), mangaAtLeastOne(maximumHeightPx));
  }
  const middle: number = Math.floor(heights.length / 2);
  let thickness: number;
  if (heights.length % 2 === 0) {
    thickness = heights[middle - 1] / 2 + heights[middle] / 2;
  } else {
    thickness = heights[middle];
  }
  const lengths: number[] = [];
  for (const length of sourceLineLengthsPx) {
    if (length > 0) {
      lengths.push(length);
    }
  }
  let alongText: number = Number.POSITIVE_INFINITY;
  if (sourceGlyphCount > 0 && lengths.length > 0) {
    let total: number = 0;
    for (const length of lengths) {
      total += length;
    }
    alongText = total / sourceGlyphCount / 1.05;
  }
  return mangaAtLeastOne(mangaMinOf3(thickness, alongText, maximumHeightPx));
}

/**
 * 上游 translationGlyphSizeRange：只负责「可见墨迹高度 -> 字号区间」，不是 OCR 几何。
 * 上游注释（语义保留）：检测矩形含行边距，其高度按字号上限处理；按字体的墨迹高度差放大译文只会增加换行。
 */
export function translationGlyphSizeRange(sourceHeightPx: number, referenceInkHeightPx: number,
  referenceTextSizePx: number = 100, constrainToBounds: boolean = false,
  measuredInk: boolean = false): MangaGlyphSizeRange | null {
  if (!Number.isFinite(sourceHeightPx) || sourceHeightPx <= 0 ||
    !Number.isFinite(referenceInkHeightPx) || referenceInkHeightPx <= 0 ||
    !Number.isFinite(referenceTextSizePx) || referenceTextSizePx <= 0) {
    return null;
  }
  const calibration: number = referenceTextSizePx / referenceInkHeightPx;
  const target: number = sourceHeightPx * TRANSLATION_TARGET_GLYPH_RATIO *
    (measuredInk ? calibration : Math.min(1, calibration));
  // 上游 (Int.MAX_VALUE / 2f)：Float 除法后是 1073741824f（不是 1073741823.5）
  if (!Number.isFinite(target) || target > 1073741824) {
    return null;
  }
  const maxPx: number = Math.max(mangaFloatRoundToInt(target), 1);
  // 上游注释（语义保留）：边界只影响可用版面空间，绝不抬高共享的可读字号下限；
  // 固定区域可为长译文缩小，短译文保留校准后的源目标，不因气泡有富余而放大。
  const minPx: number = mangaCoerceIn(
    Math.trunc(Math.ceil(constrainToBounds ? sourceHeightPx * 0.35 : maxPx * TRANSLATION_MIN_GLYPH_RATIO)),
    1, maxPx);
  return new MangaGlyphSizeRange(minPx, maxPx);
}

/** 上游 Character.isLetterOrDigit（JVM 口径 = 类别 L* 或 Nd；见文件头 TODO）。 */
function mangaOverlayIsLetterOrDigit(codePoint: number): boolean {
  if (codePoint < 0) {
    return false;
  }
  return /[\p{L}\p{Nd}]/u.test(String.fromCodePoint(codePoint));
}

/** 上游 Character.codePointAt（UTF-16 代理对规则，真实现）。 */
function mangaOverlayCodePointAt(text: string, index: number): number {
  const unit: number = text.charCodeAt(index);
  if (index + 1 < text.length && unit >= 0xd800 && unit <= 0xdbff) {
    const low: number = text.charCodeAt(index + 1);
    if (low >= 0xdc00 && low <= 0xdfff) {
      return 0x10000 + ((unit - 0xd800) << 10) + (low - 0xdc00);
    }
  }
  return unit;
}

/** 上游 Character.charCount。 */
function mangaOverlayCharCount(codePoint: number): number {
  return codePoint > 0xffff ? 2 : 1;
}

/**
 * 上游 measureTranslationGlyphRange 里的 buildString：取前 128 个字母/数字码位，取不到就回落 "国Hg"。
 * 注意回落串是 "国Hg"（汉字 + 大写 H + 小写 g），不是 MangaTextTypesetter 的 "Hg"，也不是去重集合。
 */
function mangaTranslationGlyphSample(text: string): string {
  let sample: string = '';
  let index: number = 0;
  let count: number = 0;
  while (index < text.length && count < 128) {
    const codePoint: number = mangaOverlayCodePointAt(text, index);
    if (mangaOverlayIsLetterOrDigit(codePoint)) {
      sample += String.fromCodePoint(codePoint);
      count++;
    }
    index += mangaOverlayCharCount(codePoint);
  }
  return sample.length === 0 ? '国Hg' : sample;
}

/**
 * 上游 measureTranslationGlyphRange：用译文真实字体度量样本，只有标点的文本不算字体样本。
 * 上游注释（语义保留）：标点本身不构成字体样本，故样本只收字母/数字。
 */
export function measureTranslationGlyphRange(measurer: MangaAiTextMeasurer, text: string,
  sourceHeightPx: number, constrainToBounds: boolean = false,
  measuredInk: boolean = false): MangaGlyphSizeRange | null {
  const sample: string = mangaTranslationGlyphSample(text);
  const ink = measurer.textBounds(sample, 100);
  return translationGlyphSizeRange(sourceHeightPx, ink.height, 100, constrainToBounds, measuredInk);
}
