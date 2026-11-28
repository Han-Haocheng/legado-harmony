// 由 app/feature/reader/core/layout/ReaderPaginator.kt、ReaderPage.kt（core/model）逐行转写
// （第三层 · 渲染核心：分页几何 / 算位置）。测量输入由调用方构造，本文件不读字体、不读
// Paint / StaticLayout / Canvas、不读 locale；全部浮点运算按 IEEE-754 单精度推进（F = fround），
// 与 Kotlin Float 逐位一致，证据见 cases/reader-paginator/README.md「元素字段集」。
//
// 转写面（本文件只转被测主体真正消费的声明）：
//   ReaderPaginator（paginateBlocks / ReaderPaginationSession）、ReaderPaginationConfig、
//   ReaderPageUnderline、ReaderMeasuredBlock、ReaderMeasuredInlineItem、ReaderCastOptions/Profile、
//   ReaderPage / ReaderElement / ReaderRect / ReaderTextStyle（含 underline / shadow /
//   backgroundImage 与 frame*Px 几何辅助）、ReaderParagraphDecoration(Kind)、
//   ChineseLineBreaker（见 ./lineBreaker.ts，与 chinese-line-breaker 切片同源）。
// 未转：ReaderCharacterStyle.kt 的样式解析（分页器只把它当类型，不读 bubbles）、
//   ReaderEmphasisUnderlineRun.kt 的整行下划线回溯（分页器只透传 emphasisUnderlineStyle）、
//   ReaderBookmarkBadge.kt（分页器不读）、ReaderChapterBlockMeasurer.kt（测量面，只取两个声明）。

import { ChineseLineBreaker, isWordSpace } from "./lineBreaker.ts";

const F: (value: number) => number = Math.fround;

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

  width(): number {
    return F(this.right - this.left);
  }

  height(): number {
    return F(this.bottom - this.top);
  }

  offsetY(deltaY: number): ReaderRect {
    return new ReaderRect(this.left, F(this.top + deltaY), this.right, F(this.bottom + deltaY));
  }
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

  constructor(
    mode: number,
    colorArgb: number,
    widthPx: number,
    offsetPx: number,
    svgPath: string,
    dashOnPx: number,
    dashOffPx: number,
    waveAmplitudePx: number,
    waveLengthPx: number,
    doubleLineGapPx: number,
  ) {
    this.mode = mode;
    this.colorArgb = colorArgb;
    this.widthPx = widthPx;
    this.offsetPx = offsetPx;
    this.svgPath = svgPath;
    this.dashOnPx = dashOnPx;
    this.dashOffPx = dashOffPx;
    this.waveAmplitudePx = waveAmplitudePx;
    this.waveLengthPx = waveLengthPx;
    this.doubleLineGapPx = doubleLineGapPx;
  }
}

export class ReaderTextShadow {
  readonly colorArgb: number;
  readonly radiusPx: number;
  readonly dxPx: number;
  readonly dyPx: number;

  constructor(colorArgb: number, radiusPx: number, dxPx: number, dyPx: number) {
    this.colorArgb = colorArgb;
    this.radiusPx = radiusPx;
    this.dxPx = dxPx;
    this.dyPx = dyPx;
  }
}

export class ReaderTextBackgroundImage {
  readonly source: string;
  readonly fit: number;
  readonly scale: number;
  readonly ninePatchLeft: number;
  readonly ninePatchRight: number;
  readonly ninePatchTop: number;
  readonly ninePatchBottom: number;
  readonly lengthOffsetLeftPx: number;
  readonly lengthOffsetRightPx: number;
  readonly contentInsetLeftPx: number;
  readonly contentInsetRightPx: number;
  readonly contentInsetTopPx: number;
  readonly contentInsetBottomPx: number;
  readonly contentBandHeightPx: number;

  constructor(options: BackgroundImageOptions) {
    this.source = options.source;
    this.fit = options.fit;
    this.scale = options.scale;
    this.ninePatchLeft = options.ninePatchLeft === undefined ? 0.1 : options.ninePatchLeft;
    this.ninePatchRight = options.ninePatchRight === undefined ? 0.1 : options.ninePatchRight;
    this.ninePatchTop = options.ninePatchTop === undefined ? 0.1 : options.ninePatchTop;
    this.ninePatchBottom = options.ninePatchBottom === undefined ? 0.1 : options.ninePatchBottom;
    this.lengthOffsetLeftPx = options.lengthOffsetLeftPx === undefined ? 0 : options.lengthOffsetLeftPx;
    this.lengthOffsetRightPx = options.lengthOffsetRightPx === undefined ? 0 : options.lengthOffsetRightPx;
    this.contentInsetLeftPx = options.contentInsetLeftPx === undefined ? 0 : options.contentInsetLeftPx;
    this.contentInsetRightPx = options.contentInsetRightPx === undefined ? 0 : options.contentInsetRightPx;
    this.contentInsetTopPx = options.contentInsetTopPx === undefined ? 0 : options.contentInsetTopPx;
    this.contentInsetBottomPx = options.contentInsetBottomPx === undefined ? 0 : options.contentInsetBottomPx;
    this.contentBandHeightPx = options.contentBandHeightPx === undefined ? 0 : options.contentBandHeightPx;
  }
}

export interface BackgroundImageOptions {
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

/** 「图片大小」这一栏的取值范围：与另外三种适配共用同一个口径。 */
function sizeFactor(image: ReaderTextBackgroundImage): number {
  return Math.min(Math.max(image.scale, 0.1), 5);
}

/** 整张图的等比缩放倍率（中间带 = 行盒高 × 图片大小）。 */
export function verticalScalePx(image: ReaderTextBackgroundImage, lineHeightPx: number): number {
  if (image.fit !== 3 || image.contentBandHeightPx <= 0 || lineHeightPx <= 0) return 1;
  return F(F(lineHeightPx * sizeFactor(image)) / image.contentBandHeightPx);
}

/** 图片大小 != 1 时中间带多出来（或少掉）的那一截，按上下对称分。 */
export function bandOverhangPx(image: ReaderTextBackgroundImage, lineHeightPx: number): number {
  if (image.fit !== 3) return 0;
  return F(F(lineHeightPx * F(sizeFactor(image) - 1)) / 2);
}

export function frameTopPx(image: ReaderTextBackgroundImage, lineHeightPx: number): number {
  if (image.fit !== 3) return 0;
  return F(bandOverhangPx(image, lineHeightPx) + F(image.contentInsetTopPx * verticalScalePx(image, lineHeightPx)));
}

export function frameBottomPx(image: ReaderTextBackgroundImage, lineHeightPx: number): number {
  if (image.fit !== 3) return 0;
  return F(bandOverhangPx(image, lineHeightPx) + F(image.contentInsetBottomPx * verticalScalePx(image, lineHeightPx)));
}

export function frameLeftPx(image: ReaderTextBackgroundImage, lineHeightPx: number): number {
  if (image.fit !== 3) return 0;
  return F(image.contentInsetLeftPx * verticalScalePx(image, lineHeightPx));
}

export function frameRightPx(image: ReaderTextBackgroundImage, lineHeightPx: number): number {
  if (image.fit !== 3) return 0;
  return F(image.contentInsetRightPx * verticalScalePx(image, lineHeightPx));
}

/** Kotlin data class 的结构等价：背景图 run 的延续判据用它，不能用引用相等。 */
export function sameBackground(a: ReaderTextBackgroundImage | null, b: ReaderTextBackgroundImage | null): boolean {
  if (a === null || b === null) return a === b;
  return a.source === b.source && a.fit === b.fit && a.scale === b.scale &&
    a.ninePatchLeft === b.ninePatchLeft && a.ninePatchRight === b.ninePatchRight &&
    a.ninePatchTop === b.ninePatchTop && a.ninePatchBottom === b.ninePatchBottom &&
    a.lengthOffsetLeftPx === b.lengthOffsetLeftPx && a.lengthOffsetRightPx === b.lengthOffsetRightPx &&
    a.contentInsetLeftPx === b.contentInsetLeftPx && a.contentInsetRightPx === b.contentInsetRightPx &&
    a.contentInsetTopPx === b.contentInsetTopPx && a.contentInsetBottomPx === b.contentInsetBottomPx &&
    a.contentBandHeightPx === b.contentBandHeightPx;
}

export interface StyleOptions {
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

export class ReaderTextStyle {
  readonly colorArgb: number;
  readonly fontSizePx: number;
  readonly fontPath: string;
  readonly fontWeight: number;
  readonly italic: boolean;
  readonly backgroundArgb: number | null;
  readonly borderColorArgb: number | null;
  readonly borderWidthPx: number;
  readonly borderRadiusPx: number;
  readonly underline: ReaderUnderline | null;
  readonly shadow: ReaderTextShadow | null;
  readonly backgroundImage: ReaderTextBackgroundImage | null;
  readonly fontFamily: string;
  readonly linearText: boolean;
  readonly strikeThrough: boolean;
  readonly nativeUnderline: boolean;
  readonly matchSpacingBeforePx: number;
  readonly matchSpacingAfterPx: number;
  readonly linePadTopPx: number;
  readonly linePadBottomPx: number;

  constructor(options: StyleOptions) {
    this.colorArgb = options.colorArgb;
    this.fontSizePx = options.fontSizePx;
    this.fontPath = options.fontPath === undefined ? "" : options.fontPath;
    this.fontWeight = options.fontWeight === undefined ? 400 : options.fontWeight;
    this.italic = options.italic === undefined ? false : options.italic;
    this.backgroundArgb = options.backgroundArgb === undefined ? null : options.backgroundArgb;
    this.borderColorArgb = options.borderColorArgb === undefined ? null : options.borderColorArgb;
    this.borderWidthPx = options.borderWidthPx === undefined ? 0 : options.borderWidthPx;
    this.borderRadiusPx = options.borderRadiusPx === undefined ? 0 : options.borderRadiusPx;
    this.underline = options.underline === undefined ? null : options.underline;
    this.shadow = options.shadow === undefined ? null : options.shadow;
    this.backgroundImage = options.backgroundImage === undefined ? null : options.backgroundImage;
    this.fontFamily = options.fontFamily === undefined ? "sans-serif" : options.fontFamily;
    this.linearText = options.linearText === undefined ? false : options.linearText;
    this.strikeThrough = options.strikeThrough === undefined ? false : options.strikeThrough;
    this.nativeUnderline = options.nativeUnderline === undefined ? false : options.nativeUnderline;
    this.matchSpacingBeforePx = options.matchSpacingBeforePx === undefined ? 0 : options.matchSpacingBeforePx;
    this.matchSpacingAfterPx = options.matchSpacingAfterPx === undefined ? 0 : options.matchSpacingAfterPx;
    this.linePadTopPx = options.linePadTopPx === undefined ? 0 : options.linePadTopPx;
    this.linePadBottomPx = options.linePadBottomPx === undefined ? 0 : options.linePadBottomPx;
  }
}

export class ReaderEmphasisUnderline {
  readonly colorArgb: number;
  readonly widthPx: number;
  readonly bottomOffsetPx: number;

  constructor(colorArgb: number, widthPx: number, bottomOffsetPx: number) {
    this.colorArgb = colorArgb;
    this.widthPx = widthPx;
    this.bottomOffsetPx = bottomOffsetPx;
  }
}

export class ReaderPageUnderline {
  readonly colorArgb: number;
  readonly widthPx: number;
  readonly offsetPx: number;
  readonly extendToColumn: boolean;
  readonly dashed: boolean;
  readonly dashOnPx: number;
  readonly dashOffPx: number;

  constructor(colorArgb: number, widthPx: number, offsetPx: number, extendToColumn: boolean, dashed: boolean, dashOnPx: number, dashOffPx: number) {
    this.colorArgb = colorArgb;
    this.widthPx = widthPx;
    this.offsetPx = offsetPx;
    this.extendToColumn = extendToColumn;
    this.dashed = dashed;
    this.dashOnPx = dashOnPx;
    this.dashOffPx = dashOffPx;
  }
}

export class ReaderCastProfile {
  readonly characterId: string;
  readonly avatarUri: string;

  constructor(characterId: string, avatarUri: string) {
    this.characterId = characterId;
    this.avatarUri = avatarUri;
  }
}

export class ReaderCastOptions {
  readonly enabled: boolean;
  readonly profiles: Map<string, ReaderCastProfile>;

  constructor(enabled: boolean, profiles: Map<string, ReaderCastProfile>) {
    this.enabled = enabled;
    this.profiles = profiles;
  }
}

export class ReaderParagraphDecoration {
  readonly kind: string;
  readonly colorArgb: number | null;
  readonly sizePx: number;
  readonly leadingOffsetPx: number;
  readonly label: string | null;

  constructor(kind: string, colorArgb: number | null, sizePx: number, leadingOffsetPx: number, label: string | null) {
    this.kind = kind;
    this.colorArgb = colorArgb;
    this.sizePx = sizePx;
    this.leadingOffsetPx = leadingOffsetPx;
    this.label = label;
  }
}

export const ALIGN_START: string = "START";
export const ALIGN_CENTER: string = "CENTER";
export const ALIGN_END: string = "END";
export const ALIGN_JUSTIFY: string = "JUSTIFY";

export const SCALE_CONTAIN: string = "CONTAIN_NO_UPSCALE";
export const SCALE_FIT_WIDTH: string = "FIT_WIDTH";
export const SCALE_FIT_PAGE: string = "FIT_PAGE";

export const DECORATION_QUOTE: string = "QUOTE";
export const DECORATION_BULLET: string = "BULLET";

// ---------------- 测量输入（由调用方构造） ----------------

export class ReaderInlineText {
  readonly kind: string = "inlineText";
  readonly value: string;
  readonly widthPx: number;
  readonly style: ReaderTextStyle;
  readonly chapterPosition: number;
  readonly link: string | null;
  readonly markingId: string | null;
  readonly lineHeightPx: number | null;
  readonly baselineOffsetPx: number | null;
  readonly baselineShiftPx: number;

  constructor(
    value: string,
    widthPx: number,
    style: ReaderTextStyle,
    chapterPosition: number,
    link: string | null,
    markingId: string | null,
    lineHeightPx: number | null,
    baselineOffsetPx: number | null,
    baselineShiftPx: number,
  ) {
    this.value = value;
    this.widthPx = widthPx;
    this.style = style;
    this.chapterPosition = chapterPosition;
    this.link = link;
    this.markingId = markingId;
    this.lineHeightPx = lineHeightPx;
    this.baselineOffsetPx = baselineOffsetPx;
    this.baselineShiftPx = baselineShiftPx;
  }
}

export class ReaderInlineImage {
  readonly kind: string = "inlineImage";
  readonly source: string;
  readonly widthPx: number;
  readonly heightPx: number;
  readonly chapterPosition: number;
  readonly action: string | null;

  constructor(source: string, widthPx: number, heightPx: number, chapterPosition: number, action: string | null) {
    this.source = source;
    this.widthPx = widthPx;
    this.heightPx = heightPx;
    this.chapterPosition = chapterPosition;
    this.action = action;
  }
}

export class ReaderInlineRoleCast {
  readonly kind: string = "inlineRoleCast";
  readonly widthPx: number;
  readonly heightPx: number;
  readonly chapterPosition: number;
  readonly raw: string;
  readonly name: string;
  readonly voicePoolLabel: string;
  readonly quoteOrdinal: number;
  readonly voiceEffectMark: boolean;

  constructor(widthPx: number, heightPx: number, chapterPosition: number, raw: string, name: string, voicePoolLabel: string, quoteOrdinal: number, voiceEffectMark: boolean) {
    this.widthPx = widthPx;
    this.heightPx = heightPx;
    this.chapterPosition = chapterPosition;
    this.raw = raw;
    this.name = name;
    this.voicePoolLabel = voicePoolLabel;
    this.quoteOrdinal = quoteOrdinal;
    this.voiceEffectMark = voiceEffectMark;
  }
}

export class ReaderInlineBgmScene {
  readonly kind: string = "inlineBgmScene";
  readonly widthPx: number;
  readonly heightPx: number;
  readonly chapterPosition: number;
  readonly paragraphIndex: number;
  readonly poolName: string;
  readonly trackName: string;

  constructor(widthPx: number, heightPx: number, chapterPosition: number, paragraphIndex: number, poolName: string, trackName: string) {
    this.widthPx = widthPx;
    this.heightPx = heightPx;
    this.chapterPosition = chapterPosition;
    this.paragraphIndex = paragraphIndex;
    this.poolName = poolName;
    this.trackName = trackName;
  }
}

export type ReaderMeasuredInlineItem = ReaderInlineText | ReaderInlineImage | ReaderInlineRoleCast | ReaderInlineBgmScene;

/** 行内项里能自己撑起行高的那几种的像素高。 */
function tallItemHeightPx(item: ReaderMeasuredInlineItem): number {
  if (item instanceof ReaderInlineImage) return item.heightPx;
  if (item instanceof ReaderInlineRoleCast) return item.heightPx;
  if (item instanceof ReaderInlineBgmScene) return item.heightPx;
  return 0;
}

export class ReaderMeasuredImageBlock {
  readonly kind: string = "imageBlock";
  readonly source: string;
  readonly intrinsicWidthPx: number;
  readonly intrinsicHeightPx: number;
  readonly chapterPosition: number;
  readonly action: string | null;
  readonly horizontalAlignment: string;
  readonly scaleMode: string;
  readonly pageBreakBefore: boolean;
  readonly pageBreakAfter: boolean;

  constructor(options: ImageBlockOptions) {
    this.source = options.source;
    this.intrinsicWidthPx = options.intrinsicWidthPx;
    this.intrinsicHeightPx = options.intrinsicHeightPx;
    this.chapterPosition = options.chapterPosition;
    this.action = options.action === undefined ? null : options.action;
    this.horizontalAlignment = options.horizontalAlignment === undefined ? ALIGN_CENTER : options.horizontalAlignment;
    this.scaleMode = options.scaleMode === undefined ? SCALE_CONTAIN : options.scaleMode;
    this.pageBreakBefore = options.pageBreakBefore === undefined ? false : options.pageBreakBefore;
    this.pageBreakAfter = options.pageBreakAfter === undefined ? false : options.pageBreakAfter;
  }
}

export interface ImageBlockOptions {
  source: string;
  intrinsicWidthPx: number;
  intrinsicHeightPx: number;
  chapterPosition: number;
  action?: string | null;
  horizontalAlignment?: string;
  scaleMode?: string;
  pageBreakBefore?: boolean;
  pageBreakAfter?: boolean;
}

export class ReaderMeasuredInlineParagraph {
  readonly kind: string = "inlineParagraph";
  readonly items: Array<ReaderMeasuredInlineItem>;
  readonly indentCharacters: number;
  readonly alignment: string;
  readonly lineHeightPx: number;
  readonly baselineOffsetPx: number;
  readonly baseTextSizePx: number;
  readonly emphasized: boolean;
  readonly titleSpacingScale: number;
  readonly lineSpacingMultiplier: number;
  readonly letterSpacingPx: number | null;
  readonly indentWidthPx: number | null;
  readonly restLineIndentWidthPx: number;
  readonly leadingIndentItems: number;
  readonly decorations: Array<ReaderParagraphDecoration>;
  readonly justifyAtWordBoundaries: boolean;

  constructor(options: ParagraphOptions) {
    this.items = options.items;
    this.indentCharacters = options.indentCharacters === undefined ? 0 : options.indentCharacters;
    this.alignment = options.alignment === undefined ? ALIGN_START : options.alignment;
    this.lineHeightPx = options.lineHeightPx;
    this.baselineOffsetPx = options.baselineOffsetPx;
    this.baseTextSizePx = options.baseTextSizePx;
    this.emphasized = options.emphasized === undefined ? false : options.emphasized;
    this.titleSpacingScale = options.titleSpacingScale === undefined ? 1 : options.titleSpacingScale;
    this.lineSpacingMultiplier = options.lineSpacingMultiplier === undefined ? 1 : options.lineSpacingMultiplier;
    this.letterSpacingPx = options.letterSpacingPx === undefined ? null : options.letterSpacingPx;
    this.indentWidthPx = options.indentWidthPx === undefined ? null : options.indentWidthPx;
    this.restLineIndentWidthPx = options.restLineIndentWidthPx === undefined ? 0 : options.restLineIndentWidthPx;
    this.leadingIndentItems = options.leadingIndentItems === undefined ? 0 : options.leadingIndentItems;
    this.decorations = options.decorations === undefined ? [] : options.decorations;
    this.justifyAtWordBoundaries = options.justifyAtWordBoundaries === undefined ? false : options.justifyAtWordBoundaries;
  }
}

export interface ParagraphOptions {
  items: Array<ReaderMeasuredInlineItem>;
  lineHeightPx: number;
  baselineOffsetPx: number;
  baseTextSizePx: number;
  indentCharacters?: number;
  alignment?: string;
  emphasized?: boolean;
  titleSpacingScale?: number;
  lineSpacingMultiplier?: number;
  letterSpacingPx?: number | null;
  indentWidthPx?: number | null;
  restLineIndentWidthPx?: number;
  leadingIndentItems?: number;
  decorations?: Array<ReaderParagraphDecoration>;
  justifyAtWordBoundaries?: boolean;
}

export class ReaderMeasuredBlankLine {
  readonly kind: string = "blankLine";
  readonly chapterPosition: number;
  readonly lineHeightPx: number;
  readonly lineSpacingMultiplier: number;
  readonly semantic: boolean;

  constructor(chapterPosition: number, lineHeightPx: number, lineSpacingMultiplier: number, semantic: boolean) {
    this.chapterPosition = chapterPosition;
    this.lineHeightPx = lineHeightPx;
    this.lineSpacingMultiplier = lineSpacingMultiplier;
    this.semantic = semantic;
  }
}

export class ReaderMeasuredRule {
  readonly kind: string = "ruleBlock";
  readonly colorArgb: number;
  readonly widthPx: number;
  readonly verticalPaddingPx: number;
  readonly dashed: boolean;
  readonly chapterPosition: number | null;
  readonly semantic: boolean;

  constructor(colorArgb: number, widthPx: number, verticalPaddingPx: number, dashed: boolean, chapterPosition: number | null, semantic: boolean) {
    this.colorArgb = colorArgb;
    this.widthPx = widthPx;
    this.verticalPaddingPx = verticalPaddingPx;
    this.dashed = dashed;
    this.chapterPosition = chapterPosition;
    this.semantic = semantic;
  }
}

export class ReaderMeasuredPageBreak {
  readonly kind: string = "pageBreak";
}

export type ReaderMeasuredBlock =
  | ReaderMeasuredImageBlock
  | ReaderMeasuredInlineParagraph
  | ReaderMeasuredBlankLine
  | ReaderMeasuredRule
  | ReaderMeasuredPageBreak;

// ---------------- 分页输出（ReaderPage / ReaderElement） ----------------

export class ReaderTextElement {
  readonly kind: string = "text";
  readonly bounds: ReaderRect;
  readonly baselinePx: number;
  readonly value: string;
  readonly style: ReaderTextStyle;
  readonly selected: boolean;
  readonly emphasized: boolean;
  readonly link: string | null;
  readonly markingId: string | null;
  readonly chapterPosition: number;
  readonly paragraphIndex: number;
  readonly backgroundFrameTopPx: number;
  readonly backgroundFrameBottomPx: number;
  readonly backgroundFrameLeftPx: number;
  readonly backgroundFrameRightPx: number;
  readonly continuesBackgroundRun: boolean;

  constructor(
    bounds: ReaderRect,
    baselinePx: number,
    value: string,
    style: ReaderTextStyle,
    chapterPosition: number,
    paragraphIndex: number,
    link: string | null,
    markingId: string | null,
    emphasized: boolean,
    backgroundFrameTopPx: number,
    backgroundFrameBottomPx: number,
    backgroundFrameLeftPx: number,
    backgroundFrameRightPx: number,
    continuesBackgroundRun: boolean,
  ) {
    this.bounds = bounds;
    this.baselinePx = baselinePx;
    this.value = value;
    this.style = style;
    this.selected = false;
    this.emphasized = emphasized;
    this.link = link;
    this.markingId = markingId;
    this.chapterPosition = chapterPosition;
    this.paragraphIndex = paragraphIndex;
    this.backgroundFrameTopPx = backgroundFrameTopPx;
    this.backgroundFrameBottomPx = backgroundFrameBottomPx;
    this.backgroundFrameLeftPx = backgroundFrameLeftPx;
    this.backgroundFrameRightPx = backgroundFrameRightPx;
    this.continuesBackgroundRun = continuesBackgroundRun;
  }
}

export class ReaderImageElement {
  readonly kind: string = "image";
  readonly bounds: ReaderRect;
  readonly source: string;
  readonly action: string | null;
  readonly chapterPosition: number;
  readonly inline: boolean;
  readonly touchBounds: ReaderRect;

  constructor(bounds: ReaderRect, source: string, action: string | null, chapterPosition: number, inline: boolean, touchBounds: ReaderRect) {
    this.bounds = bounds;
    this.source = source;
    this.action = action;
    this.chapterPosition = chapterPosition;
    this.inline = inline;
    this.touchBounds = touchBounds;
  }
}

export class ReaderRoleCastElement {
  readonly kind: string = "roleCast";
  readonly bounds: ReaderRect;
  readonly name: string;
  readonly voicePoolLabel: string;
  readonly avatarUri: string;
  readonly assigned: boolean;
  readonly voiceEffectMark: boolean;
  readonly quoteOrdinal: number;
  readonly characterId: string;
  readonly chapterPosition: number;

  constructor(bounds: ReaderRect, name: string, voicePoolLabel: string, avatarUri: string, assigned: boolean, voiceEffectMark: boolean, quoteOrdinal: number, characterId: string, chapterPosition: number) {
    this.bounds = bounds;
    this.name = name;
    this.voicePoolLabel = voicePoolLabel;
    this.avatarUri = avatarUri;
    this.assigned = assigned;
    this.voiceEffectMark = voiceEffectMark;
    this.quoteOrdinal = quoteOrdinal;
    this.characterId = characterId;
    this.chapterPosition = chapterPosition;
  }
}

export class ReaderBgmSceneElement {
  readonly kind: string = "bgmScene";
  readonly bounds: ReaderRect;
  readonly paragraphIndex: number;
  readonly poolName: string;
  readonly trackName: string;
  readonly chapterPosition: number;

  constructor(bounds: ReaderRect, paragraphIndex: number, poolName: string, trackName: string, chapterPosition: number) {
    this.bounds = bounds;
    this.paragraphIndex = paragraphIndex;
    this.poolName = poolName;
    this.trackName = trackName;
    this.chapterPosition = chapterPosition;
  }
}

export class ReaderSpacerElement {
  readonly kind: string = "spacer";
  readonly bounds: ReaderRect;
  readonly chapterPosition: number;
  readonly paragraphIndex: number;
  readonly semanticLength: number;

  constructor(bounds: ReaderRect, chapterPosition: number, paragraphIndex: number, semanticLength: number) {
    this.bounds = bounds;
    this.chapterPosition = chapterPosition;
    this.paragraphIndex = paragraphIndex;
    this.semanticLength = semanticLength;
  }
}

export class ReaderParagraphMarkerElement {
  readonly kind: string = "paragraphMarker";
  readonly bounds: ReaderRect;
  readonly colorArgb: number;
  readonly strokeWidthPx: number;
  readonly circular: boolean;
  readonly label: string | null;
  readonly textSizePx: number;

  constructor(bounds: ReaderRect, colorArgb: number, strokeWidthPx: number, circular: boolean, label: string | null, textSizePx: number) {
    this.bounds = bounds;
    this.colorArgb = colorArgb;
    this.strokeWidthPx = strokeWidthPx;
    this.circular = circular;
    this.label = label;
    this.textSizePx = textSizePx;
  }
}

export class ReaderRuleElement {
  readonly kind: string = "rule";
  readonly bounds: ReaderRect;
  readonly colorArgb: number;
  readonly widthPx: number;
  readonly dashed: boolean;
  readonly dashOnPx: number;
  readonly dashOffPx: number;
  readonly overlayStyledUnderline: boolean;

  constructor(bounds: ReaderRect, colorArgb: number, widthPx: number, dashed: boolean, dashOnPx: number, dashOffPx: number, overlayStyledUnderline: boolean) {
    this.bounds = bounds;
    this.colorArgb = colorArgb;
    this.widthPx = widthPx;
    this.dashed = dashed;
    this.dashOnPx = dashOnPx;
    this.dashOffPx = dashOffPx;
    this.overlayStyledUnderline = overlayStyledUnderline;
  }
}

export type ReaderElement =
  | ReaderTextElement
  | ReaderImageElement
  | ReaderRoleCastElement
  | ReaderBgmSceneElement
  | ReaderSpacerElement
  | ReaderParagraphMarkerElement
  | ReaderRuleElement;

export class ReaderPageId {
  readonly chapterIndex: number;
  readonly pageIndex: number;

  constructor(chapterIndex: number, pageIndex: number) {
    this.chapterIndex = chapterIndex;
    this.pageIndex = pageIndex;
  }
}

export class ReaderPage {
  readonly id: ReaderPageId;
  readonly chapterTitle: string;
  readonly text: string;
  readonly widthPx: number;
  readonly heightPx: number;
  readonly contentTopPx: number;
  readonly contentBottomPx: number;
  readonly contentLeftPx: number;
  readonly contentRightPx: number;
  readonly elements: Array<ReaderElement>;
  readonly revision: number;
  readonly layoutRevision: number;
  readonly scrollExtentPx: number;
  readonly emphasisUnderlineStyle: ReaderEmphasisUnderline | null;

  constructor(options: ReaderPageOptions) {
    this.id = options.id;
    this.chapterTitle = options.chapterTitle;
    this.text = options.text;
    this.widthPx = options.widthPx;
    this.heightPx = options.heightPx;
    this.contentTopPx = options.contentTopPx;
    this.contentBottomPx = options.contentBottomPx;
    this.contentLeftPx = options.contentLeftPx;
    this.contentRightPx = options.contentRightPx;
    this.elements = options.elements;
    this.revision = options.revision;
    this.layoutRevision = options.revision;
    this.scrollExtentPx = options.scrollExtentPx;
    this.emphasisUnderlineStyle = options.emphasisUnderlineStyle;
  }
}

export interface ReaderPageOptions {
  id: ReaderPageId;
  chapterTitle: string;
  text: string;
  widthPx: number;
  heightPx: number;
  contentTopPx: number;
  contentBottomPx: number;
  contentLeftPx: number;
  contentRightPx: number;
  elements: Array<ReaderElement>;
  revision: number;
  scrollExtentPx: number;
  emphasisUnderlineStyle: ReaderEmphasisUnderline | null;
}

// ---------------- 分页配置 ----------------

export interface ConfigOptions {
  chapterIndex?: number;
  chapterTitle?: string;
  viewportWidthPx?: number;
  viewportHeightPx?: number;
  paddingLeftPx?: number;
  paddingTopPx?: number;
  paddingRightPx?: number;
  paddingBottomPx?: number;
  lineHeightPx?: number;
  baselineOffsetPx?: number;
  paragraphSpacingPx?: number;
  letterSpacingPx?: number;
  revision?: number;
  titleTopSpacingPx?: number;
  titleBottomSpacingPx?: number;
  titleParagraphSpacingPx?: number | null;
  titleSegmentSpacingPx?: number;
  titlePageCenterVertical?: boolean;
  columnCount?: number;
  lineSpacingMultiplier?: number;
  continuousScroll?: boolean;
  singleImageStyle?: boolean;
  chapterEndPaddingPx?: number;
  textBottomJustify?: boolean;
  pageUnderline?: ReaderPageUnderline | null;
  inlineImagesPreserveScrollLine?: boolean;
  emphasisUnderlineStyle?: ReaderEmphasisUnderline | null;
  castOptions?: ReaderCastOptions | null;
}

export class ReaderPaginationConfig {
  readonly chapterIndex: number;
  readonly chapterTitle: string;
  readonly viewportWidthPx: number;
  readonly viewportHeightPx: number;
  readonly paddingLeftPx: number;
  readonly paddingTopPx: number;
  readonly paddingRightPx: number;
  readonly paddingBottomPx: number;
  readonly lineHeightPx: number;
  readonly baselineOffsetPx: number;
  readonly paragraphSpacingPx: number;
  readonly letterSpacingPx: number;
  readonly revision: number;
  readonly titleTopSpacingPx: number;
  readonly titleBottomSpacingPx: number;
  readonly titleParagraphSpacingPx: number | null;
  readonly titleSegmentSpacingPx: number;
  readonly titlePageCenterVertical: boolean;
  readonly columnCount: number;
  readonly lineSpacingMultiplier: number;
  readonly continuousScroll: boolean;
  readonly singleImageStyle: boolean;
  readonly chapterEndPaddingPx: number;
  readonly textBottomJustify: boolean;
  readonly pageUnderline: ReaderPageUnderline | null;
  readonly inlineImagesPreserveScrollLine: boolean;
  readonly emphasisUnderlineStyle: ReaderEmphasisUnderline | null;
  readonly castOptions: ReaderCastOptions;
  readonly columnStridePx: number;
  readonly contentWidthPx: number;
  readonly contentBottomPx: number;

  constructor(options: ConfigOptions) {
    this.chapterIndex = options.chapterIndex === undefined ? 0 : options.chapterIndex;
    this.chapterTitle = options.chapterTitle === undefined ? "" : options.chapterTitle;
    this.viewportWidthPx = options.viewportWidthPx === undefined ? 800 : options.viewportWidthPx;
    this.viewportHeightPx = options.viewportHeightPx === undefined ? 1200 : options.viewportHeightPx;
    this.paddingLeftPx = options.paddingLeftPx === undefined ? 20 : options.paddingLeftPx;
    this.paddingTopPx = options.paddingTopPx === undefined ? 40 : options.paddingTopPx;
    this.paddingRightPx = options.paddingRightPx === undefined ? 20 : options.paddingRightPx;
    this.paddingBottomPx = options.paddingBottomPx === undefined ? 40 : options.paddingBottomPx;
    this.lineHeightPx = options.lineHeightPx === undefined ? 120 : options.lineHeightPx;
    this.baselineOffsetPx = options.baselineOffsetPx === undefined ? 96 : options.baselineOffsetPx;
    this.paragraphSpacingPx = options.paragraphSpacingPx === undefined ? 0 : options.paragraphSpacingPx;
    this.letterSpacingPx = options.letterSpacingPx === undefined ? 0 : options.letterSpacingPx;
    this.revision = options.revision === undefined ? 0 : options.revision;
    this.titleTopSpacingPx = options.titleTopSpacingPx === undefined ? 0 : options.titleTopSpacingPx;
    this.titleBottomSpacingPx = options.titleBottomSpacingPx === undefined ? 0 : options.titleBottomSpacingPx;
    this.titleParagraphSpacingPx = options.titleParagraphSpacingPx === undefined ? null : options.titleParagraphSpacingPx;
    this.titleSegmentSpacingPx = options.titleSegmentSpacingPx === undefined ? 0 : options.titleSegmentSpacingPx;
    this.titlePageCenterVertical = options.titlePageCenterVertical === undefined ? false : options.titlePageCenterVertical;
    this.columnCount = options.columnCount === undefined ? 1 : options.columnCount;
    this.lineSpacingMultiplier = options.lineSpacingMultiplier === undefined ? 1 : options.lineSpacingMultiplier;
    this.continuousScroll = options.continuousScroll === undefined ? false : options.continuousScroll;
    this.singleImageStyle = options.singleImageStyle === undefined ? false : options.singleImageStyle;
    this.chapterEndPaddingPx = options.chapterEndPaddingPx === undefined ? 0 : options.chapterEndPaddingPx;
    this.textBottomJustify = options.textBottomJustify === undefined ? false : options.textBottomJustify;
    this.pageUnderline = options.pageUnderline === undefined ? null : options.pageUnderline;
    this.inlineImagesPreserveScrollLine = options.inlineImagesPreserveScrollLine === undefined ? true : options.inlineImagesPreserveScrollLine;
    this.emphasisUnderlineStyle = options.emphasisUnderlineStyle === undefined ? null : options.emphasisUnderlineStyle;
    this.castOptions = options.castOptions === undefined || options.castOptions === null
      ? new ReaderCastOptions(false, new Map<string, ReaderCastProfile>())
      : options.castOptions;
    if (this.columnCount < 1 || this.columnCount > 2) {
      throw new Error("columnCount 必须落在 1..2");
    }
    // Kotlin: viewportWidthPx / columnCount 是 Int / Int（向零取整）。
    this.columnStridePx = Math.trunc(this.viewportWidthPx / this.columnCount);
    this.contentWidthPx = F(F(this.columnStridePx - this.paddingLeftPx) - this.paddingRightPx);
    if (this.contentWidthPx < 0) this.contentWidthPx = 0;
    const bottom: number = F(this.viewportHeightPx - this.paddingBottomPx);
    this.contentBottomPx = bottom < this.paddingTopPx ? this.paddingTopPx : bottom;
  }
}

// ---------------- 分页会话 ----------------

class ReaderLayoutRow {
  readonly elementStart: number;
  readonly elementEnd: number;
  readonly top: number;
  readonly bottom: number;
  readonly standaloneImage: boolean;

  constructor(elementStart: number, elementEnd: number, top: number, bottom: number, standaloneImage: boolean) {
    this.elementStart = elementStart;
    this.elementEnd = elementEnd;
    this.top = top;
    this.bottom = bottom;
    this.standaloneImage = standaloneImage;
  }
}

function shiftElement(element: ReaderElement, deltaY: number): ReaderElement {
  if (element instanceof ReaderTextElement) {
    return new ReaderTextElement(
      element.bounds.offsetY(deltaY),
      F(element.baselinePx + deltaY),
      element.value,
      element.style,
      element.chapterPosition,
      element.paragraphIndex,
      element.link,
      element.markingId,
      element.emphasized,
      element.backgroundFrameTopPx,
      element.backgroundFrameBottomPx,
      element.backgroundFrameLeftPx,
      element.backgroundFrameRightPx,
      element.continuesBackgroundRun,
    );
  }
  if (element instanceof ReaderImageElement) {
    return new ReaderImageElement(
      element.bounds.offsetY(deltaY),
      element.source,
      element.action,
      element.chapterPosition,
      element.inline,
      element.touchBounds.offsetY(deltaY),
    );
  }
  if (element instanceof ReaderRoleCastElement) {
    return new ReaderRoleCastElement(
      element.bounds.offsetY(deltaY),
      element.name,
      element.voicePoolLabel,
      element.avatarUri,
      element.assigned,
      element.voiceEffectMark,
      element.quoteOrdinal,
      element.characterId,
      element.chapterPosition,
    );
  }
  if (element instanceof ReaderBgmSceneElement) {
    return new ReaderBgmSceneElement(
      element.bounds.offsetY(deltaY),
      element.paragraphIndex,
      element.poolName,
      element.trackName,
      element.chapterPosition,
    );
  }
  if (element instanceof ReaderSpacerElement) {
    return new ReaderSpacerElement(
      element.bounds.offsetY(deltaY),
      element.chapterPosition,
      element.paragraphIndex,
      element.semanticLength,
    );
  }
  if (element instanceof ReaderParagraphMarkerElement) {
    return new ReaderParagraphMarkerElement(
      element.bounds.offsetY(deltaY),
      element.colorArgb,
      element.strokeWidthPx,
      element.circular,
      element.label,
      element.textSizePx,
    );
  }
  return new ReaderRuleElement(
    element.bounds.offsetY(deltaY),
    element.colorArgb,
    element.widthPx,
    element.dashed,
    element.dashOnPx,
    element.dashOffPx,
    element.overlayStyledUnderline,
  );
}

export class ReaderPaginationSession {
  private readonly config: ReaderPaginationConfig;
  private readonly pages: Array<Array<ReaderElement>> = [];
  private readonly pageTexts: Array<string> = [];
  private readonly pageExtents: Array<number> = [];
  private readonly resultPages: Array<ReaderPage> = [];
  private elements: Array<ReaderElement> = [];
  private pageText: string = "";
  private y: number;
  private columnIndex: number = 0;
  private columnElementStart: number = 0;
  private columnRows: Array<ReaderLayoutRow> = [];
  private centeredPageShiftPx: number = 0;
  private pendingBlock: ReaderMeasuredBlock | null = null;
  private pendingIndex: number = -1;

  constructor(config: ReaderPaginationConfig) {
    this.config = config;
    this.y = config.paddingTopPx;
  }

  accept(block: ReaderMeasuredBlock): void {
    const previous: ReaderMeasuredBlock | null = this.pendingBlock;
    if (previous !== null) {
      this.processBlock(previous, this.pendingIndex, true, isTitleBlock(block));
    }
    this.pendingIndex = this.pendingIndex + 1;
    this.pendingBlock = block;
  }

  finish(): Array<ReaderPage> {
    if (this.pendingBlock !== null) {
      this.processBlock(this.pendingBlock, this.pendingIndex, false, false);
    }
    this.pendingBlock = null;
    if (this.pages.length === 0 && this.elements.length === 0) return [];
    this.finishPage();
    const firstPageElements: Array<ReaderElement> | null = this.pages.length > 0 ? this.pages[0] : null;
    if (this.config.titlePageCenterVertical && firstPageElements !== null && isTitleOnlyPage(firstPageElements)) {
      let top: number = Number.POSITIVE_INFINITY;
      let bottom: number = Number.NEGATIVE_INFINITY;
      for (const element of firstPageElements) {
        if (element.bounds.top < top) top = element.bounds.top;
        if (element.bounds.bottom > bottom) bottom = element.bounds.bottom;
      }
      const available: number = F(this.config.contentBottomPx - this.config.paddingTopPx);
      if (bottom - top < available) {
        const delta: number = F(F(this.config.paddingTopPx + F(F(available - F(bottom - top)) / 2)) - top);
        if (delta !== 0) {
          for (let index: number = 0; index < firstPageElements.length; index = index + 1) {
            firstPageElements[index] = shiftElement(firstPageElements[index], delta);
          }
          this.centeredPageShiftPx = delta;
        }
      }
    }
    if (this.pages.length - 1 >= 0) this.emitPage(this.pages.length - 1, true);
    return this.resultPages;
  }

  private processBlock(block: ReaderMeasuredBlock, index: number, hasFollowingBlock: boolean, nextIsTitle: boolean): void {
    const title: boolean = isTitleBlock(block);
    if (title && index === 0) this.y = F(this.y + this.config.titleTopSpacingPx);
    if (block instanceof ReaderMeasuredImageBlock) {
      this.addImage(block);
    } else if (block instanceof ReaderMeasuredInlineParagraph) {
      this.addInlineParagraph(block, index, hasFollowingBlock);
    } else if (block instanceof ReaderMeasuredBlankLine) {
      this.addBlankLine(block, index, hasFollowingBlock);
    } else if (block instanceof ReaderMeasuredRule) {
      this.addRule(block, index, hasFollowingBlock);
    } else {
      this.advanceColumn();
    }
    if (title) {
      if (nextIsTitle) {
        const scale: number = block instanceof ReaderMeasuredInlineParagraph ? block.titleSpacingScale : 1;
        this.y = F(this.y + F(this.config.titleSegmentSpacingPx * scale));
      } else {
        this.y = F(this.y + this.config.titleBottomSpacingPx);
      }
    }
  }

  private columnLeft(): number {
    return F(this.config.paddingLeftPx + this.columnIndex * this.config.columnStridePx);
  }

  private columnHasContent(): boolean {
    return this.elements.length > this.columnElementStart;
  }

  private addPageUnderline(underlineElementStart: number, lineBottom: number): void {
    const underline: ReaderPageUnderline | null = this.config.pageUnderline;
    if (underline === null) return;
    if (this.elements.length <= underlineElementStart) return;
    const rowElements: Array<ReaderElement> = this.elements.slice(underlineElementStart);
    let start: number = this.columnLeft();
    let end: number = F(this.columnLeft() + this.config.contentWidthPx);
    if (!underline.extendToColumn) {
      let minLeft: number = Number.POSITIVE_INFINITY;
      let maxRight: number = Number.NEGATIVE_INFINITY;
      for (const element of rowElements) {
        if (element.bounds.left < minLeft) minLeft = element.bounds.left;
        if (element.bounds.right > maxRight) maxRight = element.bounds.right;
      }
      start = minLeft;
      end = maxRight;
    }
    const lineY: number = F(lineBottom + underline.offsetPx);
    this.elements.push(
      new ReaderRuleElement(
        new ReaderRect(start, lineY, end, lineY),
        underline.colorArgb,
        underline.widthPx,
        underline.dashed,
        underline.dashOnPx,
        underline.dashOffPx,
        true,
      ),
    );
  }

  /** 返回最后一行实际下移量，滚动模式必须把它计入页高。 */
  private justifyColumnBottom(): number {
    if (!this.config.textBottomJustify || this.columnRows.length <= 1) return 0;
    const last: ReaderLayoutRow = this.columnRows[this.columnRows.length - 1];
    if (last.standaloneImage) return 0;
    const lastHeight: number = F(last.bottom - last.top);
    const reservedLineSpacing: number = F(this.config.lineHeightPx * this.config.lineSpacingMultiplier);
    if (F(this.config.contentBottomPx - F(last.bottom + reservedLineSpacing)) >= lastHeight) return 0;
    const surplus: number = F(this.config.contentBottomPx - last.bottom);
    if (surplus <= 0) return 0;
    const gap: number = F(surplus / (this.columnRows.length - 1));
    for (let rowIndex: number = 0; rowIndex < this.columnRows.length; rowIndex = rowIndex + 1) {
      if (rowIndex === 0) continue;
      const row: ReaderLayoutRow = this.columnRows[rowIndex];
      const deltaY: number = F(gap * rowIndex);
      for (let elementIndex: number = row.elementStart; elementIndex < row.elementEnd; elementIndex = elementIndex + 1) {
        this.elements[elementIndex] = shiftElement(this.elements[elementIndex], deltaY);
      }
    }
    return surplus;
  }

  private finishPage(): void {
    const bottomJustifyShift: number = this.justifyColumnBottom();
    if (this.elements.length > 0) {
      this.pages.push(this.elements);
      this.pageTexts.push(this.pageText);
      this.pageExtents.push(
        this.config.continuousScroll
          ? Math.max(F(F(this.y + bottomJustifyShift) - this.config.paddingTopPx), 0)
          : F(this.config.viewportHeightPx),
      );
      this.elements = [];
      this.pageText = "";
      if (this.pages.length >= 2) this.emitPage(this.pages.length - 2, false);
    }
    this.y = this.config.paddingTopPx;
    this.columnIndex = 0;
    this.columnElementStart = 0;
    this.columnRows = [];
  }

  private advanceColumn(): void {
    if (!this.columnHasContent()) return;
    if (this.columnIndex + 1 < this.config.columnCount) {
      this.justifyColumnBottom();
      this.columnIndex = this.columnIndex + 1;
      this.columnElementStart = this.elements.length;
      this.columnRows = [];
      this.y = this.config.paddingTopPx;
    } else {
      this.finishPage();
    }
  }

  private addImage(image: ReaderMeasuredImageBlock): void {
    if (image.pageBreakBefore) this.advanceColumn();
    const sourceWidth: number = Math.max(image.intrinsicWidthPx, 1);
    const sourceHeight: number = Math.max(image.intrinsicHeightPx, 1);
    const availableHeight: number = F(this.config.contentBottomPx - this.config.paddingTopPx);
    const singleImage: boolean = image.scaleMode === SCALE_FIT_PAGE || (image.pageBreakBefore && image.pageBreakAfter);
    const continuousFullImage: boolean = this.config.continuousScroll && image.scaleMode === SCALE_FIT_WIDTH;
    let scale: number = 0;
    if (singleImage) {
      scale = Math.min(F(this.config.contentWidthPx / sourceWidth), F(availableHeight / sourceHeight));
    } else if (continuousFullImage) {
      scale = F(this.config.contentWidthPx / sourceWidth);
    } else if (image.scaleMode === SCALE_CONTAIN) {
      scale = Math.min(F(this.config.contentWidthPx / sourceWidth), F(availableHeight / sourceHeight), 1);
    } else if (image.scaleMode === SCALE_FIT_WIDTH) {
      scale = Math.min(F(this.config.contentWidthPx / sourceWidth), F(availableHeight / sourceHeight));
    } else {
      throw new Error("FIT_PAGE 已在上面处理");
    }
    const width: number = F(sourceWidth * scale);
    const height: number = F(sourceHeight * scale);
    const overflow: boolean = continuousFullImage ? this.y > this.config.contentBottomPx : F(this.y + height) > this.config.contentBottomPx;
    if (overflow && this.columnHasContent()) this.advanceColumn();
    if (singleImage) this.y = F(this.config.paddingTopPx + F(F(availableHeight - height) / 2));
    let x: number = this.columnLeft();
    if (image.horizontalAlignment === ALIGN_CENTER) {
      x = F(this.columnLeft() + F(F(this.config.contentWidthPx - width) / 2));
    } else if (image.horizontalAlignment === ALIGN_END) {
      x = F(this.columnLeft() + F(this.config.contentWidthPx - width));
    }
    const rowElementStart: number = this.elements.length;
    this.elements.push(
      new ReaderImageElement(
        new ReaderRect(x, this.y, F(x + width), F(this.y + height)),
        image.source,
        image.action,
        image.chapterPosition,
        false,
        new ReaderRect(x, this.y, F(x + width), F(this.y + height)),
      ),
    );
    this.columnRows.push(new ReaderLayoutRow(rowElementStart, this.elements.length, this.y, F(this.y + height), true));
    this.pageText = this.pageText + "\uFFFC";
    // Kotlin: y += height + paragraphSpacingPx（先算增量再加）。
    this.y = F(this.y + F(height + this.config.paragraphSpacingPx));
    if (image.pageBreakAfter) this.advanceColumn();
  }

  private addInlineParagraph(paragraph: ReaderMeasuredInlineParagraph, paragraphIndex: number, appendSeparator: boolean): void {
    if (paragraph.items.length === 0) return;
    const letterSpacing: number = paragraph.letterSpacingPx === null ? this.config.letterSpacingPx : paragraph.letterSpacingPx;
    const indentWidth: number = paragraph.indentWidthPx === null
      ? F(F(paragraph.baseTextSizePx + letterSpacing) * paragraph.indentCharacters)
      : paragraph.indentWidthPx;
    let ideographWidth: number = paragraph.lineHeightPx;
    for (const item of paragraph.items) {
      if (item instanceof ReaderInlineText && item.widthPx > 0) {
        ideographWidth = item.widthPx;
        break;
      }
    }
    let hasBackgroundImages: boolean = false;
    const clusters: Array<string> = [];
    const matchSpacingPx: Array<number> = [];
    for (const item of paragraph.items) {
      if (item instanceof ReaderInlineText) {
        if (item.style.backgroundImage !== null) hasBackgroundImages = true;
        matchSpacingPx.push(F(item.style.matchSpacingBeforePx + item.style.matchSpacingAfterPx));
        clusters.push(item.value);
      } else if (item instanceof ReaderInlineImage) {
        matchSpacingPx.push(0);
        clusters.push("\uFFFC");
      } else if (item instanceof ReaderInlineRoleCast) {
        matchSpacingPx.push(0);
        clusters.push("\uFFFC");
      } else {
        matchSpacingPx.push(0);
        clusters.push("");
      }
    }
    const backgroundAt = (index: number): ReaderTextBackgroundImage | null => {
      if (!hasBackgroundImages) return null;
      const target: ReaderMeasuredInlineItem = paragraph.items[index];
      return target instanceof ReaderInlineText ? target.style.backgroundImage : null;
    };
    const breakerWidthsPx: Array<number> = [];
    for (let index: number = 0; index < paragraph.items.length; index = index + 1) {
      breakerWidthsPx.push(F(F(paragraph.items[index].widthPx + letterSpacing) + matchSpacingPx[index]));
    }
    const breakerWidth: number = Math.trunc(Math.max(F(this.config.contentWidthPx - paragraph.restLineIndentWidthPx), 0));
    const breakerFirstWidth: number = Math.trunc(Math.max(F(this.config.contentWidthPx - indentWidth), 0));
    const breaker: ChineseLineBreaker = new ChineseLineBreaker(
      clusters,
      breakerWidthsPx,
      0,
      breakerWidth,
      F(ideographWidth + letterSpacing),
      letterSpacing,
      breakerFirstWidth,
    );
    const originalAll: Array<number> = breaker.lineClusterStarts;
    const originalEnds: Array<number> = originalAll.slice(1);
    const starts: Array<number> = [0];
    while (starts[starts.length - 1] < paragraph.items.length) {
      const from: number = starts[starts.length - 1];
      const lineIndent: number = starts.length === 1 ? indentWidth : paragraph.restLineIndentWidthPx;
      const available: number = F(this.config.contentWidthPx - lineIndent);
      const originalEnd: number = starts.length - 1 < originalEnds.length ? originalEnds[starts.length - 1] : paragraph.items.length;
      let until: number = Math.max(originalEnd, from + 1);
      const occupiedWidth = (endExclusive: number): number => {
        let widthSum: number = 0;
        for (let index: number = from; index < endExclusive; index = index + 1) {
          widthSum = widthSum + F(paragraph.items[index].widthPx + matchSpacingPx[index]);
        }
        return F(F(widthSum) + F(letterSpacing * Math.max(endExclusive - from - 1, 0)));
      };
      while (until - from > 1 && occupiedWidth(until) > available) {
        const candidate: number = until - 1;
        if (breaker.isForbiddenBreakAt(candidate)) break;
        if (isWordSpace(clusters[candidate])) break;
        until = candidate;
      }
      starts.push(until);
    }
    for (let lineIndex: number = 0; lineIndex < starts.length - 1; lineIndex = lineIndex + 1) {
      const from: number = starts[lineIndex];
      const until: number = starts[lineIndex + 1];
      const itemCount: number = until - from;
      let maxTextScale: number = 1;
      let maxImageHeightPx: number = 0;
      let markerColorArgb: number | null = null;
      let widthSum: number = 0;
      let matchSum: number = 0;
      let wordSpaceCount: number = 0;
      let linePadTopPx: number = 0;
      let linePadBottomPx: number = 0;
      for (let itemIndex: number = 0; itemIndex < itemCount; itemIndex = itemIndex + 1) {
        const item: ReaderMeasuredInlineItem = paragraph.items[from + itemIndex];
        widthSum = widthSum + item.widthPx;
        matchSum = matchSum + matchSpacingPx[from + itemIndex];
        if (item instanceof ReaderInlineText) {
          const scale: number = F(item.style.fontSizePx / Math.max(paragraph.baseTextSizePx, 1));
          if (scale > maxTextScale) maxTextScale = scale;
          if (markerColorArgb === null) markerColorArgb = item.style.colorArgb;
          if (item.value === " ") wordSpaceCount = wordSpaceCount + 1;
          if (item.style.linePadTopPx > linePadTopPx) linePadTopPx = item.style.linePadTopPx;
          if (item.style.linePadBottomPx > linePadBottomPx) linePadBottomPx = item.style.linePadBottomPx;
        } else {
          const tallHeightPx: number = tallItemHeightPx(item);
          if (tallHeightPx > maxImageHeightPx) maxImageHeightPx = tallHeightPx;
        }
      }
      const fallbackLineHeight: number = F(paragraph.lineHeightPx * maxTextScale);
      const fallbackBaseline: number = F(paragraph.baselineOffsetPx * maxTextScale);
      let maxAscent: number = Number.NEGATIVE_INFINITY;
      let maxDescent: number = Number.NEGATIVE_INFINITY;
      for (let itemIndex: number = 0; itemIndex < itemCount; itemIndex = itemIndex + 1) {
        const item: ReaderMeasuredInlineItem = paragraph.items[from + itemIndex];
        if (!(item instanceof ReaderInlineText)) continue;
        const offset: number = item.baselineOffsetPx === null ? fallbackBaseline : item.baselineOffsetPx;
        const lineHeight: number = item.lineHeightPx === null ? fallbackLineHeight : item.lineHeightPx;
        const ascent: number = F(offset - item.baselineShiftPx);
        if (ascent > maxAscent) maxAscent = ascent;
        const descent: number = F(F(lineHeight - offset) + item.baselineShiftPx);
        if (descent > maxDescent) maxDescent = descent;
      }
      const lineAscent: number = Math.max(fallbackBaseline, maxAscent);
      const fallbackDescent: number = F(fallbackLineHeight - fallbackBaseline);
      const lineDescent: number = Math.max(fallbackDescent, maxDescent);
      const textLineHeight: number = F(lineAscent + lineDescent);
      const actualLineHeight: number = Math.max(textLineHeight, maxImageHeightPx);
      const lineBaselineOffset: number = F(lineAscent + F(F(actualLineHeight - textLineHeight) / 2));
      if (F(F(F(this.y + linePadTopPx) + actualLineHeight) + linePadBottomPx) > this.config.contentBottomPx && this.columnHasContent()) {
        this.advanceColumn();
      }
      this.y = F(this.y + linePadTopPx);
      const indent: number = lineIndex === 0 ? indentWidth : paragraph.restLineIndentWidthPx;
      const available: number = Math.max(F(this.config.contentWidthPx - indent), 0);
      const naturalWidth: number = F(F(F(widthSum) + F(letterSpacing * Math.max(itemCount - 1, 0))) + F(matchSum));
      const indentItems: number = Math.min(Math.max(paragraph.leadingIndentItems - from, 0), itemCount);
      const isCapsule = (item: ReaderMeasuredInlineItem): boolean =>
        item instanceof ReaderInlineRoleCast || item instanceof ReaderInlineBgmScene;
      const gapStretches = (itemIndex: number): boolean =>
        itemIndex >= indentItems && itemIndex < itemCount - 1 &&
        !isCapsule(paragraph.items[from + itemIndex]) && !isCapsule(paragraph.items[from + itemIndex + 1]);
      let stretchableGaps: number = 0;
      for (let itemIndex: number = 0; itemIndex < itemCount - 1; itemIndex = itemIndex + 1) {
        if (gapStretches(itemIndex)) stretchableGaps = stretchableGaps + 1;
      }
      let visibleItemCount: number = itemCount;
      let visibleWidth: number = naturalWidth;
      while (visibleItemCount > 0 && isWordSpace(clusters[from + visibleItemCount - 1])) {
        visibleItemCount = visibleItemCount - 1;
        const last: ReaderMeasuredInlineItem = paragraph.items[from + visibleItemCount];
        const spacingAfter: number = F(last.widthPx + matchSpacingPx[from + visibleItemCount]);
        visibleWidth = F(visibleWidth - F(spacingAfter + (visibleItemCount > 0 ? letterSpacing : 0)));
      }
      let compressibleGaps: number = 0;
      if (visibleWidth > available) {
        if (visibleItemCount === itemCount) {
          compressibleGaps = stretchableGaps;
        } else {
          for (let itemIndex: number = 0; itemIndex < visibleItemCount - 1; itemIndex = itemIndex + 1) {
            if (gapStretches(itemIndex)) compressibleGaps = compressibleGaps + 1;
          }
        }
      }
      const compressionGap: number = compressibleGaps > 0
        ? F(Math.min(F(available - visibleWidth), 0) / compressibleGaps)
        : 0;
      const shouldJustify: boolean = paragraph.alignment === ALIGN_JUSTIFY && lineIndex < starts.length - 2;
      const residualWidth: number = shouldJustify ? Math.max(F(available - naturalWidth), 0) : 0;
      const wordSpaceExtra: number = paragraph.justifyAtWordBoundaries && wordSpaceCount > 1
        ? F(residualWidth / wordSpaceCount)
        : 0;
      const justifyGap: number = wordSpaceExtra === 0 && stretchableGaps > 0
        ? F(residualWidth / stretchableGaps)
        : 0;
      const alignmentOffset: number = paragraph.alignment === ALIGN_CENTER || paragraph.alignment === ALIGN_END
        ? Math.max(F(available - naturalWidth), 0)
        : 0;
      let x: number = F(F(this.columnLeft() + indent) + (paragraph.alignment === ALIGN_CENTER ? F(alignmentOffset / 2) : alignmentOffset));
      const rowElementStart: number = this.elements.length;
      const markerColor: number = markerColorArgb === null ? -16777216 : markerColorArgb;
      for (const decoration of paragraph.decorations) {
        if (decoration.kind === DECORATION_QUOTE) {
          const lineX: number = F(F(this.columnLeft() + decoration.leadingOffsetPx) + F(decoration.sizePx / 2));
          this.elements.push(
            new ReaderParagraphMarkerElement(
              new ReaderRect(lineX, this.y, lineX, F(this.y + actualLineHeight)),
              decoration.colorArgb === null ? markerColor : decoration.colorArgb,
              decoration.sizePx,
              false,
              null,
              0,
            ),
          );
        } else if (lineIndex === 0) {
          const lineX: number = F(F(this.columnLeft() + decoration.leadingOffsetPx) + decoration.sizePx);
          const bulletColor: number = decoration.colorArgb === null ? markerColor : decoration.colorArgb;
          if (decoration.label === null) {
            const centerY: number = F(this.y + F(actualLineHeight / 2));
            this.elements.push(
              new ReaderParagraphMarkerElement(
                new ReaderRect(lineX, centerY, lineX, centerY),
                bulletColor,
                F(decoration.sizePx * 2),
                true,
                null,
                paragraph.baseTextSizePx,
              ),
            );
          } else {
            const rightX: number = F(F(this.columnLeft() + indent) - F(paragraph.baseTextSizePx * 0.2));
            this.elements.push(
              new ReaderParagraphMarkerElement(
                new ReaderRect(lineX, this.y, rightX, F(this.y + lineBaselineOffset)),
                bulletColor,
                F(decoration.sizePx * 2),
                true,
                decoration.label,
                paragraph.baseTextSizePx,
              ),
            );
          }
        }
      }
      const underlineElementStart: number = this.elements.length + indentItems;
      let previousItemBackground: ReaderTextBackgroundImage | null = null;
      let previousMatchSpacingAfterPx: number = 0;
      for (let itemIndex: number = 0; itemIndex < itemCount; itemIndex = itemIndex + 1) {
        const item: ReaderMeasuredInlineItem = paragraph.items[from + itemIndex];
        const matchStyle: ReaderTextStyle | null = item instanceof ReaderInlineText ? item.style : null;
        const spacingBefore: number = matchStyle === null ? 0 : matchStyle.matchSpacingBeforePx;
        x = F(x + spacingBefore);
        const itemBackground: ReaderTextBackgroundImage | null = backgroundAt(from + itemIndex);
        if (item instanceof ReaderInlineText) {
          const expandedWordSpace: number = item.value === " " ? wordSpaceExtra : 0;
          const right: number = F(F(x + item.widthPx) + expandedWordSpace);
          this.elements.push(
            new ReaderTextElement(
              new ReaderRect(x, this.y, right, F(this.y + actualLineHeight)),
              F(F(this.y + lineBaselineOffset) + item.baselineShiftPx),
              item.value,
              item.style,
              item.chapterPosition,
              paragraphIndex,
              item.link,
              item.markingId,
              paragraph.emphasized,
              itemBackground === null ? 0 : frameTopPx(itemBackground, actualLineHeight),
              itemBackground === null ? 0 : frameBottomPx(itemBackground, actualLineHeight),
              itemBackground === null ? 0 : frameLeftPx(itemBackground, actualLineHeight),
              itemBackground === null ? 0 : frameRightPx(itemBackground, actualLineHeight),
              itemBackground !== null && itemIndex > 0 &&
                sameBackground(previousItemBackground, itemBackground) &&
                spacingBefore <= 0 && previousMatchSpacingAfterPx <= 0,
            ),
          );
        } else if (item instanceof ReaderInlineImage) {
          const imageTop: number = F(this.y + F(F(actualLineHeight - item.heightPx) / 2));
          this.elements.push(
            new ReaderImageElement(
              new ReaderRect(x, imageTop, F(x + item.widthPx), F(imageTop + item.heightPx)),
              item.source,
              item.action,
              item.chapterPosition,
              true,
              new ReaderRect(x, this.y, F(x + item.widthPx), F(this.y + actualLineHeight)),
            ),
          );
        } else if (item instanceof ReaderInlineRoleCast) {
          const capTop: number = F(this.y + F(F(actualLineHeight - item.heightPx) / 2));
          const profile: ReaderCastProfile | undefined = this.config.castOptions.profiles.get(item.name);
          this.elements.push(
            new ReaderRoleCastElement(
              new ReaderRect(x, capTop, F(x + item.widthPx), F(capTop + item.heightPx)),
              item.name,
              item.voicePoolLabel,
              profile === undefined ? "" : profile.avatarUri,
              item.name.length > 0,
              item.voiceEffectMark,
              item.quoteOrdinal,
              profile === undefined ? "" : profile.characterId,
              item.chapterPosition,
            ),
          );
        } else if (item instanceof ReaderInlineBgmScene) {
          const capTop: number = F(this.y + F(F(actualLineHeight - item.heightPx) / 2));
          this.elements.push(
            new ReaderBgmSceneElement(
              new ReaderRect(x, capTop, F(x + item.widthPx), F(capTop + item.heightPx)),
              item.paragraphIndex,
              item.poolName,
              item.trackName,
              item.chapterPosition,
            ),
          );
        }
        let appended: string = "";
        if (item instanceof ReaderInlineText) {
          appended = item.value;
        } else if (item instanceof ReaderInlineRoleCast) {
          appended = item.raw;
        } else if (item instanceof ReaderInlineBgmScene) {
          appended = "";
        } else {
          appended = "\uFFFC";
        }
        this.pageText = this.pageText + appended;
        const matchSpacingAfter: number = matchStyle === null ? 0 : matchStyle.matchSpacingAfterPx;
        const spaceStretch: number = item instanceof ReaderInlineText && item.value === " " ? wordSpaceExtra : 0;
        // Kotlin: x += item.widthPx + letterSpacing + matchAfter + (if 空格) wordSpaceExtra
        // —— 增量先在单精度里算完再加到 x 上，逐项累加会差 1 ULP。
        x = F(x + F(F(F(item.widthPx + letterSpacing) + matchSpacingAfter) + spaceStretch));
        if (gapStretches(itemIndex)) {
          x = F(x + justifyGap);
          if (itemIndex < visibleItemCount - 1) x = F(x + compressionGap);
        }
        if (!(item instanceof ReaderInlineRoleCast) && !(item instanceof ReaderInlineBgmScene)) {
          previousItemBackground = itemBackground;
          previousMatchSpacingAfterPx = matchStyle === null ? 0 : matchStyle.matchSpacingAfterPx;
        }
      }
      this.addPageUnderline(underlineElementStart, F(this.y + actualLineHeight));
      this.columnRows.push(new ReaderLayoutRow(rowElementStart, this.elements.length, this.y, F(this.y + actualLineHeight)));
      this.y = F(this.y + F(linePadBottomPx + F(actualLineHeight * paragraph.lineSpacingMultiplier)));
    }
    if (appendSeparator) {
      this.pageText = this.pageText + "\n";
      const spacing: number = paragraph.emphasized
        ? F((this.config.titleParagraphSpacingPx === null ? this.config.paragraphSpacingPx : this.config.titleParagraphSpacingPx) * paragraph.titleSpacingScale)
        : this.config.paragraphSpacingPx;
      this.y = F(this.y + spacing);
    }
  }

  private addRule(rule: ReaderMeasuredRule, paragraphIndex: number, appendSeparator: boolean): void {
    const requiredHeight: number = F(F(rule.verticalPaddingPx * 2) + rule.widthPx);
    if (F(this.y + requiredHeight) > this.config.contentBottomPx && this.columnHasContent()) this.advanceColumn();
    const lineY: number = F(this.y + rule.verticalPaddingPx);
    const rowElementStart: number = this.elements.length;
    if (rule.chapterPosition !== null) {
      this.elements.push(
        new ReaderSpacerElement(
          new ReaderRect(this.columnLeft(), lineY, F(this.columnLeft() + this.config.contentWidthPx), F(lineY + rule.widthPx)),
          rule.chapterPosition,
          paragraphIndex,
          rule.semantic ? 1 : 0,
        ),
      );
    }
    this.elements.push(
      new ReaderRuleElement(
        new ReaderRect(this.columnLeft(), lineY, F(this.columnLeft() + this.config.contentWidthPx), F(lineY + rule.widthPx)),
        rule.colorArgb,
        rule.widthPx,
        rule.dashed,
        6,
        6,
        false,
      ),
    );
    this.columnRows.push(new ReaderLayoutRow(rowElementStart, this.elements.length, lineY, F(lineY + rule.widthPx), false));
    this.y = F(this.y + requiredHeight);
    if (rule.semantic && rule.chapterPosition !== null && appendSeparator) {
      this.pageText = this.pageText + "\n";
      this.y = F(this.y + this.config.paragraphSpacingPx);
    }
  }

  private addBlankLine(blank: ReaderMeasuredBlankLine, paragraphIndex: number, appendSeparator: boolean): void {
    const height: number = blank.lineHeightPx;
    if (F(this.y + height) > this.config.contentBottomPx && this.columnHasContent()) this.advanceColumn();
    const rowElementStart: number = this.elements.length;
    this.elements.push(
      new ReaderSpacerElement(
        new ReaderRect(this.columnLeft(), this.y, F(this.columnLeft() + this.config.contentWidthPx), F(this.y + height)),
        blank.chapterPosition,
        paragraphIndex,
        blank.semantic ? 1 : 0,
      ),
    );
    this.columnRows.push(new ReaderLayoutRow(rowElementStart, this.elements.length, this.y, F(this.y + height), false));
    this.y = F(this.y + F(height * blank.lineSpacingMultiplier));
    if (appendSeparator && blank.semantic) {
      this.pageText = this.pageText + "\n";
      this.y = F(this.y + this.config.paragraphSpacingPx);
    }
  }

  private emitPage(pageIndex: number, isLastPage: boolean): void {
    const page: ReaderPage = this.buildPage(pageIndex, isLastPage);
    this.pageTexts[pageIndex] = "";
    this.resultPages.push(page);
  }

  private buildPage(pageIndex: number, isLastPage: boolean): ReaderPage {
    const pageElements: Array<ReaderElement> = this.pages[pageIndex];
    const contentCoveredExtentPx: number = F(this.pageExtents[pageIndex] + this.centeredPageShiftPx);
    let hasNonImage: boolean = false;
    for (const element of pageElements) {
      if (!(element instanceof ReaderImageElement)) {
        hasNonImage = true;
        break;
      }
    }
    const isFullViewportPage: boolean = this.config.singleImageStyle && hasNonImage;
    const pageExtentPx: number = isFullViewportPage
      ? Math.max(contentCoveredExtentPx, F(this.config.contentBottomPx - this.config.paddingTopPx))
      : contentCoveredExtentPx;
    let stackedExtentPx: number = this.pageExtents[pageIndex];
    if (this.config.continuousScroll) {
      stackedExtentPx = isLastPage ? F(pageExtentPx + this.config.chapterEndPaddingPx) : pageExtentPx;
    }
    return new ReaderPage({
      id: new ReaderPageId(this.config.chapterIndex, pageIndex),
      chapterTitle: this.config.chapterTitle,
      text: this.pageTexts[pageIndex],
      widthPx: this.config.viewportWidthPx,
      heightPx: this.config.viewportHeightPx,
      contentTopPx: this.config.paddingTopPx,
      contentBottomPx: this.config.continuousScroll
        ? this.config.contentBottomPx
        : F(this.pageExtents[pageIndex] - this.config.paddingBottomPx),
      contentLeftPx: this.config.paddingLeftPx,
      contentRightPx: F(this.config.viewportWidthPx - this.config.paddingRightPx),
      elements: pageElements,
      revision: this.config.revision,
      scrollExtentPx: stackedExtentPx,
      emphasisUnderlineStyle: this.config.emphasisUnderlineStyle,
    });
  }
}

function isTitleBlock(block: ReaderMeasuredBlock): boolean {
  return block instanceof ReaderMeasuredInlineParagraph && block.emphasized;
}

/** 该页是否只有标题文字（对照旧 isTitle && pendingTextPage.lines.isEmpty()）。 */
function isTitleOnlyPage(elements: Array<ReaderElement>): boolean {
  let hasTitle: boolean = false;
  for (const element of elements) {
    if (!(element instanceof ReaderTextElement)) continue;
    if (element.emphasized) {
      hasTitle = true;
    } else {
      return false;
    }
  }
  return hasTitle;
}

/** 整章批次入口：一次拿回全部页。 */
export function paginateBlocks(blocks: Array<ReaderMeasuredBlock>, config: ReaderPaginationConfig): Array<ReaderPage> {
  if (blocks.length === 0) return [];
  const session: ReaderPaginationSession = new ReaderPaginationSession(config);
  for (const block of blocks) session.accept(block);
  return session.finish();
}
