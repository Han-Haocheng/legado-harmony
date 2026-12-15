// Kotlin 源: .refs/pag-exp/src/layout/ReaderPaginator.kt
//
// 转写约定见 model/ReaderPage.ts（含 Kotlin 嵌套类 -> 平铺名的映射表：ReaderElement.Text -> ReaderElementText 等）。
// 此文件是逐行对照的移植，特别注意：
//   1. 循环边界（until / .. / downTo）、早退条件、比较运算符（> vs >=）原样保留。
//   2. 浮点累加点全部标了 // F32:，需要时在那一处套 Math.fround 即可对齐 Kotlin Float。
//   3. Kotlin MutableList 的 += -> push；elements[i] = x 仍是下标赋值（就地改写）。
//   4. Kotlin StringBuilder -> 不可变 string 的 +=；finishPage 里原来的 setLength(0) 不再需要。
//   5. Kotlin 的 Long/纳秒指标改成 number 纳秒（setReaderPerformanceTimer 注入，未注入用 Date.now()），只影响 metrics。

import type {
  ReaderElement,
  ReaderTextBackgroundImage,
  ReaderTextStyle,
} from "../model/ReaderPage.ts";
import {
  frameBottomPx,
  frameLeftPx,
  frameRightPx,
  frameTopPx,
  ReaderElementBgmScene,
  ReaderElementImage,
  ReaderElementParagraphMarker,
  ReaderElementRoleCast,
  ReaderElementRule,
  ReaderElementSpacer,
  ReaderElementText,
  ReaderPage,
  ReaderPageDecoration,
  ReaderPageId,
  ReaderRect,
} from "../model/ReaderPage.ts";
import type { ReaderEmphasisUnderline } from "../model/ReaderEmphasisUnderlineRun.ts";
import type { ReaderCharacterStyle } from "../style/ReaderCharacterStyle.ts";
import type { ReaderParagraphDecoration } from "./ParagraphDecoration.ts";
import { ChineseLineBreaker, isWordSpace } from "./ChineseLineBreaker.ts";

export type ReaderTextAlignmentValue = "START" | "CENTER" | "END" | "JUSTIFY";

/** ReaderTextAlignment 常量的声明类型：ArkTS 不接受 as const，改为显式 interface。 */
export interface ReaderTextAlignmentMap {
  readonly START: ReaderTextAlignmentValue;
  readonly CENTER: ReaderTextAlignmentValue;
  readonly END: ReaderTextAlignmentValue;
  readonly JUSTIFY: ReaderTextAlignmentValue;
}

export const ReaderTextAlignment: ReaderTextAlignmentMap = {
  START: "START",
  CENTER: "CENTER",
  END: "END",
  JUSTIFY: "JUSTIFY",
};

export type ReaderImageScaleModeValue = "CONTAIN_NO_UPSCALE" | "FIT_WIDTH" | "FIT_PAGE";

/** ReaderImageScaleMode 常量的声明类型：ArkTS 不接受 as const，改为显式 interface。 */
export interface ReaderImageScaleModeMap {
  readonly CONTAIN_NO_UPSCALE: ReaderImageScaleModeValue;
  readonly FIT_WIDTH: ReaderImageScaleModeValue;
  readonly FIT_PAGE: ReaderImageScaleModeValue;
}

export const ReaderImageScaleMode: ReaderImageScaleModeMap = {
  CONTAIN_NO_UPSCALE: "CONTAIN_NO_UPSCALE",
  FIT_WIDTH: "FIT_WIDTH",
  FIT_PAGE: "FIT_PAGE",
};

/** ReaderPageUnderline 的构造参数。 */
export interface ReaderPageUnderlineOptions {
  colorArgb: number;
  widthPx: number;
  offsetPx: number;
  extendToColumn: boolean;
  dashed: boolean;
  dashOnPx?: number;
  dashOffPx?: number;
}

/** ReaderPageUnderline 的 copy 补丁（语义等同 Partial<ReaderPageUnderline>，全部字段可选）。 */
export interface ReaderPageUnderlinePatch {
  colorArgb?: number;
  widthPx?: number;
  offsetPx?: number;
  extendToColumn?: boolean;
  dashed?: boolean;
  dashOnPx?: number;
  dashOffPx?: number;
}

export class ReaderPageUnderline {
  readonly colorArgb: number;
  readonly widthPx: number;
  readonly offsetPx: number;
  readonly extendToColumn: boolean;
  readonly dashed: boolean;
  readonly dashOnPx: number;
  readonly dashOffPx: number;

  constructor(options: ReaderPageUnderlineOptions) {
    this.colorArgb = options.colorArgb;
    this.widthPx = options.widthPx;
    this.offsetPx = options.offsetPx;
    this.extendToColumn = options.extendToColumn;
    this.dashed = options.dashed;
    this.dashOnPx = options.dashOnPx ?? 6;
    this.dashOffPx = options.dashOffPx ?? 6;
  }

  copy(patch: ReaderPageUnderlinePatch): ReaderPageUnderline {
    return new ReaderPageUnderline({
      colorArgb: patch.colorArgb ?? this.colorArgb,
      widthPx: patch.widthPx ?? this.widthPx,
      offsetPx: patch.offsetPx ?? this.offsetPx,
      extendToColumn: patch.extendToColumn ?? this.extendToColumn,
      dashed: patch.dashed ?? this.dashed,
      dashOnPx: patch.dashOnPx ?? this.dashOnPx,
      dashOffPx: patch.dashOffPx ?? this.dashOffPx,
    });
  }
}

/** ReaderPaginationConfig 的构造参数。 */
export interface ReaderPaginationConfigOptions {
  chapterIndex: number;
  chapterTitle: string;
  viewportWidthPx: number;
  viewportHeightPx: number;
  paddingLeftPx: number;
  paddingTopPx: number;
  paddingRightPx: number;
  paddingBottomPx: number;
  lineHeightPx: number;
  baselineOffsetPx: number;
  paragraphSpacingPx?: number;
  letterSpacingPx?: number;
  revision?: number;
  decoration?: ReaderPageDecoration;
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
  castOptions?: ReaderCastOptions;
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
  readonly decoration: ReaderPageDecoration;
  readonly titleTopSpacingPx: number;
  readonly titleBottomSpacingPx: number;
  readonly titleParagraphSpacingPx: number | null;
  readonly titleSegmentSpacingPx: number;
  /** 卷/空正文章整页只有标题时，标题块在内容区内垂直居中。 */
  readonly titlePageCenterVertical: boolean;
  readonly columnCount: number;
  readonly lineSpacingMultiplier: number;
  readonly continuousScroll: boolean;
  readonly singleImageStyle: boolean;
  /** 章末页在堆叠高度上额外留出的空档（只在连续滚动模式生效）。 */
  readonly chapterEndPaddingPx: number;
  readonly textBottomJustify: boolean;
  readonly pageUnderline: ReaderPageUnderline | null;
  readonly inlineImagesPreserveScrollLine: boolean;
  readonly emphasisUnderlineStyle: ReaderEmphasisUnderline | null;
  /** 多角色分配渲染选项（默认关闭：不产生胶囊、零额外开销）。 */
  readonly castOptions: ReaderCastOptions;

  constructor(options: ReaderPaginationConfigOptions) {
    this.chapterIndex = options.chapterIndex;
    this.chapterTitle = options.chapterTitle;
    this.viewportWidthPx = options.viewportWidthPx;
    this.viewportHeightPx = options.viewportHeightPx;
    this.paddingLeftPx = options.paddingLeftPx;
    this.paddingTopPx = options.paddingTopPx;
    this.paddingRightPx = options.paddingRightPx;
    this.paddingBottomPx = options.paddingBottomPx;
    this.lineHeightPx = options.lineHeightPx;
    this.baselineOffsetPx = options.baselineOffsetPx;
    this.paragraphSpacingPx = options.paragraphSpacingPx ?? 0;
    this.letterSpacingPx = options.letterSpacingPx ?? 0;
    this.revision = options.revision ?? 0;
    this.decoration = options.decoration !== undefined ? options.decoration : new ReaderPageDecoration({});
    this.titleTopSpacingPx = options.titleTopSpacingPx ?? 0;
    this.titleBottomSpacingPx = options.titleBottomSpacingPx ?? 0;
    this.titleParagraphSpacingPx = options.titleParagraphSpacingPx !== undefined
      ? options.titleParagraphSpacingPx
      : null;
    this.titleSegmentSpacingPx = options.titleSegmentSpacingPx ?? 0;
    this.titlePageCenterVertical = options.titlePageCenterVertical ?? false;
    this.columnCount = options.columnCount ?? 1;
    this.lineSpacingMultiplier = options.lineSpacingMultiplier ?? 1;
    this.continuousScroll = options.continuousScroll ?? false;
    this.singleImageStyle = options.singleImageStyle ?? false;
    this.chapterEndPaddingPx = options.chapterEndPaddingPx ?? 0;
    this.textBottomJustify = options.textBottomJustify ?? false;
    this.pageUnderline = options.pageUnderline !== undefined ? options.pageUnderline : null;
    this.inlineImagesPreserveScrollLine = options.inlineImagesPreserveScrollLine ?? true;
    this.emphasisUnderlineStyle = options.emphasisUnderlineStyle !== undefined
      ? options.emphasisUnderlineStyle
      : null;
    this.castOptions = options.castOptions !== undefined ? options.castOptions : ReaderCastOptions.Disabled;
    // Kotlin: require(columnCount in 1..2)
    if (!(this.columnCount >= 1 && this.columnCount <= 2)) {
      throw new Error("require failed: columnCount in 1..2");
    }
  }

  /** Both columns have their own left/right padding, matching the View reader's gutter. */
  get columnStridePx(): number {
    // Kotlin Int / Int 整除
    return Math.trunc(this.viewportWidthPx / this.columnCount);
  }

  get contentWidthPx(): number {
    // F32: 上游 (columnStridePx - paddingLeftPx - paddingRightPx).coerceAtLeast(0f)。columnStridePx 是
    // Int（viewportWidthPx / columnCount 整除），两个 padding 是 Float；Int - Float 逐项落在 Float，
    // 所以每个操作数先量化再左结合相减，否则整像素级的差值会一路传到行宽与截断。
    return Math.max(
      Math.fround(Math.fround(this.columnStridePx) - Math.fround(this.paddingLeftPx)) - Math.fround(this.paddingRightPx),
      0,
    );
  }

  get contentBottomPx(): number {
    return Math.max(this.viewportHeightPx - this.paddingBottomPx, this.paddingTopPx);
  }
}

class ReaderLayoutRow {
  readonly elementStart: number;
  readonly elementEnd: number;
  readonly top: number;
  readonly bottom: number;
  readonly standaloneImage: boolean;

  constructor(
    elementStart: number,
    elementEnd: number,
    top: number,
    bottom: number,
    standaloneImage: boolean = false,
  ) {
    this.elementStart = elementStart;
    this.elementEnd = elementEnd;
    this.top = top;
    this.bottom = bottom;
    this.standaloneImage = standaloneImage;
  }
}

/** ReaderCastProfile 的构造参数。 */
export interface ReaderCastProfileOptions {
  characterId: string;
  avatarUri: string;
}

/** ReaderCastProfile 的 copy 补丁（语义等同 Partial<ReaderCastProfile>，全部字段可选）。 */
export interface ReaderCastProfilePatch {
  characterId?: string;
  avatarUri?: string;
}

/** 角色配音档案快照（分页期用，平台层从 DB 预取，core 层不触 DB）。 */
export class ReaderCastProfile {
  readonly characterId: string;
  readonly avatarUri: string;

  constructor(options: ReaderCastProfileOptions) {
    this.characterId = options.characterId;
    this.avatarUri = options.avatarUri;
  }

  copy(patch: ReaderCastProfilePatch): ReaderCastProfile {
    return new ReaderCastProfile({
      characterId: patch.characterId ?? this.characterId,
      avatarUri: patch.avatarUri ?? this.avatarUri,
    });
  }
}

/** ReaderCastOptions 的构造参数。 */
export interface ReaderCastOptionsOptions {
  enabled: boolean;
  profiles: Map<string, ReaderCastProfile>;
  chapterEffects?: Map<number, string>;
  characterEffects?: Map<string, string>;
  bubbles?: Map<string, ReaderCharacterStyle>;
}

/** ReaderCastOptions 的 copy 补丁（语义等同 Partial<ReaderCastOptions>，全部字段可选）。 */
export interface ReaderCastOptionsPatch {
  enabled?: boolean;
  profiles?: Map<string, ReaderCastProfile>;
  chapterEffects?: Map<number, string>;
  characterEffects?: Map<string, string>;
  bubbles?: Map<string, ReaderCharacterStyle>;
}

/**
 * 多角色分配的分页选项：开关 + 角色档案 + 变声器状态（段级优先，其次角色全局）。
 */
export class ReaderCastOptions {
  readonly enabled: boolean;
  readonly profiles: Map<string, ReaderCastProfile>;
  /** 段级：本章开引号锚点序号 -> 变声器预设名。 */
  readonly chapterEffects: Map<number, string>;
  /** 角色级（全局）：角色名 -> 变声器预设名。 */
  readonly characterEffects: Map<string, string>;
  /** 角色自己设的气泡：角色名 -> 样式。 */
  readonly bubbles: Map<string, ReaderCharacterStyle>;

  static readonly Disabled: ReaderCastOptions = new ReaderCastOptions({
    enabled: false,
    profiles: new Map<string, ReaderCastProfile>(),
  });

  constructor(options: ReaderCastOptionsOptions) {
    this.enabled = options.enabled;
    this.profiles = options.profiles;
    this.chapterEffects = options.chapterEffects !== undefined
      ? options.chapterEffects
      : new Map<number, string>();
    this.characterEffects = options.characterEffects !== undefined
      ? options.characterEffects
      : new Map<string, string>();
    this.bubbles = options.bubbles !== undefined
      ? options.bubbles
      : new Map<string, ReaderCharacterStyle>();
  }

  hasVoiceEffect(characterName: string, quoteOrdinal: number): boolean {
    const chapterEffect = this.chapterEffects.get(quoteOrdinal);
    if (chapterEffect !== undefined && isNotBlank(chapterEffect)) return true;
    const characterEffect = this.characterEffects.get(characterName);
    return isNotBlank(characterName) && characterEffect !== undefined && isNotBlank(characterEffect);
  }

  copy(patch: ReaderCastOptionsPatch): ReaderCastOptions {
    return new ReaderCastOptions({
      enabled: patch.enabled ?? this.enabled,
      profiles: patch.profiles ?? this.profiles,
      chapterEffects: patch.chapterEffects ?? this.chapterEffects,
      characterEffects: patch.characterEffects ?? this.characterEffects,
      bubbles: patch.bubbles ?? this.bubbles,
    });
  }
}

/** Kotlin String.isNotBlank()。 */
function isNotBlank(value: string): boolean {
  return value.trim().length > 0;
}

/** ReaderMeasuredInlineItemText 的构造参数。 */
export interface ReaderMeasuredInlineItemTextOptions {
  value: string;
  widthPx: number;
  style: ReaderTextStyle;
  chapterPosition: number;
  link?: string | null;
  markingId?: string | null;
  lineHeightPx?: number | null;
  baselineOffsetPx?: number | null;
  baselineShiftPx?: number;
}

export class ReaderMeasuredInlineItemText {
  readonly kind: "Text";
  readonly value: string;
  readonly widthPx: number;
  readonly style: ReaderTextStyle;
  readonly chapterPosition: number;
  readonly link: string | null;
  readonly markingId: string | null;
  readonly lineHeightPx: number | null;
  readonly baselineOffsetPx: number | null;
  /** Positive values move this glyph below the line baseline; negative values move it above. */
  readonly baselineShiftPx: number;

  constructor(options: ReaderMeasuredInlineItemTextOptions) {
    this.kind = "Text";
    this.value = options.value;
    this.widthPx = options.widthPx;
    this.style = options.style;
    this.chapterPosition = options.chapterPosition;
    this.link = options.link !== undefined ? options.link : null;
    this.markingId = options.markingId !== undefined ? options.markingId : null;
    this.lineHeightPx = options.lineHeightPx !== undefined ? options.lineHeightPx : null;
    this.baselineOffsetPx = options.baselineOffsetPx !== undefined ? options.baselineOffsetPx : null;
    this.baselineShiftPx = options.baselineShiftPx ?? 0;
  }
}

/** ReaderMeasuredInlineItemImage 的构造参数。 */
export interface ReaderMeasuredInlineItemImageOptions {
  source: string;
  widthPx: number;
  heightPx: number;
  chapterPosition: number;
  action?: string | null;
}

export class ReaderMeasuredInlineItemImage {
  readonly kind: "Image";
  readonly source: string;
  readonly widthPx: number;
  readonly heightPx: number;
  readonly chapterPosition: number;
  readonly action: string | null;

  constructor(options: ReaderMeasuredInlineItemImageOptions) {
    this.kind = "Image";
    this.source = options.source;
    this.widthPx = options.widthPx;
    this.heightPx = options.heightPx;
    this.chapterPosition = options.chapterPosition;
    this.action = options.action !== undefined ? options.action : null;
  }
}

/** ReaderMeasuredInlineItemRoleCast 的构造参数。 */
export interface ReaderMeasuredInlineItemRoleCastOptions {
  widthPx: number;
  heightPx: number;
  chapterPosition: number;
  raw: string;
  name: string;
  voicePoolLabel: string;
  quoteOrdinal: number;
  voiceEffectMark?: boolean;
}

/**
 * 多角色分配胶囊（已测量）。raw 为标记原文（占语义坐标；未分配占位胶囊为空串）。
 */
export class ReaderMeasuredInlineItemRoleCast {
  readonly kind: "RoleCast";
  readonly widthPx: number;
  readonly heightPx: number;
  readonly chapterPosition: number;
  readonly raw: string;
  readonly name: string;
  readonly voicePoolLabel: string;
  readonly quoteOrdinal: number;
  readonly voiceEffectMark: boolean;

  constructor(options: ReaderMeasuredInlineItemRoleCastOptions) {
    this.kind = "RoleCast";
    this.widthPx = options.widthPx;
    this.heightPx = options.heightPx;
    this.chapterPosition = options.chapterPosition;
    this.raw = options.raw;
    this.name = options.name;
    this.voicePoolLabel = options.voicePoolLabel;
    this.quoteOrdinal = options.quoteOrdinal;
    this.voiceEffectMark = options.voiceEffectMark ?? false;
  }
}

/** ReaderMeasuredInlineItemBgmScene 的构造参数。 */
export interface ReaderMeasuredInlineItemBgmSceneOptions {
  widthPx: number;
  heightPx: number;
  chapterPosition: number;
  paragraphIndex: number;
  poolName: string;
  trackName: string;
}

/** 段首背景音乐胶囊（纯视觉）：不占语义坐标。 */
export class ReaderMeasuredInlineItemBgmScene {
  readonly kind: "BgmScene";
  readonly widthPx: number;
  readonly heightPx: number;
  readonly chapterPosition: number;
  readonly paragraphIndex: number;
  readonly poolName: string;
  readonly trackName: string;

  constructor(options: ReaderMeasuredInlineItemBgmSceneOptions) {
    this.kind = "BgmScene";
    this.widthPx = options.widthPx;
    this.heightPx = options.heightPx;
    this.chapterPosition = options.chapterPosition;
    this.paragraphIndex = options.paragraphIndex;
    this.poolName = options.poolName;
    this.trackName = options.trackName;
  }
}

export type ReaderMeasuredInlineItem =
  | ReaderMeasuredInlineItemText
  | ReaderMeasuredInlineItemImage
  | ReaderMeasuredInlineItemRoleCast
  | ReaderMeasuredInlineItemBgmScene;

/**
 * 行内项里能自己撑起行高的那几种的像素高：行内图、角色胶囊、配乐胶囊。
 */
function tallItemHeightPx(item: ReaderMeasuredInlineItem): number {
  if (item.kind === "Image") return item.heightPx;
  if (item.kind === "RoleCast") return item.heightPx;
  if (item.kind === "BgmScene") return item.heightPx;
  return 0;
}

/** ReaderMeasuredBlockImage 的构造参数。 */
export interface ReaderMeasuredBlockImageOptions {
  source: string;
  intrinsicWidthPx: number;
  intrinsicHeightPx: number;
  chapterPosition: number;
  action?: string | null;
  horizontalAlignment?: ReaderTextAlignmentValue;
  scaleMode?: ReaderImageScaleModeValue;
  pageBreakBefore?: boolean;
  pageBreakAfter?: boolean;
}

export class ReaderMeasuredBlockImage {
  readonly kind: "Image";
  readonly source: string;
  readonly intrinsicWidthPx: number;
  readonly intrinsicHeightPx: number;
  readonly chapterPosition: number;
  readonly action: string | null;
  readonly horizontalAlignment: ReaderTextAlignmentValue;
  readonly scaleMode: ReaderImageScaleModeValue;
  readonly pageBreakBefore: boolean;
  readonly pageBreakAfter: boolean;

  constructor(options: ReaderMeasuredBlockImageOptions) {
    this.kind = "Image";
    this.source = options.source;
    this.intrinsicWidthPx = options.intrinsicWidthPx;
    this.intrinsicHeightPx = options.intrinsicHeightPx;
    this.chapterPosition = options.chapterPosition;
    this.action = options.action !== undefined ? options.action : null;
    this.horizontalAlignment = options.horizontalAlignment !== undefined
      ? options.horizontalAlignment
      : ReaderTextAlignment.CENTER;
    this.scaleMode = options.scaleMode !== undefined
      ? options.scaleMode
      : ReaderImageScaleMode.CONTAIN_NO_UPSCALE;
    this.pageBreakBefore = options.pageBreakBefore ?? false;
    this.pageBreakAfter = options.pageBreakAfter ?? false;
  }
}

/** ReaderMeasuredBlockInlineParagraph 的构造参数。 */
export interface ReaderMeasuredBlockInlineParagraphOptions {
  items: ReaderMeasuredInlineItem[];
  indentCharacters: number;
  alignment: ReaderTextAlignmentValue;
  lineHeightPx: number;
  baselineOffsetPx: number;
  baseTextSizePx: number;
  emphasized?: boolean;
  titleSpacingScale?: number;
  lineSpacingMultiplier?: number;
  letterSpacingPx?: number | null;
  indentWidthPx?: number | null;
  restLineIndentWidthPx?: number;
  leadingIndentItems?: number;
  decorations?: ReaderParagraphDecoration[];
  justifyAtWordBoundaries?: boolean;
}

export class ReaderMeasuredBlockInlineParagraph {
  readonly kind: "InlineParagraph";
  readonly items: ReaderMeasuredInlineItem[];
  readonly indentCharacters: number;
  readonly alignment: ReaderTextAlignmentValue;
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
  readonly decorations: ReaderParagraphDecoration[];
  /** Legacy HTML justification expands word spaces when a line contains several of them. */
  readonly justifyAtWordBoundaries: boolean;

  constructor(options: ReaderMeasuredBlockInlineParagraphOptions) {
    this.kind = "InlineParagraph";
    this.items = options.items;
    this.indentCharacters = options.indentCharacters;
    this.alignment = options.alignment;
    this.lineHeightPx = options.lineHeightPx;
    this.baselineOffsetPx = options.baselineOffsetPx;
    this.baseTextSizePx = options.baseTextSizePx;
    this.emphasized = options.emphasized ?? false;
    this.titleSpacingScale = options.titleSpacingScale ?? 1;
    this.lineSpacingMultiplier = options.lineSpacingMultiplier ?? 1;
    this.letterSpacingPx = options.letterSpacingPx !== undefined ? options.letterSpacingPx : null;
    this.indentWidthPx = options.indentWidthPx !== undefined ? options.indentWidthPx : null;
    this.restLineIndentWidthPx = options.restLineIndentWidthPx ?? 0;
    this.leadingIndentItems = options.leadingIndentItems ?? 0;
    this.decorations = options.decorations !== undefined ? options.decorations : [];
    this.justifyAtWordBoundaries = options.justifyAtWordBoundaries ?? false;
  }
}

/** ReaderMeasuredBlockBlankLine 的构造参数。 */
export interface ReaderMeasuredBlockBlankLineOptions {
  chapterPosition: number;
  lineHeightPx: number;
  lineSpacingMultiplier: number;
  semantic?: boolean;
}

export class ReaderMeasuredBlockBlankLine {
  readonly kind: "BlankLine";
  readonly chapterPosition: number;
  readonly lineHeightPx: number;
  readonly lineSpacingMultiplier: number;
  readonly semantic: boolean;

  constructor(options: ReaderMeasuredBlockBlankLineOptions) {
    this.kind = "BlankLine";
    this.chapterPosition = options.chapterPosition;
    this.lineHeightPx = options.lineHeightPx;
    this.lineSpacingMultiplier = options.lineSpacingMultiplier;
    this.semantic = options.semantic ?? true;
  }
}

/** ReaderMeasuredBlockRule 的构造参数。 */
export interface ReaderMeasuredBlockRuleOptions {
  colorArgb: number;
  widthPx: number;
  verticalPaddingPx: number;
  dashed?: boolean;
  chapterPosition?: number | null;
  semantic?: boolean;
}

export class ReaderMeasuredBlockRule {
  readonly kind: "Rule";
  readonly colorArgb: number;
  readonly widthPx: number;
  readonly verticalPaddingPx: number;
  readonly dashed: boolean;
  /** Non-null for an HTML hr, which retains its existing semantic newline. */
  readonly chapterPosition: number | null;
  readonly semantic: boolean;

  constructor(options: ReaderMeasuredBlockRuleOptions) {
    this.kind = "Rule";
    this.colorArgb = options.colorArgb;
    this.widthPx = options.widthPx;
    this.verticalPaddingPx = options.verticalPaddingPx;
    this.dashed = options.dashed ?? false;
    this.chapterPosition = options.chapterPosition !== undefined ? options.chapterPosition : null;
    this.semantic = options.semantic ?? true;
  }
}

export class ReaderMeasuredBlockPageBreak {
  readonly kind: "PageBreak";

  constructor() {
    this.kind = "PageBreak";
  }
}

export type ReaderMeasuredBlock =
  | ReaderMeasuredBlockImage
  | ReaderMeasuredBlockInlineParagraph
  | ReaderMeasuredBlockBlankLine
  | ReaderMeasuredBlockRule
  | ReaderMeasuredBlockPageBreak;

function isTitleBlock(block: ReaderMeasuredBlock): boolean {
  return block.kind === "InlineParagraph" ? block.emphasized : false;
}

/** Platform-free page assembler. It never creates or mutates legacy TextPage/TextLine objects. */
export class ReaderPaginator {
  /**
   * 整章批次入口：一次拿回全部页。逐页流出走 ReaderPaginationSession。
   */
  static paginateBlocks(
    blocks: ReaderMeasuredBlock[],
    config: ReaderPaginationConfig,
  ): ReaderPage[] {
    return paginateBlocks(blocks, config);
  }
}

/** 模块级入口，便于 import { paginateBlocks }。 */
export function paginateBlocks(
  blocks: ReaderMeasuredBlock[],
  config: ReaderPaginationConfig,
): ReaderPage[] {
  if (blocks.length === 0) return [];
  const session = new ReaderPaginationSession(config);
  for (const block of blocks) session.accept(block);
  return session.finish();
}

export class ReaderPaginationMetrics {
  lineBreakNs: number = 0;
  lineRefineNs: number = 0;
  linePlacementNs: number = 0;
  inlineParagraphs: number = 0;
}

/**
 * 推送式分页会话：accept 推入一个已测量 block，页一成型就经 onPage 流出，finish 收尾。
 */
export class ReaderPaginationSession {
  private readonly config: ReaderPaginationConfig;
  private readonly metrics: ReaderPaginationMetrics | null;

  /** 每页成型即回调；章末页在 finish 内回调。 */
  onPage: ((page: ReaderPage) => void) | null = null;

  private readonly pages: ReaderElement[][] = [];
  private readonly pageTexts: string[] = [];
  private readonly pageExtents: number[] = [];
  private readonly resultPages: ReaderPage[] = [];
  private elements: ReaderElement[] = [];
  private pageText: string = "";
  private y: number;
  private columnIndex: number = 0;
  private columnElementStart: number = 0;
  private columnRows: ReaderLayoutRow[] = [];
  private centeredPageShiftPx: number = 0;

  /** 1-block 前瞻：标题间距要读下一个 block。 */
  private pendingBlock: ReaderMeasuredBlock | null = null;
  private pendingIndex: number = -1;

  constructor(config: ReaderPaginationConfig, metrics: ReaderPaginationMetrics | null = null) {
    this.config = config;
    this.metrics = metrics;
    this.y = config.paddingTopPx;
  }

  /** 推入一个已测量 block。 */
  accept(block: ReaderMeasuredBlock): void {
    const previous = this.pendingBlock;
    if (previous !== null) {
      this.processBlock(
        previous,
        this.pendingIndex,
        true,
        isTitleBlock(block),
      );
    }
    this.pendingIndex += 1;
    this.pendingBlock = block;
  }

  /** 收尾：处理最后一个 block、结束末页、返回全部页（章末页在此流出）。 */
  finish(): ReaderPage[] {
    const pending = this.pendingBlock;
    if (pending !== null) {
      this.processBlock(pending, this.pendingIndex, false, false);
    }
    this.pendingBlock = null;
    if (this.pages.length === 0 && this.elements.length === 0) return [];
    this.finishPage();
    // 只在"标题单独占本章第一页、页内还没有正文行"时把标题块垂直居中。
    const firstPageElements = this.pages.length > 0 ? this.pages[0] : null;
    if (this.config.titlePageCenterVertical &&
      firstPageElements !== null &&
      isTitleOnlyPage(firstPageElements)
    ) {
      let top = Number.POSITIVE_INFINITY;
      let bottom = Number.NEGATIVE_INFINITY;
      for (const element of firstPageElements) {
        if (element.bounds.top < top) top = element.bounds.top;
        if (element.bounds.bottom > bottom) bottom = element.bounds.bottom;
      }
      const available = this.config.contentBottomPx - this.config.paddingTopPx;
      // F32: (available - (bottom - top)) / 2f
      if (bottom - top < available) {
        const delta = this.config.paddingTopPx + (available - (bottom - top)) / 2 - top;
        if (delta !== 0) {
          for (let elementIndex = 0; elementIndex < firstPageElements.length; elementIndex++) {
            firstPageElements[elementIndex] = this.shiftElement(firstPageElements[elementIndex], delta);
          }
          this.centeredPageShiftPx = delta;
        }
      }
    }
    const lastIndex = this.pages.length - 1;
    if (lastIndex >= 0) this.emitPage(lastIndex, true);
    return this.resultPages;
  }

  private processBlock(
    block: ReaderMeasuredBlock,
    index: number,
    hasFollowingBlock: boolean,
    nextIsTitle: boolean,
  ): void {
    const isTitle = isTitleBlock(block);
    if (isTitle && index === 0) this.y += this.config.titleTopSpacingPx;
    if (block.kind === "Image") {
      this.addImage(block);
    } else if (block.kind === "InlineParagraph") {
      this.addInlineParagraph(block, index, hasFollowingBlock);
    } else if (block.kind === "BlankLine") {
      this.addBlankLine(block, index, hasFollowingBlock);
    } else if (block.kind === "Rule") {
      this.addRule(block, index, hasFollowingBlock);
    } else {
      this.advanceColumn();
    }
    if (isTitle) {
      // F32: titleSegmentSpacingPx * titleSpacingScale
      this.y += nextIsTitle
        ? this.config.titleSegmentSpacingPx * (block.kind === "InlineParagraph" ? block.titleSpacingScale : 1)
        : this.config.titleBottomSpacingPx;
    }
  }

  private columnLeft(): number {
    // F32: paddingLeftPx + columnIndex * columnStridePx
    return this.config.paddingLeftPx + this.columnIndex * this.config.columnStridePx;
  }

  private columnHasContent(): boolean {
    return this.elements.length > this.columnElementStart;
  }

  private addPageUnderline(underlineElementStart: number, lineBottom: number): void {
    const underline = this.config.pageUnderline;
    if (underline === null) return;
    if (this.elements.length <= underlineElementStart) return;
    const rowElements = this.elements.slice(underlineElementStart, this.elements.length);
    let start: number;
    let end: number;
    if (underline.extendToColumn) {
      start = this.columnLeft();
      end = this.columnLeft() + this.config.contentWidthPx;
    } else {
      let left = Number.POSITIVE_INFINITY;
      let right = Number.NEGATIVE_INFINITY;
      for (const element of rowElements) {
        if (element.bounds.left < left) left = element.bounds.left;
        if (element.bounds.right > right) right = element.bounds.right;
      }
      start = left;
      end = right;
    }
    // F32: lineBottom + offsetPx
    const y = lineBottom + underline.offsetPx;
    this.elements.push(new ReaderElementRule({
      bounds: new ReaderRect(start, y, end, y),
      colorArgb: underline.colorArgb,
      widthPx: underline.widthPx,
      dashed: underline.dashed,
      dashOnPx: underline.dashOnPx,
      dashOffPx: underline.dashOffPx,
      overlayStyledUnderline: true,
    }));
  }

  private shiftElement(element: ReaderElement, deltaY: number): ReaderElement {
    if (element.kind === "Text") {
      return element.copy({
        bounds: element.bounds.offsetY(deltaY),
        baselinePx: element.baselinePx + deltaY,
      });
    }
    if (element.kind === "Image") {
      return element.copy({
        bounds: element.bounds.offsetY(deltaY),
        touchBounds: element.touchBounds.offsetY(deltaY),
      });
    }
    if (element.kind === "Review") {
      return element.copy({
        bounds: element.bounds.offsetY(deltaY),
        baselinePx: element.baselinePx + deltaY,
      });
    }
    if (element.kind === "Action") {
      return element.copy({ bounds: element.bounds.offsetY(deltaY) });
    }
    if (element.kind === "RoleCast") {
      return element.copy({ bounds: element.bounds.offsetY(deltaY) });
    }
    if (element.kind === "BgmScene") {
      return element.copy({ bounds: element.bounds.offsetY(deltaY) });
    }
    if (element.kind === "Spacer") {
      return element.copy({ bounds: element.bounds.offsetY(deltaY) });
    }
    if (element.kind === "Rule") {
      return element.copy({ bounds: element.bounds.offsetY(deltaY) });
    }
    return element.copy({ bounds: element.bounds.offsetY(deltaY) });
  }

  /** 返回最后一行实际下移量，滚动模式必须把它计入页高。 */
  private justifyColumnBottom(): number {
    if (!this.config.textBottomJustify || this.columnRows.length <= 1) return 0;
    const last = this.columnRows[this.columnRows.length - 1];
    if (last.standaloneImage) return 0;
    // F32: last.bottom - last.top
    const lastHeight = last.bottom - last.top;
    // F32: lineHeightPx * lineSpacingMultiplier
    const reservedLineSpacing = this.config.lineHeightPx * this.config.lineSpacingMultiplier;
    if (this.config.contentBottomPx - (last.bottom + reservedLineSpacing) >= lastHeight) return 0;
    // F32: contentBottomPx - last.bottom
    const surplus = this.config.contentBottomPx - last.bottom;
    if (surplus <= 0) return 0;
    // F32: surplus / (columnRows.size - 1)
    const gap = surplus / (this.columnRows.length - 1);
    for (let rowIndex = 0; rowIndex < this.columnRows.length; rowIndex++) {
      const row = this.columnRows[rowIndex];
      if (rowIndex === 0) continue;
      // F32: gap * rowIndex
      const deltaY = gap * rowIndex;
      for (let elementIndex = row.elementStart; elementIndex < row.elementEnd; elementIndex++) {
        this.elements[elementIndex] = this.shiftElement(this.elements[elementIndex], deltaY);
      }
    }
    return surplus;
  }

  private finishPage(): void {
    const bottomJustifyShift = this.justifyColumnBottom();
    if (this.elements.length > 0) {
      this.pages.push(this.elements);
      this.pageTexts.push(this.pageText);
      this.pageExtents.push(this.config.continuousScroll
        ? Math.max(this.y + bottomJustifyShift - this.config.paddingTopPx, 0)
        : this.config.viewportHeightPx);
      this.elements = [];
      this.pageText = "";
      // 延迟一页流出：刚收尾的页可能是章末页，只有下一次收尾或 finish() 才知道它是不是最后一页。
      if (this.pages.length >= 2) this.emitPage(this.pages.length - 2, false);
    }
    this.y = this.config.paddingTopPx;
    this.columnIndex = 0;
    this.columnElementStart = 0;
    // Reuse the row list; rows were consumed by justifyColumnBottom above.
    this.columnRows.length = 0;
  }

  private advanceColumn(): void {
    if (!this.columnHasContent()) return;
    if (this.columnIndex + 1 < this.config.columnCount) {
      this.justifyColumnBottom();
      this.columnIndex++;
      this.columnElementStart = this.elements.length;
      this.columnRows.length = 0;
      this.y = this.config.paddingTopPx;
    } else {
      this.finishPage();
    }
  }

  private addImage(image: ReaderMeasuredBlockImage): void {
    if (image.pageBreakBefore) this.advanceColumn();
    const sourceWidth = Math.max(image.intrinsicWidthPx, 1);
    const sourceHeight = Math.max(image.intrinsicHeightPx, 1);
    const availableHeight = this.config.contentBottomPx - this.config.paddingTopPx;
    const singleImage = image.scaleMode === ReaderImageScaleMode.FIT_PAGE ||
      (image.pageBreakBefore && image.pageBreakAfter);
    const continuousFullImage = this.config.continuousScroll &&
      image.scaleMode === ReaderImageScaleMode.FIT_WIDTH;
    let scale: number;
    if (singleImage) {
      scale = Math.min(this.config.contentWidthPx / sourceWidth, availableHeight / sourceHeight);
    } else if (continuousFullImage) {
      scale = this.config.contentWidthPx / sourceWidth;
    } else if (image.scaleMode === ReaderImageScaleMode.CONTAIN_NO_UPSCALE) {
      scale = Math.min(
        Math.min(this.config.contentWidthPx / sourceWidth, availableHeight / sourceHeight),
        1,
      );
    } else if (image.scaleMode === ReaderImageScaleMode.FIT_WIDTH) {
      scale = Math.min(this.config.contentWidthPx / sourceWidth, availableHeight / sourceHeight);
    } else {
      throw new Error("single image handled above");
    }
    // F32: sourceWidth * scale / sourceHeight * scale
    const width = sourceWidth * scale;
    const height = sourceHeight * scale;
    if (
      (continuousFullImage
        ? this.y > this.config.contentBottomPx
        : this.y + height > this.config.contentBottomPx) &&
      this.columnHasContent()
    ) this.advanceColumn();
    // F32: paddingTopPx + (availableHeight - height) / 2f
    if (singleImage) this.y = this.config.paddingTopPx + (availableHeight - height) / 2;
    let x: number;
    if (image.horizontalAlignment === ReaderTextAlignment.START ||
      image.horizontalAlignment === ReaderTextAlignment.JUSTIFY
    ) {
      x = this.columnLeft();
    } else if (image.horizontalAlignment === ReaderTextAlignment.CENTER) {
      // F32: columnLeft() + (contentWidthPx - width) / 2f
      x = this.columnLeft() + (this.config.contentWidthPx - width) / 2;
    } else {
      x = this.columnLeft() + this.config.contentWidthPx - width;
    }
    const rowElementStart = this.elements.length;
    this.elements.push(new ReaderElementImage({
      bounds: new ReaderRect(x, this.y, x + width, this.y + height),
      source: image.source,
      action: image.action,
      chapterPosition: image.chapterPosition,
    }));
    this.columnRows.push(new ReaderLayoutRow(
      rowElementStart,
      this.elements.length,
      this.y,
      this.y + height,
      true,
    ));
    this.pageText += "\uFFFC";
    // F32: y += height + paragraphSpacingPx
    this.y += height + this.config.paragraphSpacingPx;
    if (image.pageBreakAfter) this.advanceColumn();
  }

  private addInlineParagraph(
    paragraph: ReaderMeasuredBlockInlineParagraph,
    paragraphIndex: number,
    appendSeparator: boolean,
  ): void {
    if (paragraph.items.length === 0) return;
    const setupStartNs = this.metrics !== null ? nowNs() : 0;
    // F32: 上游 letterSpacing 是 Float（paragraph.letterSpacingPx ?: config.letterSpacingPx 都是 Float）。
    // 在源头量化一次，避免各使用点各自套 fround 造成口径不一致。
    const letterSpacing = Math.fround(paragraph.letterSpacingPx !== null
      ? paragraph.letterSpacingPx
      : this.config.letterSpacingPx);
    // F32: 上游 indentWidth 是 Float——provided 走 .toFloat()，否则按 (baseTextSizePx + letterSpacing) *
    // indentCharacters 的 Float 链算（两操作数各自是 Float，乘法也落在 Float）。indentWidth 还被
    // 下面 lineIndent / available 复用，整体保持在 f32 才与上游同一口径。
    const indentWidth = paragraph.indentWidthPx !== null
      ? Math.fround(paragraph.indentWidthPx)
      : Math.fround(Math.fround(Math.fround(paragraph.baseTextSizePx) + Math.fround(letterSpacing)) * paragraph.indentCharacters);
    let ideographWidth = paragraph.lineHeightPx;
    for (const item of paragraph.items) {
      if (item.kind === "Text" && item.widthPx > 0) {
        ideographWidth = item.widthPx;
        break;
      }
    }
    // 背景图通常只出现在章内少数几段。整段没有背景图时，内缩、绘制实例、邻行探测恒为空。
    let hasBackgroundImages = false;
    const clusters: string[] = [];
    /** 每个字要在左右两侧让出的命中字距（段内恒为 0，只有命中段首字/末字带值）。 */
    const matchSpacingPx: number[] = new Array<number>(paragraph.items.length).fill(0);
    for (let index = 0; index < paragraph.items.length; index++) {
      const item = paragraph.items[index];
      if (item.kind === "Text") {
        if (item.style.backgroundImage !== null) hasBackgroundImages = true;
        // F32: 上游 matchSpacingPx 是 FloatArray，before + after 在 Float 里相加（两操作数各自是 Float）
        matchSpacingPx[index] = Math.fround(Math.fround(item.style.matchSpacingBeforePx) + Math.fround(item.style.matchSpacingAfterPx));
        clusters.push(item.value);
      } else if (item.kind === "Image") {
        clusters.push("\uFFFC");
      } else if (item.kind === "RoleCast") {
        clusters.push("\uFFFC");
      } else {
        clusters.push("");
      }
    }

    const backgroundOf = (index: number): ReaderTextBackgroundImage | null => {
      if (!hasBackgroundImages) return null;
      const item = paragraph.items[index];
      return item.kind === "Text" ? item.style.backgroundImage : null;
    };

    const breakerWidthsPx: number[] = [];
    for (let index = 0; index < paragraph.items.length; index++) {
      // F32: 上游 breakerWidthsPx 是 FloatArray，逐项按 (widthPx + letterSpacing) + matchSpacingPx 的
      // Float 左结合相加；三个输入本身也都是 Float，故先各自量化成 f32 再相加，否则条目自带 f64 尾巴。
      breakerWidthsPx.push(Math.fround(Math.fround(Math.fround(paragraph.items[index].widthPx) + Math.fround(letterSpacing)) + Math.fround(matchSpacingPx[index])));
    }
    const breaker = new ChineseLineBreaker(
      clusters,
      breakerWidthsPx,
      0,
      // F32: 上游 (contentWidthPx - restLineIndentWidthPx).coerceAtLeast(0f).toInt()，两个操作数都是 Float
      Math.trunc(Math.max(Math.fround(Math.fround(this.config.contentWidthPx) - Math.fround(paragraph.restLineIndentWidthPx)), 0)),
      // F32: ideographWidth + letterSpacing（上游两者都是 Float，先各自量化再相加）
      Math.fround(Math.fround(ideographWidth) + Math.fround(letterSpacing)),
      letterSpacing,
      // F32: 上游 (contentWidthPx - indentWidth).coerceAtLeast(0f).toInt()，同上逐项量化
      Math.trunc(Math.max(Math.fround(Math.fround(this.config.contentWidthPx) - indentWidth), 0)),
    );
    const originalEnds = breaker.lineClusterStarts.slice(1);
    const refineStartNs = this.metrics !== null ? nowNs() : 0;
    const starts: number[] = [0];
    // 这里只按字形宽 + 命中字距收紧行尾，让断行结果与不开任何背景图时逐字一致。
    while (starts[starts.length - 1] < paragraph.items.length) {
      const from = starts[starts.length - 1];
      const lineIndent = starts.length === 1 ? indentWidth : paragraph.restLineIndentWidthPx;
      // F32: 上游 available = config.contentWidthPx - lineIndent（两边都是 Float）。必须与 occupiedWidth
      // 的 f32 返回值同处一个契约，否则比较的一侧量化、另一侧不量化会引入新的口径错配。
      const available = Math.fround(Math.fround(this.config.contentWidthPx) - Math.fround(lineIndent));
      // Advance the original visual-line cursor even when a frame forces the preceding row shorter.
      const originalIndex = starts.length - 1;
      let until = originalIndex < originalEnds.length ? originalEnds[originalIndex] : paragraph.items.length;
      if (until < from + 1) until = from + 1;

      const occupiedWidth = (endExclusive: number): number => {
        let widthSum = 0;
        for (let index = from; index < endExclusive; index++) {
          // F32: 上游 (widthPx + matchSpacingPx[index]) 在 Float 里相加，再 .toDouble() 进 Double 累加
          widthSum += Math.fround(Math.fround(paragraph.items[index].widthPx) + matchSpacingPx[index]);
        }
        // F32: 上游 widthSum.toFloat() + letterSpacing * (...)，Float 乘与 Float 加各落一次 f32
        return Math.fround(Math.fround(widthSum) + Math.fround(letterSpacing * Math.max(endExclusive - from - 1, 0)));
      };
      while (until - from > 1 && occupiedWidth(until) > available) {
        const candidate = until - 1;
        if (breaker.isForbiddenBreakAt(candidate)) break;
        // 收窄行尾同样不能把词间空格推到行首。
        if (isWordSpace(clusters[candidate])) break;
        until = candidate;
      }
      starts.push(until);
    }
    const placementStartNs = this.metrics !== null ? nowNs() : 0;
    const startsLastIndex = starts.length - 1;
    for (let lineIndex = 0; lineIndex < startsLastIndex; lineIndex++) {
      const from = starts[lineIndex];
      const until = starts[lineIndex + 1];
      const lineItems = paragraph.items.slice(from, until);
      const itemCount = until - from;

      // 行内项每多一趟遍历，开销就乘上整章字形数：这里把字号缩放、首字颜色、行内图高、
      // 自然宽度、命中留白和空格数并为一次遍历。
      let maxTextScale = 1;
      let maxImageHeightPx = 0;
      let markerColorArgb: number | null = null;
      let widthSum = 0;
      let matchSum = 0;
      let wordSpaceCount = 0;
      // 命中行行距是行级属性：一行里被多条规则命中时按留得最多的那条算。
      let linePadTopPx = 0;
      let linePadBottomPx = 0;
      for (let itemIndex = 0; itemIndex < itemCount; itemIndex++) {
        const item = lineItems[itemIndex];
        // F32: widthSum / matchSum 是 Kotlin 里的 Double 累加，但每个加数先取它的 Float 值
        widthSum += Math.fround(item.widthPx);
        matchSum += matchSpacingPx[from + itemIndex];
        if (item.kind === "Text") {
          // Inline HTML may shrink every glyph in a row. It changes glyph drawing but not the
          // paragraph's base line box.
          // F32: fontSizePx / baseTextSizePx.coerceAtLeast(1f)
          const scale = item.style.fontSizePx / Math.max(paragraph.baseTextSizePx, 1);
          if (scale > maxTextScale) maxTextScale = scale;
          if (markerColorArgb === null) markerColorArgb = item.style.colorArgb;
          if (item.value === " ") wordSpaceCount++;
          const topPad = item.style.linePadTopPx;
          if (topPad > linePadTopPx) linePadTopPx = topPad;
          const bottomPad = item.style.linePadBottomPx;
          if (bottomPad > linePadBottomPx) linePadBottomPx = bottomPad;
        } else {
          const tallHeightPx = tallItemHeightPx(item);
          if (tallHeightPx > maxImageHeightPx) maxImageHeightPx = tallHeightPx;
        }
      }
      // F32: lineHeightPx * maxTextScale
      const fallbackLineHeight = paragraph.lineHeightPx * maxTextScale;
      // F32: baselineOffsetPx * maxTextScale
      const fallbackBaseline = paragraph.baselineOffsetPx * maxTextScale;
      // Keep the paragraph's unshifted line box as the minimum.
      let maxAscent = Number.NEGATIVE_INFINITY;
      let maxDescent = Number.NEGATIVE_INFINITY;
      for (let itemIndex = 0; itemIndex < itemCount; itemIndex++) {
        const item = lineItems[itemIndex];
        if (item.kind !== "Text") continue;
        const ascent = (item.baselineOffsetPx !== null ? item.baselineOffsetPx : fallbackBaseline) -
          item.baselineShiftPx;
        if (ascent > maxAscent) maxAscent = ascent;
        const descent = (item.lineHeightPx !== null ? item.lineHeightPx : fallbackLineHeight) -
          (item.baselineOffsetPx !== null ? item.baselineOffsetPx : fallbackBaseline) +
          item.baselineShiftPx;
        if (descent > maxDescent) maxDescent = descent;
      }
      const lineAscent = Math.max(fallbackBaseline, maxAscent);
      const fallbackDescent = fallbackLineHeight - fallbackBaseline;
      const lineDescent = Math.max(fallbackDescent, maxDescent);
      const textLineHeight = lineAscent + lineDescent;
      const actualLineHeight = Math.max(textLineHeight, maxImageHeightPx);
      // F32: lineAscent + (actualLineHeight - textLineHeight) / 2f
      const lineBaselineOffset = lineAscent + (actualLineHeight - textLineHeight) / 2;
      // 命中行行距算进页底判定，否则下一行会压到上一行的九宫格上边。
      if (this.y + linePadTopPx + actualLineHeight + linePadBottomPx > this.config.contentBottomPx &&
        this.columnHasContent()
      ) this.advanceColumn();
      this.y += linePadTopPx;
      const indent = lineIndex === 0 ? indentWidth : paragraph.restLineIndentWidthPx;
      const available = Math.max(this.config.contentWidthPx - indent, 0);
      // F32: 上游 widthSum.toFloat() + letterSpacing * (...) + matchSum.toFloat()，左结合逐次落 f32
      const naturalWidth = Math.fround(Math.fround(Math.fround(widthSum) + Math.fround(letterSpacing * Math.max(itemCount - 1, 0))) + Math.fround(matchSum));
      const indentItems = clampInt(paragraph.leadingIndentItems - from, 0, itemCount);
      // 紧贴角色/配乐胶囊的那道缝不参与两端对齐。
      const isCapsule = (item: ReaderMeasuredInlineItem): boolean =>
        item.kind === "RoleCast" || item.kind === "BgmScene";

      const gapStretches = (itemIndex: number): boolean => itemIndex >= indentItems &&
        itemIndex < itemCount - 1 &&
        !isCapsule(paragraph.items[from + itemIndex]) &&
        !isCapsule(paragraph.items[from + itemIndex + 1]);

      let stretchableGaps = 0;
      for (let index = 0; index < itemCount - 1; index++) {
        if (gapStretches(index)) stretchableGaps++;
      }
      // The breaker may hang closing punctuation to preserve a forbidden break. Restore the
      // old TextChapterLayout.exceed correction at placement. Invisible trailing spaces must not
      // tighten visible letters.
      let visibleItemCount = itemCount;
      let visibleWidth = naturalWidth;
      while (visibleItemCount > 0 &&
        isWordSpace(clusters[from + visibleItemCount - 1])
      ) {
        visibleItemCount--;
        // F32: 连续 Float 加减
        visibleWidth -= lineItems[visibleItemCount].widthPx + matchSpacingPx[from + visibleItemCount] +
          (visibleItemCount > 0 ? letterSpacing : 0);
      }
      let compressibleGaps: number;
      if (visibleWidth > available) {
        if (visibleItemCount === itemCount) {
          compressibleGaps = stretchableGaps;
        } else {
          let count = 0;
          for (let index = 0; index < visibleItemCount - 1; index++) {
            if (gapStretches(index)) count++;
          }
          compressibleGaps = count;
        }
      } else {
        compressibleGaps = 0;
      }
      // F32: (available - visibleWidth).coerceAtMost(0f) / compressibleGaps
      const compressionGap = compressibleGaps > 0
        ? Math.min(available - visibleWidth, 0) / compressibleGaps
        : 0;
      const shouldJustify = paragraph.alignment === ReaderTextAlignment.JUSTIFY &&
        lineIndex < startsLastIndex - 1;
      // F32: (available - naturalWidth).coerceAtLeast(0f)——两侧已经是 f32 值，差值本身也要落 f32
      // （上游是 Float 相减）；不落的话这份多出来的 f64 精度会一路漏进对齐间隙与落笔 x。
      const residualWidth = shouldJustify ? Math.max(Math.fround(available - naturalWidth), 0) : 0;
      // F32: residualWidth / wordSpaceCount（Float / Int → Float）
      const wordSpaceExtra = (paragraph.justifyAtWordBoundaries && wordSpaceCount > 1)
        ? Math.fround(residualWidth / wordSpaceCount)
        : 0;
      // F32: residualWidth / stretchableGaps（Float / Int → Float）
      const justifyGap = (wordSpaceExtra === 0 && stretchableGaps > 0)
        ? Math.fround(residualWidth / stretchableGaps)
        : 0;
      // F32: 上游 CENTER 是 (available - naturalWidth).coerceAtLeast(0f) / 2f、END 是同一个残差，
      // 残差同样要按 Float 落 f32，否则端对齐与居中会在半像素级漂移。
      let x = this.columnLeft() + indent + (paragraph.alignment === ReaderTextAlignment.CENTER
        ? Math.fround(Math.max(Math.fround(available - naturalWidth), 0) / 2)
        : (paragraph.alignment === ReaderTextAlignment.END
          ? Math.max(Math.fround(available - naturalWidth), 0)
          : 0));
      const rowElementStart = this.elements.length;
      const markerColor = markerColorArgb !== null ? markerColorArgb : (0xff000000 | 0);
      for (const decoration of paragraph.decorations) {
        if (decoration.kind === "QUOTE") {
          this.elements.push(new ReaderElementParagraphMarker({
            bounds: new ReaderRect(
              this.columnLeft() + decoration.leadingOffsetPx + decoration.sizePx / 2,
              this.y,
              this.columnLeft() + decoration.leadingOffsetPx + decoration.sizePx / 2,
              this.y + actualLineHeight,
            ),
            colorArgb: decoration.colorArgb !== null ? decoration.colorArgb : markerColor,
            strokeWidthPx: decoration.sizePx,
            circular: false,
          }));
        } else if (decoration.kind === "BULLET") {
          if (lineIndex === 0) {
            this.elements.push(new ReaderElementParagraphMarker({
              bounds: new ReaderRect(
                this.columnLeft() + decoration.leadingOffsetPx + decoration.sizePx,
                decoration.label === null ? this.y + actualLineHeight / 2 : this.y,
                decoration.label === null
                  ? this.columnLeft() + decoration.leadingOffsetPx + decoration.sizePx
                  : this.columnLeft() + indent - paragraph.baseTextSizePx * 0.2,
                decoration.label === null
                  ? this.y + actualLineHeight / 2
                  : this.y + lineBaselineOffset,
              ),
              colorArgb: decoration.colorArgb !== null ? decoration.colorArgb : markerColor,
              strokeWidthPx: decoration.sizePx * 2,
              circular: true,
              label: decoration.label,
              textSizePx: paragraph.baseTextSizePx,
            }));
          }
        }
      }
      // Processed body text can retain its indentation as real leading glyphs.
      const underlineElementStart = this.elements.length + indentItems;
      let previousItemBackground: ReaderTextBackgroundImage | null = null;
      let previousMatchSpacingAfterPx = 0;
      for (let itemIndex = 0; itemIndex < lineItems.length; itemIndex++) {
        const item = lineItems[itemIndex];
        const matchStyle = item.kind === "Text" ? item.style : null;
        const spacingBefore = matchStyle !== null ? matchStyle.matchSpacingBeforePx : 0;
        x += spacingBefore;
        const itemBackground = backgroundOf(from + itemIndex);
        if (item.kind === "Text") {
          const expandedWordSpace = item.value === " " ? wordSpaceExtra : 0;
          this.elements.push(new ReaderElementText({
            bounds: new ReaderRect(
              x,
              this.y,
              x + item.widthPx + expandedWordSpace,
              this.y + actualLineHeight,
            ),
            baselinePx: this.y + lineBaselineOffset + item.baselineShiftPx,
            value: item.value,
            style: item.style,
            selected: false,
            emphasized: paragraph.emphasized,
            link: item.link,
            markingId: item.markingId,
            chapterPosition: item.chapterPosition,
            paragraphIndex: paragraphIndex,
            // 富文本逐项样式：与前一项同背景图才视作同一 run 的延续。
            continuesBackgroundRun: itemBackground !== null &&
              itemIndex > 0 &&
              previousItemBackground !== null &&
              previousItemBackground.equals(itemBackground) &&
              spacingBefore <= 0 &&
              previousMatchSpacingAfterPx <= 0,
            backgroundFrameTopPx: itemBackground !== null ? frameTopPx(itemBackground, actualLineHeight) : 0,
            backgroundFrameBottomPx: itemBackground !== null ? frameBottomPx(itemBackground, actualLineHeight) : 0,
            backgroundFrameLeftPx: itemBackground !== null ? frameLeftPx(itemBackground, actualLineHeight) : 0,
            backgroundFrameRightPx: itemBackground !== null ? frameRightPx(itemBackground, actualLineHeight) : 0,
          }));
        } else if (item.kind === "Image") {
          // F32: y + (actualLineHeight - heightPx) / 2f
          const imageTop = this.y + (actualLineHeight - item.heightPx) / 2;
          this.elements.push(new ReaderElementImage({
            bounds: new ReaderRect(
              x,
              imageTop,
              x + item.widthPx,
              imageTop + item.heightPx,
            ),
            source: item.source,
            action: item.action,
            chapterPosition: item.chapterPosition,
            // 行内图必须带标记：绘制期按位图长宽比重新算几何。
            inline: true,
            touchBounds: new ReaderRect(x, this.y, x + item.widthPx, this.y + actualLineHeight),
          }));
        } else if (item.kind === "RoleCast") {
          // 胶囊垂直居中于行盒；头像/角色 id 由平台预取的档案补全。
          const capTop = this.y + (actualLineHeight - item.heightPx) / 2;
          const profile = this.config.castOptions.profiles.get(item.name);
          this.elements.push(new ReaderElementRoleCast({
            bounds: new ReaderRect(
              x,
              capTop,
              x + item.widthPx,
              capTop + item.heightPx,
            ),
            name: item.name,
            voicePoolLabel: item.voicePoolLabel,
            avatarUri: profile !== undefined ? profile.avatarUri : "",
            assigned: item.name.length > 0,
            voiceEffectMark: item.voiceEffectMark,
            quoteOrdinal: item.quoteOrdinal,
            characterId: profile !== undefined ? profile.characterId : "",
            chapterPosition: item.chapterPosition,
          }));
        } else {
          // 垂直居中于行盒，与角色胶囊同一套算法。
          const capTop = this.y + (actualLineHeight - item.heightPx) / 2;
          this.elements.push(new ReaderElementBgmScene({
            bounds: new ReaderRect(
              x,
              capTop,
              x + item.widthPx,
              capTop + item.heightPx,
            ),
            paragraphIndex: item.paragraphIndex,
            poolName: item.poolName,
            trackName: item.trackName,
            chapterPosition: item.chapterPosition,
          }));
        }
        if (item.kind === "Text") {
          this.pageText += item.value;
        } else if (item.kind === "RoleCast") {
          this.pageText += item.raw;
        } else if (item.kind === "BgmScene") {
          // 配乐胶囊零字符：正文语义坐标与不开时逐字节一致。
          this.pageText += "";
        } else {
          this.pageText += "\uFFFC";
        }
        // F32: x += widthPx + letterSpacing + matchSpacingAfterPx + wordSpaceExtra
        x += item.widthPx + letterSpacing +
          (matchStyle !== null ? matchStyle.matchSpacingAfterPx : 0) +
          (item.kind === "Text" && item.value === " " ? wordSpaceExtra : 0);
        if (gapStretches(itemIndex)) {
          x += justifyGap;
          if (itemIndex < visibleItemCount - 1) x += compressionGap;
        }
        // 胶囊对背景 run 完全透明：不把它的 null 覆盖上去，run 才会跨过胶囊连成同一个气泡。
        if (item.kind !== "RoleCast" && item.kind !== "BgmScene") {
          previousItemBackground = itemBackground;
          previousMatchSpacingAfterPx = matchStyle !== null ? matchStyle.matchSpacingAfterPx : 0;
        }
      }
      // F32: y + actualLineHeight
      this.addPageUnderline(underlineElementStart, this.y + actualLineHeight);
      this.columnRows.push(new ReaderLayoutRow(
        rowElementStart,
        this.elements.length,
        this.y,
        this.y + actualLineHeight,
      ));
      // 正文所有段落共用同一套行推进：行盒 × 行距倍率。命中行行距不进行盒、也不乘行距。
      // F32: y += linePadBottomPx + actualLineHeight * lineSpacingMultiplier
      this.y += linePadBottomPx + actualLineHeight * paragraph.lineSpacingMultiplier;
    }
    if (appendSeparator) {
      this.pageText += "\n";
      this.y += paragraph.emphasized
        ? (this.config.titleParagraphSpacingPx !== null
          ? this.config.titleParagraphSpacingPx
          : this.config.paragraphSpacingPx) * paragraph.titleSpacingScale
        : this.config.paragraphSpacingPx;
    }
    if (this.metrics !== null) {
      const endNs = nowNs();
      this.metrics.lineBreakNs += refineStartNs - setupStartNs;
      this.metrics.lineRefineNs += placementStartNs - refineStartNs;
      this.metrics.linePlacementNs += endNs - placementStartNs;
      this.metrics.inlineParagraphs++;
    }
  }

  private addRule(
    rule: ReaderMeasuredBlockRule,
    paragraphIndex: number,
    appendSeparator: boolean,
  ): void {
    // F32: verticalPaddingPx * 2f + widthPx
    const requiredHeight = rule.verticalPaddingPx * 2 + rule.widthPx;
    if (this.y + requiredHeight > this.config.contentBottomPx && this.columnHasContent()) {
      this.advanceColumn();
    }
    const lineY = this.y + rule.verticalPaddingPx;
    const rowElementStart = this.elements.length;
    const chapterPosition = rule.chapterPosition;
    if (chapterPosition !== null) {
      this.elements.push(new ReaderElementSpacer({
        bounds: new ReaderRect(
          this.columnLeft(),
          lineY,
          this.columnLeft() + this.config.contentWidthPx,
          lineY + rule.widthPx,
        ),
        chapterPosition: chapterPosition,
        paragraphIndex: paragraphIndex,
        semanticLength: rule.semantic ? 1 : 0,
      }));
    }
    this.elements.push(new ReaderElementRule({
      bounds: new ReaderRect(
        this.columnLeft(),
        lineY,
        this.columnLeft() + this.config.contentWidthPx,
        lineY + rule.widthPx,
      ),
      colorArgb: rule.colorArgb,
      widthPx: rule.widthPx,
      dashed: rule.dashed,
    }));
    this.columnRows.push(new ReaderLayoutRow(
      rowElementStart,
      this.elements.length,
      lineY,
      lineY + rule.widthPx,
    ));
    this.y += requiredHeight;
    if (rule.semantic && rule.chapterPosition !== null && appendSeparator) {
      this.pageText += "\n";
      this.y += this.config.paragraphSpacingPx;
    }
  }

  private addBlankLine(
    blank: ReaderMeasuredBlockBlankLine,
    paragraphIndex: number,
    appendSeparator: boolean,
  ): void {
    const height = blank.lineHeightPx;
    if (this.y + height > this.config.contentBottomPx && this.columnHasContent()) {
      this.advanceColumn();
    }
    const rowElementStart = this.elements.length;
    this.elements.push(new ReaderElementSpacer({
      bounds: new ReaderRect(
        this.columnLeft(),
        this.y,
        this.columnLeft() + this.config.contentWidthPx,
        this.y + height,
      ),
      chapterPosition: blank.chapterPosition,
      paragraphIndex: paragraphIndex,
      semanticLength: blank.semantic ? 1 : 0,
    }));
    this.columnRows.push(new ReaderLayoutRow(
      rowElementStart,
      this.elements.length,
      this.y,
      this.y + height,
    ));
    // F32: height * lineSpacingMultiplier
    this.y += height * blank.lineSpacingMultiplier;
    if (appendSeparator && blank.semantic) {
      this.pageText += "\n";
      this.y += this.config.paragraphSpacingPx;
    }
  }

  /** 页成型即沉淀成 ReaderPage 并流出；非章末页在下一张页成型时流出（延迟一页）。 */
  private emitPage(pageIndex: number, isLastPage: boolean): void {
    const page = this.buildPage(pageIndex, isLastPage);
    // Kotlin 在这里把已拷贝进页里的 StringBuilder 清空；TS 用不可变 string，无需清理。
    this.resultPages.push(page);
    if (this.onPage !== null) this.onPage(page);
  }

  private buildPage(pageIndex: number, isLastPage: boolean): ReaderPage {
    const pageElements = this.pages[pageIndex];
    const contentCoveredExtentPx = this.pageExtents[pageIndex] + this.centeredPageShiftPx;
    // 单图样式的正文页恒为一屏：按「本页是否含文本/分隔等内容」区分，而不是整章一律收口。
    let isFullViewportPage = false;
    if (this.config.singleImageStyle) {
      for (const element of pageElements) {
        if (element.kind !== "Image") {
          isFullViewportPage = true;
          break;
        }
      }
    }
    const pageExtentPx = isFullViewportPage
      ? Math.max(contentCoveredExtentPx, this.config.contentBottomPx - this.config.paddingTopPx)
      : contentCoveredExtentPx;
    let stackedExtentPx: number;
    if (!this.config.continuousScroll) {
      stackedExtentPx = this.pageExtents[pageIndex];
    } else if (isLastPage) {
      stackedExtentPx = pageExtentPx + this.config.chapterEndPaddingPx;
    } else {
      stackedExtentPx = pageExtentPx;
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
        : this.pageExtents[pageIndex] - this.config.paddingBottomPx,
      contentLeftPx: this.config.paddingLeftPx,
      contentRightPx: this.config.viewportWidthPx - this.config.paddingRightPx,
      elements: pageElements,
      revision: this.config.revision,
      scrollExtentPx: stackedExtentPx,
      decoration: this.config.decoration,
      inlineImagesPreserveScrollLine: this.config.inlineImagesPreserveScrollLine,
      emphasisUnderlineStyle: this.config.emphasisUnderlineStyle,
    });
  }
}

/** 该页是否只有标题文字（对照旧 isTitle && pendingTextPage.lines.isEmpty()）。 */
function isTitleOnlyPage(elements: ReaderElement[]): boolean {
  let hasTitle = false;
  for (const element of elements) {
    if (element.kind !== "Text") continue;
    if (element.emphasized) hasTitle = true;
    else return false;
  }
  return hasTitle;
}

/** Kotlin Int.coerceIn(min, max)。 */
function clampInt(value: number, minimum: number, maximum: number): number {
  if (value < minimum) return minimum;
  if (value > maximum) return maximum;
  return value;
}

/** 高精度计时器契约：ArkTS 没有 globalThis，改由宿主注入后放进模块级变量。 */
export interface ReaderPerformanceTimer {
  now(): number;
}

/** 模块级计时器：宿主通过 setReaderPerformanceTimer 注入；未注入时退回 Date.now()。 */
let hostPerformanceTimer: ReaderPerformanceTimer | null = null;

/** 注入高精度计时器（只影响 metrics，不参与布局）。传 null 恢复 Date.now()。 */
export function setReaderPerformanceTimer(timer: ReaderPerformanceTimer | null): void {
  hostPerformanceTimer = timer;
}

/**
 * Kotlin System.nanoTime() 的等价物（只用于 metrics，不参与布局，不影响页文本）。
 * ArkTS 不支持 globalThis，因此不再运行时探测宿主全局，改由 setReaderPerformanceTimer 注入。
 */
function nowNs(): number {
  const timer = hostPerformanceTimer;
  return Math.round((timer !== null ? timer.now() : Date.now()) * 1000000);
}
