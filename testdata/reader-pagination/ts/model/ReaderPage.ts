// Kotlin 源: .refs/pag-exp/src/model/ReaderPage.kt
//
// 转写约定（本目录全部文件通用）：
//   1. Kotlin data class -> class + 显式 readonly 字段 + 手写 copy(patch: <Class>Patch)。
//      ArkTS 只允许对象字面量对应显式声明的 interface，因此每个可构造的类都附带同文件导出的
//      <Class>Options（构造参数）与 <Class>Patch（copy 补丁，语义等同 Partial<Self>）。
//      copy 的语义与 Kotlin 一致：patch 里没给的字段沿用**当前字段值**（不是构造默认值）。
//   2. Kotlin Float -> number。Kotlin Float 是 32 位，JS number 是 64 位；凡是 Kotlin 会在
//      32 位里累加/截断的地方都标了 // F32:，需要时可在那处套 Math.fround 对齐。
//   3. Kotlin Int/Long -> number（需要 32 位截断处用 Math.trunc / | 0，Long 的位运算另注）。
//   4. Kotlin coerceAtLeast/coerceAtMost/coerceIn -> Math.max/Math.min（NaN、-0 语义一致，
//      仅 -0 的符号位可能不同，不影响布局结果）。
//   5. Kotlin sealed interface -> 判别联合（每个子类带 readonly kind 字面量字段），
//      Kotlin 的 is 判定改为 kind 判定，避免依赖 instanceof。
//   6. Kotlin 嵌套类 ReaderElement.Text -> 平铺名 ReaderElementText（enum/namespace 不是
//      可擦除语法，产物要能直接 node --experimental-strip-types 运行）。

import type { ReaderBookmarkBadge } from "./ReaderBookmarkBadge.ts";
import type { ReaderEmphasisUnderline } from "./ReaderEmphasisUnderlineRun.ts";

/** ReaderPageId 的 copy 补丁（语义等同 Partial<ReaderPageId>，全部字段可选）。 */
export interface ReaderPageIdPatch {
  chapterIndex?: number;
  pageIndex?: number;
}

export class ReaderPageId {
  readonly chapterIndex: number;
  readonly pageIndex: number;

  constructor(chapterIndex: number, pageIndex: number) {
    this.chapterIndex = chapterIndex;
    this.pageIndex = pageIndex;
  }

  copy(patch: ReaderPageIdPatch): ReaderPageId {
    return new ReaderPageId(
      patch.chapterIndex ?? this.chapterIndex,
      patch.pageIndex ?? this.pageIndex,
    );
  }
}

/** ReaderRect 的 copy 补丁（语义等同 Partial<ReaderRect>，全部字段可选）。 */
export interface ReaderRectPatch {
  left?: number;
  top?: number;
  right?: number;
  bottom?: number;
}

export class ReaderRect {
  readonly left: number;
  readonly top: number;
  readonly right: number;
  readonly bottom: number;

  constructor(left: number, top: number, right: number, bottom: number) {
    this.left = left;
    this.top = top;
    this.right = right;
    this.bottom = bottom;
  }

  get width(): number {
    return this.right - this.left;
  }

  get height(): number {
    return this.bottom - this.top;
  }

  /** Kotlin: x in left..right && y in top..bottom（两端闭区间）。 */
  contains(x: number, y: number): boolean {
    return x >= this.left && x <= this.right && y >= this.top && y <= this.bottom;
  }

  offsetY(deltaY: number): ReaderRect {
    return this.copy({ top: this.top + deltaY, bottom: this.bottom + deltaY });
  }

  copy(patch: ReaderRectPatch): ReaderRect {
    return new ReaderRect(
      patch.left ?? this.left,
      patch.top ?? this.top,
      patch.right ?? this.right,
      patch.bottom ?? this.bottom,
    );
  }

  /** Kotlin data class 的结构相等（浮点用 IEEE 比较，NaN 恒不等）。 */
  equals(other: ReaderRect | null): boolean {
    if (other === null) return false;
    return this.left === other.left && this.top === other.top &&
      this.right === other.right && this.bottom === other.bottom;
  }
}

/** ReaderTextStyle 的构造参数。 */
export interface ReaderTextStyleOptions {
  colorArgb: number;
  fontSizePx: number;
  fontPath?: string;
  fontWeight?: number;
  italic?: boolean;
  backgroundArgb?: number | null;
  borderColorArgb?: number | null;
  borderWidthPx?: number;
  borderRadiusPx?: number;
  underline?: ReaderUnderline | null;
  shadow?: ReaderTextShadow | null;
  backgroundImage?: ReaderTextBackgroundImage | null;
  fontFamily?: string;
  linearText?: boolean;
  strikeThrough?: boolean;
  nativeUnderline?: boolean;
  matchSpacingBeforePx?: number;
  matchSpacingAfterPx?: number;
  linePadTopPx?: number;
  linePadBottomPx?: number;
}

/** ReaderTextStyle 的 copy 补丁（语义等同 Partial<ReaderTextStyle>，全部字段可选）。 */
export interface ReaderTextStylePatch {
  colorArgb?: number;
  fontSizePx?: number;
  fontPath?: string;
  fontWeight?: number;
  italic?: boolean;
  backgroundArgb?: number | null;
  borderColorArgb?: number | null;
  borderWidthPx?: number;
  borderRadiusPx?: number;
  underline?: ReaderUnderline | null;
  shadow?: ReaderTextShadow | null;
  backgroundImage?: ReaderTextBackgroundImage | null;
  fontFamily?: string;
  linearText?: boolean;
  strikeThrough?: boolean;
  nativeUnderline?: boolean;
  matchSpacingBeforePx?: number;
  matchSpacingAfterPx?: number;
  linePadTopPx?: number;
  linePadBottomPx?: number;
}

export class ReaderTextStyle {
  readonly colorArgb: number;
  readonly fontSizePx: number;
  readonly fontPath: string;
  readonly fontWeight: number;
  readonly italic: boolean;
  readonly backgroundArgb: number | null;
  /** 边框颜色：null = 不描边；粗细与圆角只在颜色非空时参与绘制。 */
  readonly borderColorArgb: number | null;
  readonly borderWidthPx: number;
  readonly borderRadiusPx: number;
  readonly underline: ReaderUnderline | null;
  readonly shadow: ReaderTextShadow | null;
  readonly backgroundImage: ReaderTextBackgroundImage | null;
  readonly fontFamily: string;
  readonly linearText: boolean;
  readonly strikeThrough: boolean;
  /** Font-native underline used by HTML UnderlineSpan；自定义阅读器下划线仍走 underline。 */
  readonly nativeUnderline: boolean;
  /** 命中字距（px）：这一格是命中段的首字时要在它左边让出的空白，段内恒为 0。 */
  readonly matchSpacingBeforePx: number;
  /** 命中字距（px）：这一格是命中段的末字时要在它右边让出的空白。 */
  readonly matchSpacingAfterPx: number;
  /** 命中行行距（px）：包含命中的那一行整行往下抬这一截，行盒本身高度不变。 */
  readonly linePadTopPx: number;
  /** 命中行行距（px）：这一行之后多留的空白。 */
  readonly linePadBottomPx: number;

  constructor(options: ReaderTextStyleOptions) {
    this.colorArgb = options.colorArgb;
    this.fontSizePx = options.fontSizePx;
    this.fontPath = options.fontPath ?? "";
    this.fontWeight = options.fontWeight ?? 400;
    this.italic = options.italic ?? false;
    this.backgroundArgb = options.backgroundArgb !== undefined ? options.backgroundArgb : null;
    this.borderColorArgb = options.borderColorArgb !== undefined ? options.borderColorArgb : null;
    this.borderWidthPx = options.borderWidthPx ?? 0;
    this.borderRadiusPx = options.borderRadiusPx ?? 0;
    this.underline = options.underline !== undefined ? options.underline : null;
    this.shadow = options.shadow !== undefined ? options.shadow : null;
    this.backgroundImage = options.backgroundImage !== undefined ? options.backgroundImage : null;
    this.fontFamily = options.fontFamily ?? "sans-serif";
    this.linearText = options.linearText ?? false;
    this.strikeThrough = options.strikeThrough ?? false;
    this.nativeUnderline = options.nativeUnderline ?? false;
    this.matchSpacingBeforePx = options.matchSpacingBeforePx ?? 0;
    this.matchSpacingAfterPx = options.matchSpacingAfterPx ?? 0;
    this.linePadTopPx = options.linePadTopPx ?? 0;
    this.linePadBottomPx = options.linePadBottomPx ?? 0;
  }

  copy(patch: ReaderTextStylePatch): ReaderTextStyle {
    return new ReaderTextStyle({
      colorArgb: patch.colorArgb ?? this.colorArgb,
      fontSizePx: patch.fontSizePx ?? this.fontSizePx,
      fontPath: patch.fontPath ?? this.fontPath,
      fontWeight: patch.fontWeight ?? this.fontWeight,
      italic: patch.italic ?? this.italic,
      backgroundArgb: patch.backgroundArgb !== undefined ? patch.backgroundArgb : this.backgroundArgb,
      borderColorArgb: patch.borderColorArgb !== undefined ? patch.borderColorArgb : this.borderColorArgb,
      borderWidthPx: patch.borderWidthPx ?? this.borderWidthPx,
      borderRadiusPx: patch.borderRadiusPx ?? this.borderRadiusPx,
      underline: patch.underline !== undefined ? patch.underline : this.underline,
      shadow: patch.shadow !== undefined ? patch.shadow : this.shadow,
      backgroundImage: patch.backgroundImage !== undefined ? patch.backgroundImage : this.backgroundImage,
      fontFamily: patch.fontFamily ?? this.fontFamily,
      linearText: patch.linearText ?? this.linearText,
      strikeThrough: patch.strikeThrough ?? this.strikeThrough,
      nativeUnderline: patch.nativeUnderline ?? this.nativeUnderline,
      matchSpacingBeforePx: patch.matchSpacingBeforePx ?? this.matchSpacingBeforePx,
      matchSpacingAfterPx: patch.matchSpacingAfterPx ?? this.matchSpacingAfterPx,
      linePadTopPx: patch.linePadTopPx ?? this.linePadTopPx,
      linePadBottomPx: patch.linePadBottomPx ?? this.linePadBottomPx,
    });
  }
}

/** ReaderTextBackgroundImage 的构造参数。 */
export interface ReaderTextBackgroundImageOptions {
  source: string;
  fit: number;
  scale: number;
  ninePatchLeft?: number;
  ninePatchRight?: number;
  ninePatchTop?: number;
  ninePatchBottom?: number;
  lengthOffsetLeftPx?: number;
  lengthOffsetRightPx?: number;
  contentInsetLeftPx?: number;
  contentInsetRightPx?: number;
  contentInsetTopPx?: number;
  contentInsetBottomPx?: number;
  contentBandHeightPx?: number;
}

/** ReaderTextBackgroundImage 的 copy 补丁（语义等同 Partial<ReaderTextBackgroundImage>，全部字段可选）。 */
export interface ReaderTextBackgroundImagePatch {
  source?: string;
  fit?: number;
  scale?: number;
  ninePatchLeft?: number;
  ninePatchRight?: number;
  ninePatchTop?: number;
  ninePatchBottom?: number;
  lengthOffsetLeftPx?: number;
  lengthOffsetRightPx?: number;
  contentInsetLeftPx?: number;
  contentInsetRightPx?: number;
  contentInsetTopPx?: number;
  contentInsetBottomPx?: number;
  contentBandHeightPx?: number;
}

export class ReaderTextBackgroundImage {
  readonly source: string;
  readonly fit: number;
  readonly scale: number;
  readonly ninePatchLeft: number;
  readonly ninePatchRight: number;
  readonly ninePatchTop: number;
  readonly ninePatchBottom: number;
  /** 九宫格左偏移（px）：中间那一格向左多拉（负值少拉）这么多，左边那两条边跟着平移。 */
  readonly lengthOffsetLeftPx: number;
  /** 九宫格右偏移（px）：见 lengthOffsetLeftPx，方向相反。 */
  readonly lengthOffsetRightPx: number;
  readonly contentInsetLeftPx: number;
  readonly contentInsetRightPx: number;
  readonly contentInsetTopPx: number;
  readonly contentInsetBottomPx: number;
  /** 上下两条切线之间那一横条（中间带）的自然高度。 */
  readonly contentBandHeightPx: number;

  constructor(options: ReaderTextBackgroundImageOptions) {
    this.source = options.source;
    this.fit = options.fit;
    this.scale = options.scale;
    this.ninePatchLeft = options.ninePatchLeft ?? 0.1;
    this.ninePatchRight = options.ninePatchRight ?? 0.1;
    this.ninePatchTop = options.ninePatchTop ?? 0.1;
    this.ninePatchBottom = options.ninePatchBottom ?? 0.1;
    this.lengthOffsetLeftPx = options.lengthOffsetLeftPx ?? 0;
    this.lengthOffsetRightPx = options.lengthOffsetRightPx ?? 0;
    this.contentInsetLeftPx = options.contentInsetLeftPx ?? 0;
    this.contentInsetRightPx = options.contentInsetRightPx ?? 0;
    this.contentInsetTopPx = options.contentInsetTopPx ?? 0;
    this.contentInsetBottomPx = options.contentInsetBottomPx ?? 0;
    this.contentBandHeightPx = options.contentBandHeightPx ?? 0;
  }

  get hasNinePatchBorder(): boolean {
    return substringBefore(substringBefore(this.source, "?"), "#")
      .toLowerCase().endsWith(".9.png");
  }

  copy(patch: ReaderTextBackgroundImagePatch): ReaderTextBackgroundImage {
    return new ReaderTextBackgroundImage({
      source: patch.source ?? this.source,
      fit: patch.fit ?? this.fit,
      scale: patch.scale ?? this.scale,
      ninePatchLeft: patch.ninePatchLeft ?? this.ninePatchLeft,
      ninePatchRight: patch.ninePatchRight ?? this.ninePatchRight,
      ninePatchTop: patch.ninePatchTop ?? this.ninePatchTop,
      ninePatchBottom: patch.ninePatchBottom ?? this.ninePatchBottom,
      lengthOffsetLeftPx: patch.lengthOffsetLeftPx ?? this.lengthOffsetLeftPx,
      lengthOffsetRightPx: patch.lengthOffsetRightPx ?? this.lengthOffsetRightPx,
      contentInsetLeftPx: patch.contentInsetLeftPx ?? this.contentInsetLeftPx,
      contentInsetRightPx: patch.contentInsetRightPx ?? this.contentInsetRightPx,
      contentInsetTopPx: patch.contentInsetTopPx ?? this.contentInsetTopPx,
      contentInsetBottomPx: patch.contentInsetBottomPx ?? this.contentInsetBottomPx,
      contentBandHeightPx: patch.contentBandHeightPx ?? this.contentBandHeightPx,
    });
  }

  /** Kotlin data class 的结构相等（used by background-run merging）。 */
  equals(other: ReaderTextBackgroundImage | null): boolean {
    if (other === null) return false;
    return this.source === other.source && this.fit === other.fit && this.scale === other.scale &&
      this.ninePatchLeft === other.ninePatchLeft &&
      this.ninePatchRight === other.ninePatchRight &&
      this.ninePatchTop === other.ninePatchTop &&
      this.ninePatchBottom === other.ninePatchBottom &&
      this.lengthOffsetLeftPx === other.lengthOffsetLeftPx &&
      this.lengthOffsetRightPx === other.lengthOffsetRightPx &&
      this.contentInsetLeftPx === other.contentInsetLeftPx &&
      this.contentInsetRightPx === other.contentInsetRightPx &&
      this.contentInsetTopPx === other.contentInsetTopPx &&
      this.contentInsetBottomPx === other.contentInsetBottomPx &&
      this.contentBandHeightPx === other.contentBandHeightPx;
  }
}

/** Kotlin String.substringBefore(delimiter)：找不到时返回原串。 */
function substringBefore(value: string, delimiter: string): string {
  const index = value.indexOf(delimiter);
  return index < 0 ? value : value.slice(0, index);
}

/**
 * 把四条切线换算成**整像素**的源切片厚度，再乘 scale 得到自然厚度与中间带高度。
 * 四条切线写回的也是夹过并取整之后的那一份。
 */
export function withBitmapSize(
  image: ReaderTextBackgroundImage,
  widthPx: number,
  heightPx: number,
): ReaderTextBackgroundImage {
  if (image.fit !== 3 || widthPx <= 0) return image;
  const borderPx = image.hasNinePatchBorder ? 1 : 0;
  const contentWidthPx = Math.max(widthPx - borderPx * 2, 0);
  const contentHeightPx = Math.max(heightPx - borderPx * 2, 0);
  let leftPx = Math.round(contentWidthPx * coerceIn(image.ninePatchLeft, 0, 1));
  let rightPx = Math.round(contentWidthPx * coerceIn(image.ninePatchRight, 0, 1));
  let topPx = Math.round(contentHeightPx * coerceIn(image.ninePatchTop, 0, 1));
  let bottomPx = Math.round(contentHeightPx * coerceIn(image.ninePatchBottom, 0, 1));
  const maxEdgePx = contentHeightPx - minContentBandPx(contentHeightPx);
  const edgeSum = topPx + bottomPx;
  if (edgeSum > maxEdgePx && edgeSum > 0) {
    // F32: (topPx * maxEdgePx.toFloat() / edgeSum) 在 Kotlin 里是 Float 乘法后再取整。
    topPx = Math.round((topPx * maxEdgePx) / edgeSum);
    bottomPx = maxEdgePx - topPx;
  }
  const maxColumnPx = Math.max(contentWidthPx - 1, 0);
  const columnSum = leftPx + rightPx;
  if (columnSum > maxColumnPx && columnSum > 0) {
    leftPx = Math.round((leftPx * maxColumnPx) / columnSum);
    rightPx = maxColumnPx - leftPx;
  }
  return image.copy({
    ninePatchLeft: naturalFraction(leftPx, contentWidthPx),
    ninePatchRight: naturalFraction(rightPx, contentWidthPx),
    ninePatchTop: naturalFraction(topPx, contentHeightPx),
    ninePatchBottom: naturalFraction(bottomPx, contentHeightPx),
    contentInsetLeftPx: leftPx,
    contentInsetRightPx: rightPx,
    contentInsetTopPx: topPx,
    contentInsetBottomPx: bottomPx,
    contentBandHeightPx: Math.max(contentHeightPx - topPx - bottomPx, 0),
  });
}

function coerceIn(value: number, minimum: number, maximum: number): number {
  if (value < minimum) return minimum;
  if (value > maximum) return maximum;
  return value;
}

/** 整像素切片厚度换回切线分数。 */
function naturalFraction(px: number, contentHeightPx: number): number {
  return contentHeightPx > 0 ? px / contentHeightPx : 0;
}

/** 中间带至少留整张图高的 minContentBandRatio 这么多像素。 */
function minContentBandPx(contentHeightPx: number): number {
  return coerceIn(Math.round(contentHeightPx * minContentBandRatio), 0, contentHeightPx);
}

const minContentBandRatio = 0.25;

/** 「图片大小」这一栏的取值范围。 */
function sizeFactor(image: ReaderTextBackgroundImage): number {
  return coerceIn(image.scale, 0.1, 5);
}

/** 整张图的等比缩放倍率：让中间带等于「行盒高 × 图片大小」。 */
export function verticalScalePx(image: ReaderTextBackgroundImage, lineHeightPx: number): number {
  if (image.fit !== 3 || image.contentBandHeightPx <= 0 || lineHeightPx <= 0) return 1;
  // F32: lineHeightPx * sizeFactor() / contentBandHeightPx
  return (lineHeightPx * sizeFactor(image)) / image.contentBandHeightPx;
}

/** 图片大小 != 1 时多出来（或少掉）的那一截，按上下对称分给带子。 */
export function bandOverhangPx(image: ReaderTextBackgroundImage, lineHeightPx: number): number {
  return image.fit !== 3 ? 0 : (lineHeightPx * (sizeFactor(image) - 1)) / 2;
}

/** 九宫格上沿要在行盒上方再外扩多少。 */
export function frameTopPx(image: ReaderTextBackgroundImage, lineHeightPx: number): number {
  return image.fit !== 3
    ? 0
    : bandOverhangPx(image, lineHeightPx) + image.contentInsetTopPx * verticalScalePx(image, lineHeightPx);
}

/** frameTopPx 的下沿那一半。 */
export function frameBottomPx(image: ReaderTextBackgroundImage, lineHeightPx: number): number {
  return image.fit !== 3
    ? 0
    : bandOverhangPx(image, lineHeightPx) + image.contentInsetBottomPx * verticalScalePx(image, lineHeightPx);
}

/** 九宫格左边条画出去多宽 = 左边条也按同一个 verticalScalePx 换算。 */
export function frameLeftPx(image: ReaderTextBackgroundImage, lineHeightPx: number): number {
  return image.fit !== 3 ? 0 : image.contentInsetLeftPx * verticalScalePx(image, lineHeightPx);
}

/** frameLeftPx 的右边那一半。 */
export function frameRightPx(image: ReaderTextBackgroundImage, lineHeightPx: number): number {
  return image.fit !== 3 ? 0 : image.contentInsetRightPx * verticalScalePx(image, lineHeightPx);
}

/** 左偏移换算成中间那一格被推出去的量：正值往外拉，负值往里缩。 */
export function stretchLeftPx(image: ReaderTextBackgroundImage, textWidthPx: number): number {
  return Math.max(image.lengthOffsetLeftPx, -textWidthPx / 2);
}

/** stretchLeftPx 的右侧那一半。 */
export function stretchRightPx(image: ReaderTextBackgroundImage, textWidthPx: number): number {
  return Math.max(image.lengthOffsetRightPx, -textWidthPx / 2);
}

/** ReaderTextShadow 的构造参数。 */
export interface ReaderTextShadowOptions {
  colorArgb: number;
  radiusPx: number;
  dxPx: number;
  dyPx: number;
}

/** ReaderTextShadow 的 copy 补丁（语义等同 Partial<ReaderTextShadow>，全部字段可选）。 */
export interface ReaderTextShadowPatch {
  colorArgb?: number;
  radiusPx?: number;
  dxPx?: number;
  dyPx?: number;
}

export class ReaderTextShadow {
  readonly colorArgb: number;
  readonly radiusPx: number;
  readonly dxPx: number;
  readonly dyPx: number;

  constructor(options: ReaderTextShadowOptions) {
    this.colorArgb = options.colorArgb;
    this.radiusPx = options.radiusPx;
    this.dxPx = options.dxPx;
    this.dyPx = options.dyPx;
  }

  copy(patch: ReaderTextShadowPatch): ReaderTextShadow {
    return new ReaderTextShadow({
      colorArgb: patch.colorArgb ?? this.colorArgb,
      radiusPx: patch.radiusPx ?? this.radiusPx,
      dxPx: patch.dxPx ?? this.dxPx,
      dyPx: patch.dyPx ?? this.dyPx,
    });
  }

  equals(other: ReaderTextShadow | null): boolean {
    if (other === null) return false;
    return this.colorArgb === other.colorArgb && this.radiusPx === other.radiusPx &&
      this.dxPx === other.dxPx && this.dyPx === other.dyPx;
  }
}

/** ReaderUnderline 的构造参数。 */
export interface ReaderUnderlineOptions {
  mode: number;
  colorArgb: number;
  widthPx: number;
  offsetPx: number;
  svgPath?: string;
  dashOnPx?: number;
  dashOffPx?: number;
  waveAmplitudePx?: number;
  waveLengthPx?: number;
  doubleLineGapPx?: number;
}

/** ReaderUnderline 的 copy 补丁（语义等同 Partial<ReaderUnderline>，全部字段可选）。 */
export interface ReaderUnderlinePatch {
  mode?: number;
  colorArgb?: number;
  widthPx?: number;
  offsetPx?: number;
  svgPath?: string;
  dashOnPx?: number;
  dashOffPx?: number;
  waveAmplitudePx?: number;
  waveLengthPx?: number;
  doubleLineGapPx?: number;
}

export class ReaderUnderline {
  readonly mode: number;
  readonly colorArgb: number;
  readonly widthPx: number;
  readonly offsetPx: number;
  readonly svgPath: string;
  readonly dashOnPx: number;
  readonly dashOffPx: number;
  readonly waveAmplitudePx: number;
  readonly waveLengthPx: number;
  readonly doubleLineGapPx: number;

  constructor(options: ReaderUnderlineOptions) {
    this.mode = options.mode;
    this.colorArgb = options.colorArgb;
    this.widthPx = options.widthPx;
    this.offsetPx = options.offsetPx;
    this.svgPath = options.svgPath ?? "";
    this.dashOnPx = options.dashOnPx ?? 8;
    this.dashOffPx = options.dashOffPx ?? 5;
    this.waveAmplitudePx = options.waveAmplitudePx ?? 3;
    this.waveLengthPx = options.waveLengthPx ?? 12;
    this.doubleLineGapPx = options.doubleLineGapPx ?? 3;
  }

  copy(patch: ReaderUnderlinePatch): ReaderUnderline {
    return new ReaderUnderline({
      mode: patch.mode ?? this.mode,
      colorArgb: patch.colorArgb ?? this.colorArgb,
      widthPx: patch.widthPx ?? this.widthPx,
      offsetPx: patch.offsetPx ?? this.offsetPx,
      svgPath: patch.svgPath ?? this.svgPath,
      dashOnPx: patch.dashOnPx ?? this.dashOnPx,
      dashOffPx: patch.dashOffPx ?? this.dashOffPx,
      waveAmplitudePx: patch.waveAmplitudePx ?? this.waveAmplitudePx,
      waveLengthPx: patch.waveLengthPx ?? this.waveLengthPx,
      doubleLineGapPx: patch.doubleLineGapPx ?? this.doubleLineGapPx,
    });
  }

  /** Kotlin data class 的结构相等（ReaderUnderlineRun 合并时用它）。 */
  equals(other: ReaderUnderline | null): boolean {
    if (other === null) return false;
    return this.mode === other.mode && this.colorArgb === other.colorArgb &&
      this.widthPx === other.widthPx && this.offsetPx === other.offsetPx &&
      this.svgPath === other.svgPath && this.dashOnPx === other.dashOnPx &&
      this.dashOffPx === other.dashOffPx &&
      this.waveAmplitudePx === other.waveAmplitudePx &&
      this.waveLengthPx === other.waveLengthPx &&
      this.doubleLineGapPx === other.doubleLineGapPx;
  }
}

/** ReaderElementText 的构造参数。 */
export interface ReaderElementTextOptions {
  bounds: ReaderRect;
  baselinePx: number;
  value: string;
  style: ReaderTextStyle;
  selected: boolean;
  emphasized: boolean;
  readAloud?: boolean;
  searchResult?: boolean;
  emphasisUnderline?: ReaderEmphasisUnderline | null;
  link?: string | null;
  markingId?: string | null;
  chapterPosition: number;
  paragraphIndex?: number;
  backgroundFrameTopPx?: number;
  backgroundFrameBottomPx?: number;
  backgroundFrameLeftPx?: number;
  backgroundFrameRightPx?: number;
  continuesBackgroundRun?: boolean;
}

/** ReaderElementText 的 copy 补丁（语义等同 Partial<ReaderElementText>，全部字段可选）。 */
export interface ReaderElementTextPatch {
  bounds?: ReaderRect;
  baselinePx?: number;
  value?: string;
  style?: ReaderTextStyle;
  selected?: boolean;
  emphasized?: boolean;
  readAloud?: boolean;
  searchResult?: boolean;
  emphasisUnderline?: ReaderEmphasisUnderline | null;
  link?: string | null;
  markingId?: string | null;
  chapterPosition?: number;
  paragraphIndex?: number;
  backgroundFrameTopPx?: number;
  backgroundFrameBottomPx?: number;
  backgroundFrameLeftPx?: number;
  backgroundFrameRightPx?: number;
  continuesBackgroundRun?: boolean;
}

export class ReaderElementText {
  readonly kind: "Text";
  readonly bounds: ReaderRect;
  readonly baselinePx: number;
  readonly value: string;
  readonly style: ReaderTextStyle;
  readonly selected: boolean;
  readonly emphasized: boolean;
  readonly readAloud: boolean;
  readonly searchResult: boolean;
  readonly emphasisUnderline: ReaderEmphasisUnderline | null;
  readonly link: string | null;
  readonly markingId: string | null;
  readonly chapterPosition: number;
  readonly paragraphIndex: number;
  readonly backgroundFrameTopPx: number;
  readonly backgroundFrameBottomPx: number;
  readonly backgroundFrameLeftPx: number;
  readonly backgroundFrameRightPx: number;
  /** 同一行内紧随同背景图元素之后（对照旧 View TextLine 的行内连续绘制）。 */
  readonly continuesBackgroundRun: boolean;

  constructor(options: ReaderElementTextOptions) {
    this.kind = "Text";
    this.bounds = options.bounds;
    this.baselinePx = options.baselinePx;
    this.value = options.value;
    this.style = options.style;
    this.selected = options.selected;
    this.emphasized = options.emphasized;
    this.readAloud = options.readAloud ?? false;
    this.searchResult = options.searchResult ?? false;
    this.emphasisUnderline = options.emphasisUnderline !== undefined ? options.emphasisUnderline : null;
    this.link = options.link !== undefined ? options.link : null;
    this.markingId = options.markingId !== undefined ? options.markingId : null;
    this.chapterPosition = options.chapterPosition;
    this.paragraphIndex = options.paragraphIndex ?? -1;
    this.backgroundFrameTopPx = options.backgroundFrameTopPx ?? 0;
    this.backgroundFrameBottomPx = options.backgroundFrameBottomPx ?? 0;
    this.backgroundFrameLeftPx = options.backgroundFrameLeftPx ?? 0;
    this.backgroundFrameRightPx = options.backgroundFrameRightPx ?? 0;
    this.continuesBackgroundRun = options.continuesBackgroundRun ?? false;
  }

  /** HTML links keep the legacy reader's accent priority, including during read-aloud. */
  resolvedColorArgb(accentColorArgb: number): number {
    return this.link !== null || this.readAloud || this.searchResult
      ? accentColorArgb
      : this.style.colorArgb;
  }

  get drawsLinkUnderline(): boolean {
    return this.link !== null;
  }

  copy(patch: ReaderElementTextPatch): ReaderElementText {
    return new ReaderElementText({
      bounds: patch.bounds ?? this.bounds,
      baselinePx: patch.baselinePx ?? this.baselinePx,
      value: patch.value ?? this.value,
      style: patch.style ?? this.style,
      selected: patch.selected ?? this.selected,
      emphasized: patch.emphasized ?? this.emphasized,
      readAloud: patch.readAloud ?? this.readAloud,
      searchResult: patch.searchResult ?? this.searchResult,
      emphasisUnderline: patch.emphasisUnderline !== undefined ? patch.emphasisUnderline : this.emphasisUnderline,
      link: patch.link !== undefined ? patch.link : this.link,
      markingId: patch.markingId !== undefined ? patch.markingId : this.markingId,
      chapterPosition: patch.chapterPosition ?? this.chapterPosition,
      paragraphIndex: patch.paragraphIndex ?? this.paragraphIndex,
      backgroundFrameTopPx: patch.backgroundFrameTopPx ?? this.backgroundFrameTopPx,
      backgroundFrameBottomPx: patch.backgroundFrameBottomPx ?? this.backgroundFrameBottomPx,
      backgroundFrameLeftPx: patch.backgroundFrameLeftPx ?? this.backgroundFrameLeftPx,
      backgroundFrameRightPx: patch.backgroundFrameRightPx ?? this.backgroundFrameRightPx,
      continuesBackgroundRun: patch.continuesBackgroundRun ?? this.continuesBackgroundRun,
    });
  }
}

/** ReaderElementImage 的构造参数。 */
export interface ReaderElementImageOptions {
  bounds: ReaderRect;
  source: string;
  action?: string | null;
  chapterPosition?: number;
  inline?: boolean;
  touchBounds?: ReaderRect;
}

/** ReaderElementImage 的 copy 补丁（语义等同 Partial<ReaderElementImage>，全部字段可选）。 */
export interface ReaderElementImagePatch {
  bounds?: ReaderRect;
  source?: string;
  action?: string | null;
  chapterPosition?: number;
  inline?: boolean;
  touchBounds?: ReaderRect;
}

export class ReaderElementImage {
  readonly kind: "Image";
  readonly bounds: ReaderRect;
  readonly source: string;
  readonly action: string | null;
  readonly chapterPosition: number;
  /** 文字嵌入（行内图），对照旧 View 的 ImageColumn：宽恒为一个字符格。 */
  readonly inline: boolean;
  /** 行内图按整行高度命中，绘制仍使用 bounds；独立图默认命中自身。 */
  readonly touchBounds: ReaderRect;

  constructor(options: ReaderElementImageOptions) {
    this.kind = "Image";
    this.bounds = options.bounds;
    this.source = options.source;
    this.action = options.action !== undefined ? options.action : null;
    this.chapterPosition = options.chapterPosition ?? 0;
    this.inline = options.inline ?? false;
    this.touchBounds = options.touchBounds !== undefined ? options.touchBounds : options.bounds;
  }

  copy(patch: ReaderElementImagePatch): ReaderElementImage {
    return new ReaderElementImage({
      bounds: patch.bounds ?? this.bounds,
      source: patch.source ?? this.source,
      action: patch.action !== undefined ? patch.action : this.action,
      chapterPosition: patch.chapterPosition ?? this.chapterPosition,
      inline: patch.inline ?? this.inline,
      touchBounds: patch.touchBounds ?? this.touchBounds,
    });
  }
}

/** ReaderElementReview 的构造参数。 */
export interface ReaderElementReviewOptions {
  bounds: ReaderRect;
  count: number;
  paragraphIndex: number;
  baselinePx?: number;
  textSizePx?: number;
}

/** ReaderElementReview 的 copy 补丁（语义等同 Partial<ReaderElementReview>，全部字段可选）。 */
export interface ReaderElementReviewPatch {
  bounds?: ReaderRect;
  count?: number;
  paragraphIndex?: number;
  baselinePx?: number;
  textSizePx?: number;
}

export class ReaderElementReview {
  readonly kind: "Review";
  readonly bounds: ReaderRect;
  readonly count: number;
  readonly paragraphIndex: number;
  readonly baselinePx: number;
  readonly textSizePx: number;

  constructor(options: ReaderElementReviewOptions) {
    this.kind = "Review";
    this.bounds = options.bounds;
    this.count = options.count;
    this.paragraphIndex = options.paragraphIndex;
    this.baselinePx = options.baselinePx !== undefined ? options.baselinePx : options.bounds.bottom;
    this.textSizePx = options.textSizePx !== undefined ? options.textSizePx : options.bounds.height;
  }

  copy(patch: ReaderElementReviewPatch): ReaderElementReview {
    return new ReaderElementReview({
      bounds: patch.bounds ?? this.bounds,
      count: patch.count ?? this.count,
      paragraphIndex: patch.paragraphIndex ?? this.paragraphIndex,
      baselinePx: patch.baselinePx ?? this.baselinePx,
      textSizePx: patch.textSizePx ?? this.textSizePx,
    });
  }
}

/** ReaderElementAction 的构造参数。 */
export interface ReaderElementActionOptions {
  bounds: ReaderRect;
  key: string;
}

/** ReaderElementAction 的 copy 补丁（语义等同 Partial<ReaderElementAction>，全部字段可选）。 */
export interface ReaderElementActionPatch {
  bounds?: ReaderRect;
  key?: string;
}

export class ReaderElementAction {
  readonly kind: "Action";
  readonly bounds: ReaderRect;
  readonly key: string;

  constructor(options: ReaderElementActionOptions) {
    this.kind = "Action";
    this.bounds = options.bounds;
    this.key = options.key;
  }

  copy(patch: ReaderElementActionPatch): ReaderElementAction {
    return new ReaderElementAction({
      bounds: patch.bounds ?? this.bounds,
      key: patch.key ?? this.key,
    });
  }
}

/** ReaderElementRoleCast 的构造参数。 */
export interface ReaderElementRoleCastOptions {
  bounds: ReaderRect;
  name: string;
  voicePoolLabel: string;
  avatarUri: string;
  assigned: boolean;
  voiceEffectMark: boolean;
  quoteOrdinal: number;
  characterId: string;
  chapterPosition: number;
}

/** ReaderElementRoleCast 的 copy 补丁（语义等同 Partial<ReaderElementRoleCast>，全部字段可选）。 */
export interface ReaderElementRoleCastPatch {
  bounds?: ReaderRect;
  name?: string;
  voicePoolLabel?: string;
  avatarUri?: string;
  assigned?: boolean;
  voiceEffectMark?: boolean;
  quoteOrdinal?: number;
  characterId?: string;
  chapterPosition?: number;
}

export class ReaderElementRoleCast {
  readonly kind: "RoleCast";
  readonly bounds: ReaderRect;
  readonly name: string;
  readonly voicePoolLabel: string;
  readonly avatarUri: string;
  readonly assigned: boolean;
  readonly voiceEffectMark: boolean;
  readonly quoteOrdinal: number;
  readonly characterId: string;
  readonly chapterPosition: number;

  constructor(options: ReaderElementRoleCastOptions) {
    this.kind = "RoleCast";
    this.bounds = options.bounds;
    this.name = options.name;
    this.voicePoolLabel = options.voicePoolLabel;
    this.avatarUri = options.avatarUri;
    this.assigned = options.assigned;
    this.voiceEffectMark = options.voiceEffectMark;
    this.quoteOrdinal = options.quoteOrdinal;
    this.characterId = options.characterId;
    this.chapterPosition = options.chapterPosition;
  }

  copy(patch: ReaderElementRoleCastPatch): ReaderElementRoleCast {
    return new ReaderElementRoleCast({
      bounds: patch.bounds ?? this.bounds,
      name: patch.name ?? this.name,
      voicePoolLabel: patch.voicePoolLabel ?? this.voicePoolLabel,
      avatarUri: patch.avatarUri ?? this.avatarUri,
      assigned: patch.assigned ?? this.assigned,
      voiceEffectMark: patch.voiceEffectMark ?? this.voiceEffectMark,
      quoteOrdinal: patch.quoteOrdinal ?? this.quoteOrdinal,
      characterId: patch.characterId ?? this.characterId,
      chapterPosition: patch.chapterPosition ?? this.chapterPosition,
    });
  }
}

/** ReaderElementBgmScene 的构造参数。 */
export interface ReaderElementBgmSceneOptions {
  bounds: ReaderRect;
  paragraphIndex: number;
  poolName: string;
  trackName: string;
  chapterPosition: number;
}

/** ReaderElementBgmScene 的 copy 补丁（语义等同 Partial<ReaderElementBgmScene>，全部字段可选）。 */
export interface ReaderElementBgmScenePatch {
  bounds?: ReaderRect;
  paragraphIndex?: number;
  poolName?: string;
  trackName?: string;
  chapterPosition?: number;
}

export class ReaderElementBgmScene {
  readonly kind: "BgmScene";
  readonly bounds: ReaderRect;
  readonly paragraphIndex: number;
  readonly poolName: string;
  readonly trackName: string;
  readonly chapterPosition: number;

  constructor(options: ReaderElementBgmSceneOptions) {
    this.kind = "BgmScene";
    this.bounds = options.bounds;
    this.paragraphIndex = options.paragraphIndex;
    this.poolName = options.poolName;
    this.trackName = options.trackName;
    this.chapterPosition = options.chapterPosition;
  }

  copy(patch: ReaderElementBgmScenePatch): ReaderElementBgmScene {
    return new ReaderElementBgmScene({
      bounds: patch.bounds ?? this.bounds,
      paragraphIndex: patch.paragraphIndex ?? this.paragraphIndex,
      poolName: patch.poolName ?? this.poolName,
      trackName: patch.trackName ?? this.trackName,
      chapterPosition: patch.chapterPosition ?? this.chapterPosition,
    });
  }
}

/** ReaderElementSpacer 的构造参数。 */
export interface ReaderElementSpacerOptions {
  bounds: ReaderRect;
  chapterPosition: number;
  paragraphIndex: number;
  semanticLength?: number;
}

/** ReaderElementSpacer 的 copy 补丁（语义等同 Partial<ReaderElementSpacer>，全部字段可选）。 */
export interface ReaderElementSpacerPatch {
  bounds?: ReaderRect;
  chapterPosition?: number;
  paragraphIndex?: number;
  semanticLength?: number;
}

export class ReaderElementSpacer {
  readonly kind: "Spacer";
  readonly bounds: ReaderRect;
  readonly chapterPosition: number;
  readonly paragraphIndex: number;
  /** Visual-only rows keep a navigation anchor without consuming a body character. */
  readonly semanticLength: number;

  constructor(options: ReaderElementSpacerOptions) {
    this.kind = "Spacer";
    this.bounds = options.bounds;
    this.chapterPosition = options.chapterPosition;
    this.paragraphIndex = options.paragraphIndex;
    this.semanticLength = options.semanticLength ?? 1;
  }

  copy(patch: ReaderElementSpacerPatch): ReaderElementSpacer {
    return new ReaderElementSpacer({
      bounds: patch.bounds ?? this.bounds,
      chapterPosition: patch.chapterPosition ?? this.chapterPosition,
      paragraphIndex: patch.paragraphIndex ?? this.paragraphIndex,
      semanticLength: patch.semanticLength ?? this.semanticLength,
    });
  }
}

/** ReaderElementParagraphMarker 的构造参数。 */
export interface ReaderElementParagraphMarkerOptions {
  bounds: ReaderRect;
  colorArgb: number;
  strokeWidthPx: number;
  circular: boolean;
  label?: string | null;
  textSizePx?: number;
}

/** ReaderElementParagraphMarker 的 copy 补丁（语义等同 Partial<ReaderElementParagraphMarker>，全部字段可选）。 */
export interface ReaderElementParagraphMarkerPatch {
  bounds?: ReaderRect;
  colorArgb?: number;
  strokeWidthPx?: number;
  circular?: boolean;
  label?: string | null;
  textSizePx?: number;
}

export class ReaderElementParagraphMarker {
  readonly kind: "ParagraphMarker";
  readonly bounds: ReaderRect;
  readonly colorArgb: number;
  readonly strokeWidthPx: number;
  readonly circular: boolean;
  readonly label: string | null;
  readonly textSizePx: number;

  constructor(options: ReaderElementParagraphMarkerOptions) {
    this.kind = "ParagraphMarker";
    this.bounds = options.bounds;
    this.colorArgb = options.colorArgb;
    this.strokeWidthPx = options.strokeWidthPx;
    this.circular = options.circular;
    this.label = options.label !== undefined ? options.label : null;
    this.textSizePx = options.textSizePx ?? 0;
  }

  copy(patch: ReaderElementParagraphMarkerPatch): ReaderElementParagraphMarker {
    return new ReaderElementParagraphMarker({
      bounds: patch.bounds ?? this.bounds,
      colorArgb: patch.colorArgb ?? this.colorArgb,
      strokeWidthPx: patch.strokeWidthPx ?? this.strokeWidthPx,
      circular: patch.circular ?? this.circular,
      label: patch.label !== undefined ? patch.label : this.label,
      textSizePx: patch.textSizePx ?? this.textSizePx,
    });
  }
}

/** ReaderElementRule 的构造参数。 */
export interface ReaderElementRuleOptions {
  bounds: ReaderRect;
  colorArgb: number;
  widthPx: number;
  dashed: boolean;
  dashOnPx?: number;
  dashOffPx?: number;
  overlayStyledUnderline?: boolean;
}

/** ReaderElementRule 的 copy 补丁（语义等同 Partial<ReaderElementRule>，全部字段可选）。 */
export interface ReaderElementRulePatch {
  bounds?: ReaderRect;
  colorArgb?: number;
  widthPx?: number;
  dashed?: boolean;
  dashOnPx?: number;
  dashOffPx?: number;
  overlayStyledUnderline?: boolean;
}

export class ReaderElementRule {
  readonly kind: "Rule";
  readonly bounds: ReaderRect;
  readonly colorArgb: number;
  readonly widthPx: number;
  readonly dashed: boolean;
  readonly dashOnPx: number;
  readonly dashOffPx: number;
  readonly overlayStyledUnderline: boolean;

  constructor(options: ReaderElementRuleOptions) {
    this.kind = "Rule";
    this.bounds = options.bounds;
    this.colorArgb = options.colorArgb;
    this.widthPx = options.widthPx;
    this.dashed = options.dashed;
    this.dashOnPx = options.dashOnPx ?? 6;
    this.dashOffPx = options.dashOffPx ?? 6;
    this.overlayStyledUnderline = options.overlayStyledUnderline ?? false;
  }

  copy(patch: ReaderElementRulePatch): ReaderElementRule {
    return new ReaderElementRule({
      bounds: patch.bounds ?? this.bounds,
      colorArgb: patch.colorArgb ?? this.colorArgb,
      widthPx: patch.widthPx ?? this.widthPx,
      dashed: patch.dashed ?? this.dashed,
      dashOnPx: patch.dashOnPx ?? this.dashOnPx,
      dashOffPx: patch.dashOffPx ?? this.dashOffPx,
      overlayStyledUnderline: patch.overlayStyledUnderline ?? this.overlayStyledUnderline,
    });
  }
}

export type ReaderElement =
  | ReaderElementText
  | ReaderElementImage
  | ReaderElementReview
  | ReaderElementAction
  | ReaderElementRoleCast
  | ReaderElementBgmScene
  | ReaderElementSpacer
  | ReaderElementParagraphMarker
  | ReaderElementRule;

/** 原来的 ReaderElement["kind"] 是索引访问类型（ArkTS 不支持），改为显式联合。 */
export type ReaderElementKind =
  | "Text"
  | "Image"
  | "Review"
  | "Action"
  | "RoleCast"
  | "BgmScene"
  | "Spacer"
  | "ParagraphMarker"
  | "Rule";

/** ReaderPage 的构造参数。 */
export interface ReaderPageOptions {
  id: ReaderPageId;
  chapterTitle: string;
  text: string;
  widthPx: number;
  heightPx: number;
  contentTopPx: number;
  contentBottomPx: number;
  elements: ReaderElement[];
  revision: number;
  layoutRevision?: number;
  scrollExtentPx?: number;
  decoration?: ReaderPageDecoration;
  inlineImagesPreserveScrollLine?: boolean;
  emphasisUnderlineStyle?: ReaderEmphasisUnderline | null;
  searchStart?: number | null;
  searchEndInclusive?: number | null;
  searchIsTitle?: boolean;
  readAloudParagraphIndex?: number | null;
  isPlaceholder?: boolean;
  contentLeftPx?: number;
  contentRightPx?: number;
}

/** ReaderPage 的 copy 补丁（语义等同 Partial<ReaderPage>，全部字段可选）。 */
export interface ReaderPagePatch {
  id?: ReaderPageId;
  chapterTitle?: string;
  text?: string;
  widthPx?: number;
  heightPx?: number;
  contentTopPx?: number;
  contentBottomPx?: number;
  elements?: ReaderElement[];
  revision?: number;
  layoutRevision?: number;
  scrollExtentPx?: number;
  decoration?: ReaderPageDecoration;
  inlineImagesPreserveScrollLine?: boolean;
  emphasisUnderlineStyle?: ReaderEmphasisUnderline | null;
  searchStart?: number | null;
  searchEndInclusive?: number | null;
  searchIsTitle?: boolean;
  readAloudParagraphIndex?: number | null;
  isPlaceholder?: boolean;
  contentLeftPx?: number;
  contentRightPx?: number;
}

export class ReaderPage {
  readonly id: ReaderPageId;
  readonly chapterTitle: string;
  readonly text: string;
  readonly widthPx: number;
  readonly heightPx: number;
  readonly contentTopPx: number;
  readonly contentBottomPx: number;
  readonly elements: ReaderElement[];
  readonly revision: number;
  /** Changes only when geometry/pagination changes; visual-only refreshes keep this stable. */
  readonly layoutRevision: number;
  readonly scrollExtentPx: number;
  readonly decoration: ReaderPageDecoration;
  readonly inlineImagesPreserveScrollLine: boolean;
  readonly emphasisUnderlineStyle: ReaderEmphasisUnderline | null;
  /** Dynamic search range, kept separate from immutable layout elements. */
  readonly searchStart: number | null;
  readonly searchEndInclusive: number | null;
  readonly searchIsTitle: boolean;
  readonly readAloudParagraphIndex: number | null;
  readonly isPlaceholder: boolean;
  readonly contentLeftPx: number;
  readonly contentRightPx: number;

  constructor(options: ReaderPageOptions) {
    this.id = options.id;
    this.chapterTitle = options.chapterTitle;
    this.text = options.text;
    this.widthPx = options.widthPx;
    this.heightPx = options.heightPx;
    this.contentTopPx = options.contentTopPx;
    this.contentBottomPx = options.contentBottomPx;
    this.elements = options.elements;
    this.revision = options.revision;
    this.layoutRevision = options.layoutRevision ?? options.revision;
    this.scrollExtentPx = options.scrollExtentPx ?? options.heightPx;
    this.decoration = options.decoration ?? new ReaderPageDecoration({});
    this.inlineImagesPreserveScrollLine = options.inlineImagesPreserveScrollLine ?? true;
    this.emphasisUnderlineStyle = options.emphasisUnderlineStyle !== undefined
      ? options.emphasisUnderlineStyle
      : null;
    this.searchStart = options.searchStart !== undefined ? options.searchStart : null;
    this.searchEndInclusive = options.searchEndInclusive !== undefined ? options.searchEndInclusive : null;
    this.searchIsTitle = options.searchIsTitle ?? false;
    this.readAloudParagraphIndex = options.readAloudParagraphIndex !== undefined
      ? options.readAloudParagraphIndex
      : null;
    this.isPlaceholder = options.isPlaceholder ?? false;
    this.contentLeftPx = options.contentLeftPx ?? 0;
    this.contentRightPx = options.contentRightPx ?? options.widthPx;
  }

  elementAt(x: number, y: number): ReaderElement | null {
    for (const element of this.elements) {
      const bounds = element.kind === "Image" ? element.touchBounds : element.bounds;
      if (bounds.contains(x, y)) return element;
    }
    return null;
  }

  hasSameGeometryAs(other: ReaderPage): boolean {
    if (!(this.id.chapterIndex === other.id.chapterIndex && this.id.pageIndex === other.id.pageIndex)) {
      return false;
    }
    if (this.widthPx !== other.widthPx || this.heightPx !== other.heightPx ||
      this.contentTopPx !== other.contentTopPx || this.contentBottomPx !== other.contentBottomPx ||
      this.scrollExtentPx !== other.scrollExtentPx ||
      this.elements.length !== other.elements.length) {
      return false;
    }
    for (let index = 0; index < this.elements.length; index++) {
      const left = this.elements[index];
      const right = other.elements[index];
      if (left.constructor !== right.constructor) return false;
      if (!left.bounds.equals(right.bounds)) return false;
    }
    return true;
  }

  copy(patch: ReaderPagePatch): ReaderPage {
    return new ReaderPage({
      id: patch.id ?? this.id,
      chapterTitle: patch.chapterTitle ?? this.chapterTitle,
      text: patch.text ?? this.text,
      widthPx: patch.widthPx ?? this.widthPx,
      heightPx: patch.heightPx ?? this.heightPx,
      contentTopPx: patch.contentTopPx ?? this.contentTopPx,
      contentBottomPx: patch.contentBottomPx ?? this.contentBottomPx,
      elements: patch.elements ?? this.elements,
      revision: patch.revision ?? this.revision,
      layoutRevision: patch.layoutRevision ?? this.layoutRevision,
      scrollExtentPx: patch.scrollExtentPx ?? this.scrollExtentPx,
      decoration: patch.decoration ?? this.decoration,
      inlineImagesPreserveScrollLine: patch.inlineImagesPreserveScrollLine ?? this.inlineImagesPreserveScrollLine,
      emphasisUnderlineStyle: patch.emphasisUnderlineStyle !== undefined
        ? patch.emphasisUnderlineStyle
        : this.emphasisUnderlineStyle,
      searchStart: patch.searchStart !== undefined ? patch.searchStart : this.searchStart,
      searchEndInclusive: patch.searchEndInclusive !== undefined ? patch.searchEndInclusive : this.searchEndInclusive,
      searchIsTitle: patch.searchIsTitle ?? this.searchIsTitle,
      readAloudParagraphIndex: patch.readAloudParagraphIndex !== undefined
        ? patch.readAloudParagraphIndex
        : this.readAloudParagraphIndex,
      isPlaceholder: patch.isPlaceholder ?? this.isPlaceholder,
      contentLeftPx: patch.contentLeftPx ?? this.contentLeftPx,
      contentRightPx: patch.contentRightPx ?? this.contentRightPx,
    });
  }
}

/** ReaderPageWindow 的构造参数。 */
export interface ReaderPageWindowOptions {
  previous?: ReaderPage | null;
  current?: ReaderPage | null;
  next?: ReaderPage | null;
  nextPlus?: ReaderPage | null;
}

/** ReaderPageWindow 的 copy 补丁（语义等同 Partial<ReaderPageWindow>，全部字段可选）。 */
export interface ReaderPageWindowPatch {
  previous?: ReaderPage | null;
  current?: ReaderPage | null;
  next?: ReaderPage | null;
  nextPlus?: ReaderPage | null;
}

export class ReaderPageWindow {
  readonly previous: ReaderPage | null;
  readonly current: ReaderPage | null;
  readonly next: ReaderPage | null;
  /** 下下页：滚动视口可露出它；分页模式仅将其作为预热页。 */
  readonly nextPlus: ReaderPage | null;

  constructor(options: ReaderPageWindowOptions) {
    this.previous = options.previous !== undefined ? options.previous : null;
    this.current = options.current !== undefined ? options.current : null;
    this.next = options.next !== undefined ? options.next : null;
    this.nextPlus = options.nextPlus !== undefined ? options.nextPlus : null;
  }

  copy(patch: ReaderPageWindowPatch): ReaderPageWindow {
    return new ReaderPageWindow({
      previous: patch.previous !== undefined ? patch.previous : this.previous,
      current: patch.current !== undefined ? patch.current : this.current,
      next: patch.next !== undefined ? patch.next : this.next,
      nextPlus: patch.nextPlus !== undefined ? patch.nextPlus : this.nextPlus,
    });
  }
}

export type ReaderTipAlignmentValue = "START" | "CENTER" | "END";

/** ReaderTipAlignment 常量的声明类型：ArkTS 不接受 as const，改为显式 interface。 */
export interface ReaderTipAlignmentMap {
  readonly START: ReaderTipAlignmentValue;
  readonly CENTER: ReaderTipAlignmentValue;
  readonly END: ReaderTipAlignmentValue;
}

export const ReaderTipAlignment: ReaderTipAlignmentMap = {
  START: "START",
  CENTER: "CENTER",
  END: "END",
};

export type ReaderTipVisualValue =
  | "TEXT"
  | "BATTERY_OUTER"
  | "BATTERY_INNER"
  | "BATTERY_ICON"
  | "BATTERY_CLASSIC"
  | "ARROW";

/** ReaderTipVisual 常量的声明类型：ArkTS 不接受 as const，改为显式 interface。 */
export interface ReaderTipVisualMap {
  readonly TEXT: ReaderTipVisualValue;
  readonly BATTERY_OUTER: ReaderTipVisualValue;
  readonly BATTERY_INNER: ReaderTipVisualValue;
  readonly BATTERY_ICON: ReaderTipVisualValue;
  readonly BATTERY_CLASSIC: ReaderTipVisualValue;
  readonly ARROW: ReaderTipVisualValue;
}

export const ReaderTipVisual: ReaderTipVisualMap = {
  TEXT: "TEXT",
  BATTERY_OUTER: "BATTERY_OUTER",
  BATTERY_INNER: "BATTERY_INNER",
  BATTERY_ICON: "BATTERY_ICON",
  BATTERY_CLASSIC: "BATTERY_CLASSIC",
  ARROW: "ARROW",
};

/** ReaderPageTip 的构造参数。 */
export interface ReaderPageTipOptions {
  text: string;
  alignment: ReaderTipAlignmentValue;
  visual?: ReaderTipVisualValue;
  batteryPercent?: number;
}

/** ReaderPageTip 的 copy 补丁（语义等同 Partial<ReaderPageTip>，全部字段可选）。 */
export interface ReaderPageTipPatch {
  text?: string;
  alignment?: ReaderTipAlignmentValue;
  visual?: ReaderTipVisualValue;
  batteryPercent?: number;
}

export class ReaderPageTip {
  readonly text: string;
  readonly alignment: ReaderTipAlignmentValue;
  readonly visual: ReaderTipVisualValue;
  readonly batteryPercent: number;

  constructor(options: ReaderPageTipOptions) {
    this.text = options.text;
    this.alignment = options.alignment;
    this.visual = options.visual ?? ReaderTipVisual.TEXT;
    this.batteryPercent = options.batteryPercent ?? 0;
  }

  copy(patch: ReaderPageTipPatch): ReaderPageTip {
    return new ReaderPageTip({
      text: patch.text ?? this.text,
      alignment: patch.alignment ?? this.alignment,
      visual: patch.visual ?? this.visual,
      batteryPercent: patch.batteryPercent ?? this.batteryPercent,
    });
  }
}

/** ReaderTipRow 的构造参数。 */
export interface ReaderTipRowOptions {
  visible: boolean;
  tips: ReaderPageTip[];
  colorArgb: number;
  fontSizePx: number;
  fontPath: string;
  paddingLeftPx: number;
  paddingTopPx: number;
  paddingRightPx: number;
  paddingBottomPx: number;
  dividerColorArgb: number | null;
  fontFamily?: string;
  insetLeftPx?: number;
  insetRightPx?: number;
}

/** ReaderTipRow 的 copy 补丁（语义等同 Partial<ReaderTipRow>，全部字段可选）。 */
export interface ReaderTipRowPatch {
  visible?: boolean;
  tips?: ReaderPageTip[];
  colorArgb?: number;
  fontSizePx?: number;
  fontPath?: string;
  paddingLeftPx?: number;
  paddingTopPx?: number;
  paddingRightPx?: number;
  paddingBottomPx?: number;
  dividerColorArgb?: number | null;
  fontFamily?: string;
  insetLeftPx?: number;
  insetRightPx?: number;
}

export class ReaderTipRow {
  readonly visible: boolean;
  readonly tips: ReaderPageTip[];
  readonly colorArgb: number;
  readonly fontSizePx: number;
  readonly fontPath: string;
  readonly paddingLeftPx: number;
  readonly paddingTopPx: number;
  readonly paddingRightPx: number;
  readonly paddingBottomPx: number;
  readonly dividerColorArgb: number | null;
  /** 未设页眉页脚字体时回落正文字体族。 */
  readonly fontFamily: string;
  /** 根层安全区内缩：分隔线只画在内缩后的宽度里。 */
  readonly insetLeftPx: number;
  readonly insetRightPx: number;

  constructor(options: ReaderTipRowOptions) {
    this.visible = options.visible;
    this.tips = options.tips;
    this.colorArgb = options.colorArgb;
    this.fontSizePx = options.fontSizePx;
    this.fontPath = options.fontPath;
    this.paddingLeftPx = options.paddingLeftPx;
    this.paddingTopPx = options.paddingTopPx;
    this.paddingRightPx = options.paddingRightPx;
    this.paddingBottomPx = options.paddingBottomPx;
    this.dividerColorArgb = options.dividerColorArgb;
    this.fontFamily = options.fontFamily ?? "sans-serif";
    this.insetLeftPx = options.insetLeftPx ?? 0;
    this.insetRightPx = options.insetRightPx ?? 0;
  }

  copy(patch: ReaderTipRowPatch): ReaderTipRow {
    return new ReaderTipRow({
      visible: patch.visible ?? this.visible,
      tips: patch.tips ?? this.tips,
      colorArgb: patch.colorArgb ?? this.colorArgb,
      fontSizePx: patch.fontSizePx ?? this.fontSizePx,
      fontPath: patch.fontPath ?? this.fontPath,
      paddingLeftPx: patch.paddingLeftPx ?? this.paddingLeftPx,
      paddingTopPx: patch.paddingTopPx ?? this.paddingTopPx,
      paddingRightPx: patch.paddingRightPx ?? this.paddingRightPx,
      paddingBottomPx: patch.paddingBottomPx ?? this.paddingBottomPx,
      dividerColorArgb: patch.dividerColorArgb !== undefined ? patch.dividerColorArgb : this.dividerColorArgb,
      fontFamily: patch.fontFamily ?? this.fontFamily,
      insetLeftPx: patch.insetLeftPx ?? this.insetLeftPx,
      insetRightPx: patch.insetRightPx ?? this.insetRightPx,
    });
  }
}

/** ReaderPageDecoration 的构造参数。 */
export interface ReaderPageDecorationOptions {
  header?: ReaderTipRow | null;
  footer?: ReaderTipRow | null;
  bookmarkBadge?: ReaderBookmarkBadge | null;
}

/** ReaderPageDecoration 的 copy 补丁（语义等同 Partial<ReaderPageDecoration>，全部字段可选）。 */
export interface ReaderPageDecorationPatch {
  header?: ReaderTipRow | null;
  footer?: ReaderTipRow | null;
  bookmarkBadge?: ReaderBookmarkBadge | null;
}

export class ReaderPageDecoration {
  readonly header: ReaderTipRow | null;
  readonly footer: ReaderTipRow | null;
  readonly bookmarkBadge: ReaderBookmarkBadge | null;

  constructor(options: ReaderPageDecorationOptions) {
    this.header = options.header !== undefined ? options.header : null;
    this.footer = options.footer !== undefined ? options.footer : null;
    this.bookmarkBadge = options.bookmarkBadge !== undefined ? options.bookmarkBadge : null;
  }

  copy(patch: ReaderPageDecorationPatch): ReaderPageDecoration {
    return new ReaderPageDecoration({
      header: patch.header !== undefined ? patch.header : this.header,
      footer: patch.footer !== undefined ? patch.footer : this.footer,
      bookmarkBadge: patch.bookmarkBadge !== undefined ? patch.bookmarkBadge : this.bookmarkBadge,
    });
  }
}
