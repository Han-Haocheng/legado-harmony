// Kotlin 源: .refs/pag-exp/src/layout/ParagraphDecoration.kt（类型抽取桩）
//
// 约定同 model/ReaderPage.ts。

export type ReaderParagraphDecorationKind = "QUOTE" | "BULLET";

export const ReaderParagraphDecorationKind = {
  QUOTE: "QUOTE",
  BULLET: "BULLET",
} as const;

export class ReaderParagraphDecoration {
  readonly kind: ReaderParagraphDecorationKind;
  readonly colorArgb: number | null;
  readonly sizePx: number;
  readonly leadingOffsetPx: number;
  readonly label: string | null;

  constructor(options: {
    kind: ReaderParagraphDecorationKind;
    colorArgb: number | null;
    sizePx: number;
    leadingOffsetPx?: number;
    label?: string | null;
  }) {
    this.kind = options.kind;
    this.colorArgb = options.colorArgb;
    this.sizePx = options.sizePx;
    this.leadingOffsetPx = options.leadingOffsetPx ?? 0;
    this.label = options.label !== undefined ? options.label : null;
  }

  copy(patch: Partial<ReaderParagraphDecoration>): ReaderParagraphDecoration {
    return new ReaderParagraphDecoration({
      kind: patch.kind ?? this.kind,
      colorArgb: patch.colorArgb !== undefined ? patch.colorArgb : this.colorArgb,
      sizePx: patch.sizePx ?? this.sizePx,
      leadingOffsetPx: patch.leadingOffsetPx ?? this.leadingOffsetPx,
      label: patch.label !== undefined ? patch.label : this.label,
    });
  }
}

export class ReaderImageDimensions {
  readonly widthPx: number;
  readonly heightPx: number;

  constructor(widthPx: number, heightPx: number) {
    this.widthPx = widthPx;
    this.heightPx = heightPx;
  }

  copy(patch: Partial<ReaderImageDimensions>): ReaderImageDimensions {
    return new ReaderImageDimensions(
      patch.widthPx ?? this.widthPx,
      patch.heightPx ?? this.heightPx,
    );
  }
}

export type ReaderImageLayoutMode = "AUTO" | "INLINE" | "STANDALONE" | "FULL_WIDTH" | "SINGLE_PAGE";

export const ReaderImageLayoutMode = {
  AUTO: "AUTO",
  INLINE: "INLINE",
  STANDALONE: "STANDALONE",
  FULL_WIDTH: "FULL_WIDTH",
  SINGLE_PAGE: "SINGLE_PAGE",
} as const;

/** Kotlin: enum ReaderInlineImagePlaceholder(val placeholderChar: String) */
export type ReaderInlineImagePlaceholder = {
  readonly name: "SRC_REPLACE" | "REVIEW";
  readonly placeholderChar: string;
};

export const ReaderInlineImagePlaceholder = {
  SRC_REPLACE: { name: "SRC_REPLACE", placeholderChar: "\u888E" },
  REVIEW: { name: "REVIEW", placeholderChar: "\uA9C1" },
} as const;
