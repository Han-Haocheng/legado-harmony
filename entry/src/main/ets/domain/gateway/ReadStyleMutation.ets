/**
 * 上游 domain/gateway/ReadStyleMutation.kt（112 行）逐项复刻：1 个 sealed interface（6 个 data class 变体）
 * + 5 个枚举（Int 42 项 / Float 7 项 / Boolean 10 项 / String 16 项 / Color 11 项）。
 *
 * 形态差异（ArkTS 没有 sealed interface 与嵌套类型）：
 *   - `ReadStyleMutation.IntValue` 这类嵌套变体 → 顶层类 `ReadStyleIntValue`（前缀 ReadStyle + 变体名），
 *     全部 implements ReadStyleMutation 标记接口，判型用 instanceof（对应上游 `is IntValue`）。
 *   - 每个变体的字段保持只读（对应上游 data class 的 val），避免被下游就地改。
 *   - 枚举成员名与上游逐字一致（首字母大写是上游原名，不要改成常量风格）。
 */

/** 上游 sealed interface ReadStyleMutation */
export interface ReadStyleMutation {
}

/** 上游 enum class ReadStyleIntKey（42 项） */
export enum ReadStyleIntKey {
  TextSize, LineSpacing, ParagraphSpacing, TextBold, TitleMode, TitleBold,
  TitleLineSpacingExtra, TitleLineSpacingSub, TitleSize, TitleTopSpacing, TitleBottomSpacing,
  TitleSegType, TitleSegDistance, HeaderMode, FooterMode,
  TipHeaderLeft, TipHeaderMiddle, TipHeaderRight,
  TipFooterLeft, TipFooterMiddle, TipFooterRight,
  HeaderFontSize, FooterFontSize, PageAnim, PageAnimSpeed,
  UnderlineHeight, UnderlinePadding,
  PaddingTop, PaddingBottom, PaddingLeft, PaddingRight,
  HeaderPaddingTop, HeaderPaddingBottom, HeaderPaddingLeft, HeaderPaddingRight,
  FooterPaddingTop, FooterPaddingBottom, FooterPaddingLeft, FooterPaddingRight,
  BgType, BgTypeNight, BgTypeEInk, BgAlpha
}

/** 上游 enum class ReadStyleFloatKey（7 项） */
export enum ReadStyleFloatKey {
  LetterSpacing, TitleSegScaling, ShadowRadius, ShadowDx, ShadowDy, DottedBase, DottedRatio
}

/** 上游 enum class ReadStyleBooleanKey（10 项） */
export enum ReadStyleBooleanKey {
  TextItalic, TextShadow, TitleSizeRelative, Underline, DottedLine, UnderlineExtend,
  ShowHeaderLine, ShowFooterLine, ApplyHeaderStyle, StatusIconDark
}

/** 上游 enum class ReadStyleStringKey（16 项） */
export enum ReadStyleStringKey {
  TextFont, ParagraphIndent, TitleFont, TitleSegFlag, HeaderFont, FooterFont,
  CustomTipHeaderLeft, CustomTipHeaderMiddle, CustomTipHeaderRight,
  CustomTipFooterLeft, CustomTipFooterMiddle, CustomTipFooterRight,
  BgStr, BgStrNight, BgStrEInk, StyleName
}

/** 上游 enum class ReadStyleColorKey（11 项） */
export enum ReadStyleColorKey {
  Text, TextAccent, Title, TitleNight, TipHeader, TipHeaderNight, TipFooter, TipFooterNight,
  TipDivider, Shadow, Underline
}

/** 上游 ReadStyleMutation.IntValue(key: ReadStyleIntKey, value: Int) */
export class ReadStyleIntValue implements ReadStyleMutation {
  readonly key: ReadStyleIntKey;
  readonly value: number;

  constructor(key: ReadStyleIntKey, value: number) {
    this.key = key;
    this.value = value;
  }
}

/** 上游 ReadStyleMutation.FloatValue(key: ReadStyleFloatKey, value: Float) */
export class ReadStyleFloatValue implements ReadStyleMutation {
  readonly key: ReadStyleFloatKey;
  readonly value: number;

  constructor(key: ReadStyleFloatKey, value: number) {
    this.key = key;
    this.value = value;
  }
}

/** 上游 ReadStyleMutation.BooleanValue(key: ReadStyleBooleanKey, value: Boolean) */
export class ReadStyleBooleanValue implements ReadStyleMutation {
  readonly key: ReadStyleBooleanKey;
  readonly value: boolean;

  constructor(key: ReadStyleBooleanKey, value: boolean) {
    this.key = key;
    this.value = value;
  }
}

/** 上游 ReadStyleMutation.StringValue(key: ReadStyleStringKey, value: String) */
export class ReadStyleStringValue implements ReadStyleMutation {
  readonly key: ReadStyleStringKey;
  readonly value: string;

  constructor(key: ReadStyleStringKey, value: string) {
    this.key = key;
    this.value = value;
  }
}

/** 上游 ReadStyleMutation.ColorValue(key: ReadStyleColorKey, value: Int) */
export class ReadStyleColorValue implements ReadStyleMutation {
  readonly key: ReadStyleColorKey;
  readonly value: number;

  constructor(key: ReadStyleColorKey, value: number) {
    this.key = key;
    this.value = value;
  }
}

/**
 * 上游 ReadStyleMutation.Background(type: Int, value: String)
 * type 语义同 Config.bgType：0 颜色 / 1 assets 图片 / 2 其它图片。
 */
export class ReadStyleBackground implements ReadStyleMutation {
  readonly type: number;
  readonly value: string;

  constructor(type: number, value: string) {
    this.type = type;
    this.value = value;
  }
}
