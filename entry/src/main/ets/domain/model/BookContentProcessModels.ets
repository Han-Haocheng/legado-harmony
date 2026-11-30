/**
 * BookContentProcessModels —— 上游 domain/model/BookContentProcessModels.kt（105 行，5 个类型）逐项复刻。
 *
 * 形态差异（本仓既有做法）：
 *  - @Keep data class -> 带只读字段与默认值构造参数的类；Float -> number；Int? -> number | null；
 *  - enum class MarkingEffect 带属性与实例/伴生方法：ArkTS enum 装不下，改用「类 + 静态常量 + 静态方法」
 *    （与 model/MatchMode.ets、model/HomepageModels.ets 同口径）；常量值取枚举名，
 *    方法签名从 receiver 改为首参 effect；
 *  - 颜色常量 0xFF63C37D.toInt() -> -10258563（Kotlin Int 的有符号等价值）。
 */
export class TextProcessAnchor {
  readonly chapterIndex: number;
  readonly chapterPosition: number | null;
  readonly selectedText: string;
  readonly contextBefore: string;
  readonly contextAfter: string;
  readonly normalizedTextHash: string;

  constructor(chapterIndex: number, selectedText: string, normalizedTextHash: string,
    chapterPosition: number | null = null, contextBefore: string = '', contextAfter: string = '') {
    this.chapterIndex = chapterIndex;
    this.chapterPosition = chapterPosition;
    this.selectedText = selectedText;
    this.contextBefore = contextBefore;
    this.contextAfter = contextAfter;
    this.normalizedTextHash = normalizedTextHash;
  }
}

export class TextProcessAction {
  /** 上游 companion object 的 5 个类型常量 */
  static readonly TYPE_REPLACE: string = 'replace';
  static readonly TYPE_DELETE: string = 'delete';
  static readonly TYPE_INSERT_BEFORE: string = 'insert_before';
  static readonly TYPE_INSERT_AFTER: string = 'insert_after';
  /** 用户划线/高亮标记：不改文本，样式由 styleJson 承载，文本仅供锚点定位。 */
  static readonly TYPE_MARK: string = 'mark';

  readonly type: string;
  readonly replacement: string | null;
  readonly text: string | null;

  constructor(type: string, replacement: string | null = null, text: string | null = null) {
    this.type = type;
    this.replacement = replacement;
    this.text = text;
  }

  /** 上游 companion object { fun replace(replacement: String): TextProcessAction } */
  static replace(replacement: string): TextProcessAction {
    return new TextProcessAction(TextProcessAction.TYPE_REPLACE, replacement, null);
  }

  /** 上游 companion object { fun delete(): TextProcessAction } */
  static delete(): TextProcessAction {
    return new TextProcessAction(TextProcessAction.TYPE_DELETE, null, null);
  }
}

export class TextProcessStyle {
  readonly textColor: number | null;
  readonly bgColor: number | null;
  readonly underlineMode: number;
  readonly underlineColor: number | null;
  readonly underlineWidth: number;
  readonly underlineOffset: number;
  readonly underlineSvgPath: string | null;

  constructor(textColor: number | null = null, bgColor: number | null = null,
    underlineMode: number = 0, underlineColor: number | null = null, underlineWidth: number = 1,
    underlineOffset: number = 2, underlineSvgPath: string | null = null) {
    this.textColor = textColor;
    this.bgColor = bgColor;
    this.underlineMode = underlineMode;
    this.underlineColor = underlineColor;
    this.underlineWidth = underlineWidth;
    this.underlineOffset = underlineOffset;
    this.underlineSvgPath = underlineSvgPath;
  }
}

/**
 * 用户划线/高亮笔记的互斥效果（上游 enum class MarkingEffect，7 个值 + 属性 + 3 个方法）。
 *
 * 上游注释（语义要保留）：样式即类型——book_marks 不再存 kind 列，效果由 TextProcessStyle 推导/生成，
 * 渲染引擎按 styleJson 画线，效果本身与「划线 vs 高亮」的老二元 kind 等价。
 */
export class MarkingEffect {
  static readonly SOLID: string = 'SOLID';
  static readonly WAVE: string = 'WAVE';
  static readonly DASHED: string = 'DASHED';
  static readonly STRIKE: string = 'STRIKE';
  static readonly HIGHLIGHT: string = 'HIGHLIGHT';
  static readonly BG: string = 'BG';
  static readonly TEXT: string = 'TEXT';

  /** 标记默认颜色（绿色）：上游 0xFF63C37D.toInt() */
  static readonly DEFAULT_COLOR: number = -10258563;

  /** 上游 entries（按声明顺序） */
  static entries(): string[] {
    return [MarkingEffect.SOLID, MarkingEffect.WAVE, MarkingEffect.DASHED, MarkingEffect.STRIKE,
      MarkingEffect.HIGHLIGHT, MarkingEffect.BG, MarkingEffect.TEXT];
  }

  /** 上游 val isUnderline: Boolean get()（下划线类效果，对应 underlineMode != 0） */
  static isUnderline(effect: string): boolean {
    return effect === MarkingEffect.SOLID || effect === MarkingEffect.WAVE
      || effect === MarkingEffect.DASHED || effect === MarkingEffect.STRIKE
      || effect === MarkingEffect.HIGHLIGHT;
  }

  /**
   * 上游 fun toStyle(color: Int): TextProcessStyle。
   * 背景色自动半透明（约 20% alpha），避免不透明背景盖住正文；下划线/荧光/字体色用原色，
   * 透明度由所选颜色的 alpha 决定，不再附加默认透明度。
   */
  static toStyle(effect: string, color: number): TextProcessStyle {
    if (effect === MarkingEffect.SOLID) {
      return new TextProcessStyle(null, null, 1, color);
    }
    if (effect === MarkingEffect.WAVE) {
      return new TextProcessStyle(null, null, 3, color);
    }
    if (effect === MarkingEffect.DASHED) {
      return new TextProcessStyle(null, null, 2, color);
    }
    if (effect === MarkingEffect.STRIKE) {
      return new TextProcessStyle(null, null, 6, color);
    }
    if (effect === MarkingEffect.HIGHLIGHT) {
      return new TextProcessStyle(null, null, 7, color);
    }
    if (effect === MarkingEffect.BG) {
      return new TextProcessStyle(null, ((color & 0x00FFFFFF) | 0x33000000));
    }
    // TEXT
    return new TextProcessStyle(color, null);
  }

  /** 从样式反推效果：编辑已有标记时预填 5x1 格。未知下划线模式回退单实线。 */
  static fromStyle(style: TextProcessStyle | null): string {
    if (style === null) {
      return MarkingEffect.SOLID;
    }
    if (style.underlineMode === 1) {
      return MarkingEffect.SOLID;
    }
    if (style.underlineMode === 3) {
      return MarkingEffect.WAVE;
    }
    if (style.underlineMode === 2) {
      return MarkingEffect.DASHED;
    }
    if (style.underlineMode === 6) {
      return MarkingEffect.STRIKE;
    }
    if (style.underlineMode === 7) {
      return MarkingEffect.HIGHLIGHT;
    }
    if (style.bgColor !== null) {
      return MarkingEffect.BG;
    }
    if (style.textColor !== null) {
      return MarkingEffect.TEXT;
    }
    return MarkingEffect.SOLID;
  }

  /** 取样式的「展示色」：下划线取线色，背景剥掉 alpha 取底色，字体取字色。 */
  static colorOf(style: TextProcessStyle | null): number {
    if (style === null) {
      return MarkingEffect.DEFAULT_COLOR;
    }
    if (style.underlineColor !== null) {
      return style.underlineColor;
    }
    if (style.bgColor !== null) {
      return ((style.bgColor & 0x00FFFFFF) | 0xFF000000);
    }
    if (style.textColor !== null) {
      return style.textColor;
    }
    return MarkingEffect.DEFAULT_COLOR;
  }
}
