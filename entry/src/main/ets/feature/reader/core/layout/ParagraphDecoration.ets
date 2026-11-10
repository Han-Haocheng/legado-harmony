// Kotlin 源: .refs/pag-exp/src/layout/ParagraphDecoration.kt（类型抽取桩）
//
// 约定同 model/ReaderPage.ts。

export type ReaderParagraphDecorationKindValue = "QUOTE" | "BULLET";

/** ReaderParagraphDecorationKind 常量的声明类型：ArkTS 不接受 as const，改为显式 interface。 */
export interface ReaderParagraphDecorationKindMap {
  readonly QUOTE: ReaderParagraphDecorationKindValue;
  readonly BULLET: ReaderParagraphDecorationKindValue;
}

export const ReaderParagraphDecorationKind: ReaderParagraphDecorationKindMap = {
  QUOTE: "QUOTE",
  BULLET: "BULLET",
};

/** ReaderParagraphDecoration 的构造参数。 */
export interface ReaderParagraphDecorationOptions {
  kind: ReaderParagraphDecorationKindValue;
  colorArgb: number | null;
  sizePx: number;
  leadingOffsetPx?: number;
  label?: string | null;
}

/** ReaderParagraphDecoration 的 copy 补丁（语义等同 Partial<ReaderParagraphDecoration>，全部字段可选）。 */
export interface ReaderParagraphDecorationPatch {
  kind?: ReaderParagraphDecorationKindValue;
  colorArgb?: number | null;
  sizePx?: number;
  leadingOffsetPx?: number;
  label?: string | null;
}

export class ReaderParagraphDecoration {
  readonly kind: ReaderParagraphDecorationKindValue;
  readonly colorArgb: number | null;
  readonly sizePx: number;
  readonly leadingOffsetPx: number;
  readonly label: string | null;

  constructor(options: ReaderParagraphDecorationOptions) {
    this.kind = options.kind;
    this.colorArgb = options.colorArgb;
    this.sizePx = options.sizePx;
    this.leadingOffsetPx = options.leadingOffsetPx ?? 0;
    this.label = options.label !== undefined ? options.label : null;
  }

  copy(patch: ReaderParagraphDecorationPatch): ReaderParagraphDecoration {
    return new ReaderParagraphDecoration({
      kind: patch.kind ?? this.kind,
      colorArgb: patch.colorArgb !== undefined ? patch.colorArgb : this.colorArgb,
      sizePx: patch.sizePx ?? this.sizePx,
      leadingOffsetPx: patch.leadingOffsetPx ?? this.leadingOffsetPx,
      label: patch.label !== undefined ? patch.label : this.label,
    });
  }
}

/** ReaderImageDimensions 的 copy 补丁（语义等同 Partial<ReaderImageDimensions>，全部字段可选）。 */
export interface ReaderImageDimensionsPatch {
  widthPx?: number;
  heightPx?: number;
}

export class ReaderImageDimensions {
  readonly widthPx: number;
  readonly heightPx: number;

  constructor(widthPx: number, heightPx: number) {
    this.widthPx = widthPx;
    this.heightPx = heightPx;
  }

  copy(patch: ReaderImageDimensionsPatch): ReaderImageDimensions {
    return new ReaderImageDimensions(
      patch.widthPx ?? this.widthPx,
      patch.heightPx ?? this.heightPx,
    );
  }
}

export type ReaderImageLayoutModeValue = "AUTO" | "INLINE" | "STANDALONE" | "FULL_WIDTH" | "SINGLE_PAGE";

/** ReaderImageLayoutMode 常量的声明类型：ArkTS 不接受 as const，改为显式 interface。 */
export interface ReaderImageLayoutModeMap {
  readonly AUTO: ReaderImageLayoutModeValue;
  readonly INLINE: ReaderImageLayoutModeValue;
  readonly STANDALONE: ReaderImageLayoutModeValue;
  readonly FULL_WIDTH: ReaderImageLayoutModeValue;
  readonly SINGLE_PAGE: ReaderImageLayoutModeValue;
}

export const ReaderImageLayoutMode: ReaderImageLayoutModeMap = {
  AUTO: "AUTO",
  INLINE: "INLINE",
  STANDALONE: "STANDALONE",
  FULL_WIDTH: "FULL_WIDTH",
  SINGLE_PAGE: "SINGLE_PAGE",
};

/** Kotlin: enum ReaderInlineImagePlaceholder(val placeholderChar: String) */
export interface ReaderInlineImagePlaceholderValue {
  readonly name: "SRC_REPLACE" | "REVIEW";
  readonly placeholderChar: string;
}

/** ReaderInlineImagePlaceholder 常量的声明类型：ArkTS 不接受 as const，改为显式 interface。 */
export interface ReaderInlineImagePlaceholderMap {
  readonly SRC_REPLACE: ReaderInlineImagePlaceholderValue;
  readonly REVIEW: ReaderInlineImagePlaceholderValue;
}

export const ReaderInlineImagePlaceholder: ReaderInlineImagePlaceholderMap = {
  SRC_REPLACE: { name: "SRC_REPLACE", placeholderChar: "\u888E" },
  REVIEW: { name: "REVIEW", placeholderChar: "\uA9C1" },
};
