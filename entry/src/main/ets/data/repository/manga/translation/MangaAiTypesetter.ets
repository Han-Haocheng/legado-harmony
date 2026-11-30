/**
 * MangaAiTypesetter —— 上游 data/repository/manga/translation/MangaAiTypesetter.kt（144 行）逐项复刻。
 * 形态差异（本仓既有惯例，见同目录 MangaShapeTextLayout.ets / MangaCloudOcrProtocol.ets）：
 * - object MangaAiTypesetter -> export class + static 成员。
 * - private data class Metrics -> MangaAiTypesetterMetrics（字段 + clone()）。
 * - Android Rect（getTextBounds 的返回值）-> MangaAiTextInk（纯值对象，width/height/exactCenterX/exactCenterY 与上游 Rect 同名）。
 * - Paint.measureText / Paint.getTextBounds 是**字体度量**而不是像素绘制：抽成 MangaAiTextMeasurer 接口注入，
 *   于是字号选择、断行、行高、对齐、基线位置全部可脱离 Bitmap 计算（本文件真实现 + 对拍）。
 * - 上游 draw() 里的局部函数 metrics(size) -> static metricsOf(measurer, style, columns, rows, size)：
 *   paint.textSize 的赋值改为把尺寸作为参数传给 measurer（同一次度量，数值不变）。
 * - 上游 layout(...) 10 参重载调用 -> MangaShapeTextLayout.layoutWithOptions（本端已落地，非替身）。
 *
 * 判类（纯计算 / 像素绘制）：纯计算全部真实现；像素绘制 draw() 已接画字层 MangaTextCanvas（画布/裁剪/两遍绘制/竖排逐字）
 *   与产品侧像素通道 MangaPageComposer.background / erase（两者已由像素车道落地，draw() 按上游顺序调用）。
 *
 * 已复用（不再是 TODO）：MangaTextTypesetter.vertical —— 上游 MangaTextTypesetter.kt:74，
 *   本端已在 MangaTextTypesetter.ets 落地（mangaTextVertical，45,498 项对拍 0 失败），本文件 import 而不复制。
 * TODO(symbol: Character.isLetter / Character.UnicodeScript HAN|HIRAGANA|KATAKANA|HANGUL)
 *   JVM 字符属性在 ArkTS 无等价 API；mangaIsLetter / mangaScriptIsCjk 用码位区段实现。
 *   可证范围：ASCII / Latin-1 补充 / 希腊 / 西里尔 / CJK 统一表意及扩展 A/B / 假名 / 谚文 / 全角字母。
 *   失效范围：罕见的字母补充区段（如 0x1E900 阿德拉米提克、0x10300 古意大利）按非字母计。
 * TODO(symbol: Kotlin Char.isWhitespace) 上游 trim() 与 filterNot { it.isWhitespace() } 用 Kotlin 口径
 *   （排除 U+00A0 / U+2007 / U+202F 三个非断空格）；mangaIsWhitespace + mangaKotlinTrim 复刻该口径，
 *   不用 JS 的 trim()（口径不同，会把非断空格一起裁掉）。
 * TODO(symbol: BreakIterator.getCharacterInstance) ArkTS 无 BreakIterator；mangaGraphemeClusters 是
 *   UAX#29 扩展字素簇的有界替身（代理对 / 组合符号 / ZWJ 序列 / 区域指示符 / 变体选择符 / CRLF）。
 *   失效范围：完整 emoji ZWJ 组合序列不保证逐簇合并（本模块只处理中日文正文，不影响列宽与字号判定）。
 * TODO(symbol: mangaVerticalGlyphs / mangaVerticalDisplay / mangaVerticalRotates) 上游 owner 是
 *   MangaVerticalGlyphs.kt:10/32/41（三个小纯函数），该切片尚未落地；本文件内联 1:1 副本，
 *   mangaVerticalGlyphs 已导出供 MangaOverlayTypesetter 复用（同 mangaTextVertical 的做法），
 *   待 MangaVerticalGlyphs.ets 落地后改为 import 并删除。
 * TODO(symbol: mangaInkContrast) 上游 owner 是 MangaLetteringGeometry.kt:13（3 行纯函数），该切片尚未落地；
 *   本文件内联私有 1:1 副本（同 MangaSourceInkCleanup.ets 的既有做法）。
 * 已复用（不再是 TODO）：MangaTextBox.layoutPixels —— 上游 MangaPageComposer.kt:24，本端已在
 *   MangaPageComposer.ets:186 落地（mangaTextBoxLayoutPixels，单调投影：四边 round 后夹到 0..边），本文件 import 而不复制。
 * TODO(symbol: Color.parseColor / Color.rgb / Color.red|green|blue) android.graphics.Color 无 ArkTS 等价物；
 *   mangaParseColor 按 Android 口径真实现 #RGB / #ARGB / #RRGGBB / #AARRGGBB（不是桩），非法串抛 Error；
 *   颜色掩码按本仓惯例 and 0xff000000 保留 alpha 只换 RGB。
 */

import {
  MangaAiTypesetting, MangaTextAlign, MangaTextVerticalAlign, mangaAiLinesPreserveText,
} from '../../../../domain/model/manga/MangaAiTypesetting';
import { image } from '@kit.ImageKit';
import {
  MangaTextBox, MangaTranslatedRegion, MangaTranslationPlan
} from '../../../../domain/model/manga/MangaTranslation';
import { MangaShapeRect } from './MangaShapeGeometry';
import {
  MangaShapeTextLayout, MangaShapeTextLayoutOrientation, MangaShapeTextLayoutReason,
  MangaShapeTextLayoutResult, MangaShapeTextLayoutRun, MangaShapeTextMeasurerOf,
} from './MangaShapeTextLayout';
import { mangaSourceColumnCount } from './MangaSourceColumns';
import { mangaTextBoxLayoutPixels, mangaTextBoxPixels, MangaPageComposer } from './MangaPageComposer';
import { mangaTextVertical } from './MangaTextTypesetter';
import { MangaTextLayoutException } from './MangaOverlayTypesetter';
import {
  MangaDrawingFontMeasurer, MangaTextCanvas, MangaTextDrawStyle, MangaTextFontSpec, MangaTextJoinStyle,
  MangaTextRect, MangaTextRowPlacement, MangaTextVerticalGlyphPlacement, mangaTextDrawStyleOf,
  mangaTextFontSpecOf, mangaTextRectOf, mangaTextStrokeWidth
} from '../../../../domain/reader/MangaTextCanvas';
import { mangaColorRgb } from '../../../../domain/reader/MangaPixelBuffer';

/** alpha 掩码（颜色掩码保留 alpha 只换 RGB 时用）。 */
const MANGA_ALPHA_MASK = 0xff000000;

/** Android Rect（Paint.getTextBounds 的返回值）：整数四边 + 浮点中心。 */
export class MangaAiTextInk {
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

  get exactCenterX(): number {
    return (this.left + this.right) / 2;
  }

  get exactCenterY(): number {
    return (this.top + this.bottom) / 2;
  }

  clone(): MangaAiTextInk {
    return new MangaAiTextInk(this.left, this.top, this.right, this.bottom);
  }
}

/**
 * 上游同一支 Paint 上的两个度量方法。字体度量不是像素绘制：注入同一套字体度量，
 * 字号选择/断行/行高/对齐/基线就完全可脱离 Bitmap 复算。
 */
export interface MangaAiTextMeasurer {
  measureText(text: string, fontSizePx: number): number;
  textBounds(text: string, fontSizePx: number): MangaAiTextInk;
}

/** 适配类：new MangaAiTextMeasurerOf(measure, bounds)。 */
export class MangaAiTextMeasurerOf implements MangaAiTextMeasurer {
  private readonly measure: (text: string, fontSizePx: number) => number;
  private readonly bounds: (text: string, fontSizePx: number) => MangaAiTextInk;

  constructor(measure: (text: string, fontSizePx: number) => number,
    bounds: (text: string, fontSizePx: number) => MangaAiTextInk) {
    this.measure = measure;
    this.bounds = bounds;
  }

  measureText(text: string, fontSizePx: number): number {
    return this.measure(text, fontSizePx);
  }

  textBounds(text: string, fontSizePx: number): MangaAiTextInk {
    return this.bounds(text, fontSizePx);
  }
}

/**
 * 画字层字体度量 -> MangaAiTextMeasurer 的适配（画字层头注 §3 的「调用点一行适配」）：
 * measureText -> drawing.Font.measureText；textBounds -> TextBlob.bounds（逐边 Math.round，舍入口径未在真机对拍）。
 */
export class MangaAiDrawingMeasurer implements MangaAiTextMeasurer {
  private readonly font: MangaDrawingFontMeasurer;

  constructor() {
    this.font = new MangaDrawingFontMeasurer();
  }

  measureText(text: string, fontSizePx: number): number {
    return this.font.measure(text, fontSizePx);
  }

  textBounds(text: string, fontSizePx: number): MangaAiTextInk {
    const ink: MangaTextRect = this.font.bounds(text, fontSizePx);
    return new MangaAiTextInk(ink.left, ink.top, ink.right, ink.bottom);
  }
}

/** 上游 private data class Metrics(width, height, row, column)。 */
export class MangaAiTypesetterMetrics {
  readonly width: number;
  readonly height: number;
  readonly row: number;
  readonly column: number;

  constructor(width: number, height: number, row: number, column: number) {
    this.width = width;
    this.height = height;
    this.row = row;
    this.column = column;
  }

  clone(): MangaAiTypesetterMetrics {
    return new MangaAiTypesetterMetrics(this.width, this.height, this.row, this.column);
  }
}

/** 纯计算产物：draw() 的输入。含最终字号、行高、列宽与派生列，但不含任何像素。 */
export class MangaAiTypesetterLayout {
  readonly style: MangaAiTypesetting;
  readonly rows: string[];
  readonly columns: string[][];
  readonly requestedSize: number;
  readonly size: number;
  readonly metrics: MangaAiTypesetterMetrics;
  readonly preferredColumns: number | null;
  readonly shortCapsule: boolean;
  readonly attempts: number;
  readonly fits: boolean;

  constructor(style: MangaAiTypesetting, rows: string[], columns: string[][], requestedSize: number, size: number,
    metrics: MangaAiTypesetterMetrics, preferredColumns: number | null, shortCapsule: boolean, attempts: number,
    fits: boolean) {
    this.style = style;
    this.rows = rows;
    this.columns = columns;
    this.requestedSize = requestedSize;
    this.size = size;
    this.metrics = metrics;
    this.preferredColumns = preferredColumns;
    this.shortCapsule = shortCapsule;
    this.attempts = attempts;
    this.fits = fits;
  }

  clone(): MangaAiTypesetterLayout {
    return new MangaAiTypesetterLayout(this.style, this.rows, this.columns, this.requestedSize, this.size,
      this.metrics, this.preferredColumns, this.shortCapsule, this.attempts, this.fits);
  }
}

/** 横排一行的落笔位置（x 为左端，y 为基线）。 */
export class MangaAiTypesetterRowPlacement {
  readonly text: string;
  readonly x: number;
  readonly y: number;

  constructor(text: string, x: number, y: number) {
    this.text = text;
    this.x = x;
    this.y = y;
  }
}

/** 竖排一个字形（drawMangaVerticalGlyph 的入参是中心点，不是基线）。 */
export class MangaAiTypesetterGlyphPlacement {
  readonly value: string;
  readonly centerX: number;
  readonly centerY: number;

  constructor(value: string, centerX: number, centerY: number) {
    this.value = value;
    this.centerX = centerX;
    this.centerY = centerY;
  }
}

/** 上游 object MangaAiTypesetter。 */
export class MangaAiTypesetter {
  /** 上游描边比例 size * .06f。 */
  private static readonly STROKE_RATIO = 0.06;
  /** 上游竖排行高下限 size * 1.05f。 */
  private static readonly VERTICAL_ROW_FLOOR = 1.05;
  /** 上游逐步收缩上限次数（attempts++ < 16）。 */
  private static readonly MAX_SHRINK_ATTEMPTS = 16;
  /** 上游收缩步长 size * .9f 与比值补偿 .99f。 */
  private static readonly SHRINK_STEP = 0.9;
  private static readonly RATIO_MARGIN = 0.99;
  private static readonly MIN_SIZE = 0.5;

  /** 上游 area.height() >= area.width() * 2f。 */
  static narrow(area: MangaShapeRect): boolean {
    return area.height >= area.width * 2;
  }

  /** 上游 MangaTextTypesetter.vertical(region.translation, true)（译文是否 CJK 竖排文字）。 */
  static cjk(translation: string): boolean {
    return mangaTextVertical(translation, true);
  }

  /** 上游 region.translation.codePoints().noneMatch { Character.isLetterOrDigit(it) }。 */
  static punctuationOnly(translation: string): boolean {
    return !mangaHasLetterOrDigit(translation);
  }

  /**
   * 上游 sourceVertical：高气泡本身不是源方向证据——要求独立识别出的竖排源与它自己的瘦长文字框
   * 同时成立（region.vertical && narrow && source.height >= source.width * 2 && (cjk || punctuationOnly)）。
   */
  static sourceVertical(region: MangaTranslatedRegion, area: MangaShapeRect, source: MangaShapeRect,
    cjk: boolean, punctuationOnly: boolean): boolean {
    return region.vertical && MangaAiTypesetter.narrow(area) &&
      source.height >= source.width * 2 && (cjk || punctuationOnly);
  }

  /** 上游 checkNotNull(region.typesetting)。 */
  static authoredStyle(region: MangaTranslatedRegion): MangaAiTypesetting {
    const style = region.typesetting;
    if (style === null) {
      throw new Error('MangaAiTypesetter requires region.typesetting');
    }
    return style;
  }

  /**
   * 上游 if (sourceVertical && !authoredStyle.vertical) authoredStyle.copy(vertical = true) else authoredStyle。
   * 本端 MangaAiTypesetting.copy(lines) 只换行，故整体重建实例（其余字段逐字保留）。
   */
  static styleOf(region: MangaTranslatedRegion, area: MangaShapeRect, source: MangaShapeRect): MangaAiTypesetting {
    const authored = MangaAiTypesetter.authoredStyle(region);
    const cjk = MangaAiTypesetter.cjk(region.translation);
    const punctuationOnly = MangaAiTypesetter.punctuationOnly(region.translation);
    const sourceVertical = MangaAiTypesetter.sourceVertical(region, area, source, cjk, punctuationOnly);
    if (sourceVertical && !authored.vertical) {
      return mangaCopyVertical(authored, true);
    }
    return authored;
  }

  /** 上游 style.lines.map { it.trim() }。 */
  static stripRows(style: MangaAiTypesetting): string[] {
    return style.lines.map((line: string) => mangaKotlinTrim(line));
  }

  /** 上游 rows.joinToString("").filterNot { it.isWhitespace() }。 */
  static compact(rows: string[]): string {
    let joined = '';
    for (const row of rows) {
      joined += row;
    }
    let result = '';
    let index = 0;
    while (index < joined.length) {
      const code = joined.codePointAt(index);
      const point = code === undefined ? 0 : code;
      if (!mangaIsWhitespace(point)) {
        result += String.fromCodePoint(point);
      }
      index += point > 0xffff ? 2 : 1;
    }
    return result;
  }

  /** 上游 shortCapsule：竖排、瘦高、CJK 或纯标点、总字形 1..5、且文本未被改写。 */
  static shortCapsule(style: MangaAiTypesetting, area: MangaShapeRect, translation: string, cjk: boolean,
    punctuationOnly: boolean, compactGlyphs: string[], compact: string): boolean {
    return style.vertical && MangaAiTypesetter.narrow(area) && (cjk || punctuationOnly) &&
      compactGlyphs.length >= 1 && compactGlyphs.length <= 5 &&
      mangaAiLinesPreserveText([compact], translation);
  }

  /**
   * 上游 var columns = if (shortCapsule) listOf(compactGlyphs)
   *   else if (style.vertical) rows.map(::mangaVerticalGlyphs) else emptyList()。
   */
  static baseColumns(style: MangaAiTypesetting, shortCapsule: boolean, rows: string[],
    compactGlyphs: string[]): string[][] {
    if (shortCapsule) {
      return [compactGlyphs];
    }
    if (style.vertical) {
      return rows.map((row: string) => mangaVerticalGlyphs(row));
    }
    return [];
  }

  /** 上游 maxOf(1f, size * .06f)。 */
  static strokeWidth(size: number): number {
    return Math.max(1, size * MangaAiTypesetter.STROKE_RATIO);
  }

  /** 上游 draw() 内 fun metrics(size)：一次度量同时用于空间检查与落笔。 */
  static metricsOf(measurer: MangaAiTextMeasurer, style: MangaAiTypesetting, columns: string[][],
    rows: string[], size: number): MangaAiTypesetterMetrics {
    const stroke = MangaAiTypesetter.strokeWidth(size);
    let pieces: string[] = rows;
    if (style.vertical) {
      pieces = [];
      for (const column of columns) {
        for (const glyph of column) {
          pieces.push(glyph);
        }
      }
    }
    let width = 0;
    let height = 0;
    for (const piece of pieces) {
      const display = style.vertical ? mangaVerticalDisplay(piece) : piece;
      const ink = measurer.textBounds(display, size);
      const advance = Math.max(measurer.measureText(display, size), ink.width);
      const rotated = style.vertical && mangaVerticalRotates(piece);
      width = Math.max(width, rotated ? ink.height : advance);
      height = Math.max(height, rotated ? advance : ink.height);
    }
    const rowFloor = size * (style.vertical ? MangaAiTypesetter.VERTICAL_ROW_FLOOR : style.lineSpacing);
    const row = Math.max(height + stroke * 2, rowFloor);
    const columnFloor = size * style.lineSpacing;
    const column = Math.max(width + stroke * 2, columnFloor);
    if (style.vertical) {
      let tallest = 0;
      for (const glyphs of columns) {
        tallest = Math.max(tallest, glyphs.length);
      }
      return new MangaAiTypesetterMetrics(column * columns.length, row * tallest, row, column);
    }
    return new MangaAiTypesetterMetrics(width + stroke * 2, row * rows.length, row, width + stroke * 2);
  }

  /** 上游 (style.fontSize * bitmap.height / 1000 * scale).coerceAtLeast(.5f)。 */
  static requestedSize(style: MangaAiTypesetting, bitmapHeight: number, scale: number): number {
    return Math.max(style.fontSize * bitmapHeight / 1000 * scale, MangaAiTypesetter.MIN_SIZE);
  }

  /** 上游 if (shortCapsule) 1 else mangaSourceColumnCount(region)。 */
  static preferredColumns(region: MangaTranslatedRegion, shortCapsule: boolean): number | null {
    return shortCapsule ? 1 : mangaSourceColumnCount(region);
  }

  /** android.graphics.Rect.exactCenterX()。 */
  static areaCenterX(area: MangaShapeRect): number {
    return (area.left + area.right) / 2;
  }

  /** android.graphics.Rect.exactCenterY()。 */
  static areaCenterY(area: MangaShapeRect): number {
    return (area.top + area.bottom) / 2;
  }

  /** 上游 fun top(height)：verticalAlign 决定整块顶端。 */
  static topOf(style: MangaAiTypesetting, area: MangaShapeRect, height: number): number {
    if (style.verticalAlign === MangaTextVerticalAlign.TOP) {
      return area.top;
    }
    if (style.verticalAlign === MangaTextVerticalAlign.CENTER) {
      return area.top + (area.height - height) / 2;
    }
    return area.bottom - height;
  }

  /** 上游 fun left(width)：align 决定整块左端。 */
  static leftOf(style: MangaAiTypesetting, area: MangaShapeRect, width: number): number {
    if (style.align === MangaTextAlign.LEFT) {
      return area.left;
    }
    if (style.align === MangaTextAlign.CENTER) {
      return area.left + (area.width - width) / 2;
    }
    return area.right - width;
  }

  /**
   * 纯计算主体：上游 draw() 中「从 checkNotNull(typesetting) 到 NO_FIT 判定」的全部步骤。
   * 只需字体度量、区域矩形与位图尺寸（尺寸只用于归一化字号，不读位图内容）。
   */
  static layoutOf(region: MangaTranslatedRegion, measurer: MangaAiTextMeasurer, bitmapWidth: number,
    bitmapHeight: number, scale: number): MangaAiTypesetterLayout {
    const authored = MangaAiTypesetter.authoredStyle(region);
    const area = mangaTextBoxLayoutPixels(region.layoutBox, bitmapWidth, bitmapHeight);
    const source = mangaTextBoxLayoutPixels(region.textBox, bitmapWidth, bitmapHeight);
    const cjk = MangaAiTypesetter.cjk(region.translation);
    const punctuationOnly = MangaAiTypesetter.punctuationOnly(region.translation);
    const sourceVertical = MangaAiTypesetter.sourceVertical(region, area, source, cjk, punctuationOnly);
    let style = authored;
    if (sourceVertical && !authored.vertical) {
      style = mangaCopyVertical(authored, true);
    }
    const rows = MangaAiTypesetter.stripRows(style);
    let joinedRows = '';
    for (const row of rows) {
      joinedRows += row;
    }
    const joinedWithNewlines = rows.join('\n');
    const compact = MangaAiTypesetter.compact(rows);
    const compactGlyphs = mangaVerticalGlyphs(compact);
    const shortCapsule = MangaAiTypesetter.shortCapsule(style, area, region.translation, cjk, punctuationOnly,
      compactGlyphs, compact);
    let columns = MangaAiTypesetter.baseColumns(style, shortCapsule, rows, compactGlyphs);
    const requested = MangaAiTypesetter.requestedSize(style, bitmapHeight, scale);
    const preferred = MangaAiTypesetter.preferredColumns(region, shortCapsule);
    const measurerInLayout = new MangaShapeTextMeasurerOf(
      (text: string, px: number) => measurer.measureText(text, px));
    if (style.vertical && preferred !== null && preferred !== columns.length &&
      mangaTextVertical(region.translation, true)) {
      const maximum = Math.max(1, Math.min(Math.trunc(requested), area.width, area.height));
      const fitted = MangaShapeTextLayout.layoutWithOptions(area.width, area.height, null, region.translation,
        MangaShapeTextLayoutOrientation.VERTICAL_RIGHT_TO_LEFT, 1, maximum, measurerInLayout, false, preferred);
      const candidate = mangaRunTexts(fitted);
      if (fitted.accepted && candidate.length === preferred &&
        mangaAiLinesPreserveText(candidate, region.translation)) {
        columns = candidate.map((text: string) => mangaVerticalGlyphs(text));
      }
    }
    let size = requested;
    let measured = MangaAiTypesetter.metricsOf(measurer, style, columns, rows, size);
    // Metadata must not disable this final check: vision models return one character per lines entry
    // as though these were horizontal rows. Only the derived drawing columns change.
    const projectedFit = Math.min(1, Math.min(area.width / Math.max(measured.width, 1),
      area.height / Math.max(measured.height, 1)));
    const preservesWideSource = preferred !== null && preferred === columns.length &&
      area.width > area.height * 1.25 && measured.width <= area.width;
    let totalGlyphs = 0;
    let maxColumnGlyphs = 0;
    for (const glyphs of columns) {
      totalGlyphs += glyphs.length;
      maxColumnGlyphs = Math.max(maxColumnGlyphs, glyphs.length);
    }
    if (!preservesWideSource && style.vertical && columns.length > 1 && totalGlyphs >= 6 &&
      measured.height * projectedFit < area.height * 0.55 && measured.width > measured.height * 1.15 &&
      (measured.width > area.width || maxColumnGlyphs <= 3) && mangaTextVertical(joinedRows, true)) {
      const font = Math.max(1, Math.min(Math.trunc(requested), area.width, area.height));
      const base = preferred === null ? 2 : preferred;
      const wanted = Math.min(Math.max(base, 1), 2);
      const fitted: MangaShapeTextLayoutResult = MangaShapeTextLayout.layoutWithOptions(area.width, area.height,
        null, joinedWithNewlines, MangaShapeTextLayoutOrientation.VERTICAL_RIGHT_TO_LEFT, 1, font,
        measurerInLayout, false, wanted);
      const candidate = mangaRunTexts(fitted);
      if (fitted.accepted && candidate.length < columns.length &&
        mangaAiLinesPreserveText(candidate, region.translation)) {
        columns = candidate.map((text: string) => mangaVerticalGlyphs(text));
        measured = MangaAiTypesetter.metricsOf(measurer, style, columns, rows, size);
      }
    }
    const ratio = Math.min(1, Math.min(area.width / Math.max(measured.width, 1),
      area.height / Math.max(measured.height, 1)));
    if (ratio < 1) {
      size = Math.max(size * ratio * MangaAiTypesetter.RATIO_MARGIN, MangaAiTypesetter.MIN_SIZE);
      measured = MangaAiTypesetter.metricsOf(measurer, style, columns, rows, size);
    }
    let attempts = 0;
    while ((measured.width > area.width || measured.height > area.height) &&
      size > MangaAiTypesetter.MIN_SIZE && attempts < MangaAiTypesetter.MAX_SHRINK_ATTEMPTS) {
      attempts++;
      size = Math.max(size * MangaAiTypesetter.SHRINK_STEP, MangaAiTypesetter.MIN_SIZE);
      measured = MangaAiTypesetter.metricsOf(measurer, style, columns, rows, size);
    }
    const fits = !(measured.width > area.width || measured.height > area.height);
    return new MangaAiTypesetterLayout(style, rows, columns, requested, size, measured, preferred, shortCapsule,
      attempts, fits);
  }

  /** 上游横排落笔：align 定 x（用墨迹 left/right 抵消），verticalAlign 定整块顶端，基线再减墨迹中心。 */
  static rowPlacements(measurer: MangaAiTextMeasurer, layout: MangaAiTypesetterLayout,
    area: MangaShapeRect): MangaAiTypesetterRowPlacement[] {
    const style = layout.style;
    const stroke = MangaAiTypesetter.strokeWidth(layout.size);
    const top = MangaAiTypesetter.topOf(style, area, layout.metrics.height);
    const placements: MangaAiTypesetterRowPlacement[] = [];
    for (let index = 0; index < layout.rows.length; index++) {
      const text = layout.rows[index];
      const ink = measurer.textBounds(text, layout.size);
      let x = 0;
      if (style.align === MangaTextAlign.LEFT) {
        x = area.left + stroke - ink.left;
      } else if (style.align === MangaTextAlign.CENTER) {
        x = MangaAiTypesetter.areaCenterX(area) - ink.exactCenterX;
      } else {
        x = area.right - stroke - ink.right;
      }
      const y = top + (index + 0.5) * layout.metrics.row - ink.exactCenterY;
      placements.push(new MangaAiTypesetterRowPlacement(text, x, y));
    }
    return placements;
  }

  /** 上游竖排落笔：列从右往左，中心点逐字形下移一格。 */
  static glyphPlacements(layout: MangaAiTypesetterLayout, area: MangaShapeRect): MangaAiTypesetterGlyphPlacement[] {
    const style = layout.style;
    const left = MangaAiTypesetter.leftOf(style, area, layout.metrics.width);
    const placements: MangaAiTypesetterGlyphPlacement[] = [];
    for (let column = 0; column < layout.columns.length; column++) {
      const glyphs = layout.columns[column];
      const centerX = left + (layout.columns.length - column - 0.5) * layout.metrics.column;
      const start = MangaAiTypesetter.topOf(style, area, glyphs.length * layout.metrics.row);
      for (let index = 0; index < glyphs.length; index++) {
        const centerY = start + (index + 0.5) * layout.metrics.row;
        placements.push(new MangaAiTypesetterGlyphPlacement(glyphs[index], centerX, centerY));
      }
    }
    return placements;
  }

  /** 上游 ((background ushr 16 and 255) + (background ushr 8 and 255) + (background and 255)) >= 384。 */
  static isLight(background: number): boolean {
    const red = (background >>> 16) & 0xff;
    const green = (background >>> 8) & 0xff;
    const blue = background & 0xff;
    return red + green + blue >= 384;
  }

  /** 上游 if (light) Color.rgb(24, 24, 24) else Color.rgb(245, 245, 245)。 */
  static automaticColor(light: boolean): number {
    return light ? mangaRgb(24, 24, 24) : mangaRgb(245, 245, 245);
  }

  /**
   * 上游 style.color?.let(Color::parseColor)?.takeIf { mangaInkContrast(it, background, 48) } ?: automaticColor：
   * 作者色对比度不足时退回自动色（不可见译文是回归，不是作者意图）。
   */
  static foregroundColor(style: MangaAiTypesetting, background: number): number {
    const light = MangaAiTypesetter.isLight(background);
    const automatic = MangaAiTypesetter.automaticColor(light);
    const authored = style.color;
    if (authored === null) {
      return automatic;
    }
    const parsed = mangaParseColor(authored);
    return mangaInkContrast(parsed, background, 48) ? parsed : automatic;
  }

  /**
   * 上游 draw(bitmap, region, scale, patch, protectedRects)：像素动作只剩「背景取样 -> 可选擦除 -> 落字」。
   * 排版求解/字号收缩/行列派生全部复用 layoutOf，落笔点复用 rowPlacements / glyphPlacements（纯算段未改）。
   * 像素通道：画布/裁剪/两遍绘制/竖排逐字 -> MangaTextCanvas；背景取样与擦除 -> MangaPageComposer（产品侧）。
   */
  static draw(bitmap: image.PixelMap, region: MangaTranslatedRegion, scale: number, patch: boolean,
    protectedRects: MangaShapeRect[]): void {
    // 画布即「同一 PixelMap 的绘制目标」，尺寸从它取（等价上游 bitmap.width / bitmap.height）。
    const canvas: MangaTextCanvas = MangaTextCanvas.createFromPixelMap(bitmap);
    const width: number = canvas.getWidth();
    const height: number = canvas.getHeight();
    // 上游 fun metrics(size) 的度量注入：同一次度量既判空间又落笔（字号、行高、列宽同源）。
    const measurer: MangaAiTextMeasurer = new MangaAiDrawingMeasurer();
    const layout: MangaAiTypesetterLayout = MangaAiTypesetter.layoutOf(region, measurer, width, height, scale);
    const area: MangaShapeRect = mangaTextBoxLayoutPixels(region.layoutBox, width, height);
    if (!layout.fits) {
      throw new MangaTextLayoutException(MangaShapeTextLayoutReason.NO_FIT);
    }
    // 上游 background(bitmap, region.textBox.pixels(bitmap.width, bitmap.height), samplePadding = 1)：
    // 默认 samplePadding 是 3，本调用点必须显式传 1。
    const background: number = MangaPageComposer.background(bitmap,
      mangaTextBoxPixels(region.textBox, width, height), 1);
    if (patch) {
      MangaPageComposer.erase(bitmap, new MangaTranslationPlan([region]), true, protectedRects);
    }
    const light: boolean = MangaAiTypesetter.isLight(background);
    const foreground: number = MangaAiTypesetter.foregroundColor(layout.style, background);
    const size: number = layout.size;
    const font: MangaTextFontSpec = mangaTextFontSpecOf('sans-serif', size,
      mangaTextStrokeWidth(size, MangaAiTypesetter.STROKE_RATIO), MangaTextJoinStyle.ROUND, true);
    // 上游 glyph() 的两遍颜色：描边 light ? WHITE : BLACK，填充 foreground。
    const style: MangaTextDrawStyle = mangaTextDrawStyleOf(foreground,
      light ? mangaColorRgb(255, 255, 255) : mangaColorRgb(0, 0, 0));
    const areaRect: MangaTextRect = mangaTextRectOf(area.left, area.top, area.right, area.bottom);
    if (!layout.style.vertical) {
      const rows: MangaAiTypesetterRowPlacement[] = MangaAiTypesetter.rowPlacements(measurer, layout, area);
      for (const row of rows) {
        canvas.drawText(font, [new MangaTextRowPlacement(row.text, row.x, row.y)], style, areaRect);
      }
    } else {
      const placements: MangaAiTypesetterGlyphPlacement[] = MangaAiTypesetter.glyphPlacements(layout, area);
      const glyphs: MangaTextVerticalGlyphPlacement[] = [];
      for (const glyph of placements) {
        glyphs.push(new MangaTextVerticalGlyphPlacement(glyph.value, glyph.centerX, glyph.centerY));
      }
      canvas.drawTextVertical(font, glyphs, style, areaRect);
    }
  }
}

/** 上游 authoredStyle.copy(vertical = true)：本端 copy(lines) 只换行，故整实例重建。 */
function mangaCopyVertical(style: MangaAiTypesetting, vertical: boolean): MangaAiTypesetting {
  return new MangaAiTypesetting(style.fontSize, style.lines, vertical, style.align, style.verticalAlign,
    style.lineSpacing, style.bold, style.color);
}

/** 上游 fitted.runs.map { it.text }。 */
function mangaRunTexts(result: MangaShapeTextLayoutResult): string[] {
  return result.runs.map((run: MangaShapeTextLayoutRun) => run.text);
}

/** 上游 Color.rgb(red, green, blue)：颜色掩码保留 alpha 只换 RGB。 */
function mangaRgb(red: number, green: number, blue: number): number {
  return MANGA_ALPHA_MASK | (red << 16) | (green << 8) | blue;
}

/** TODO(symbol: Color.parseColor) Android 口径：#RGB / #ARGB / #RRGGBB / #AARRGGBB。 */
function mangaParseColor(value: string): number {
  const text = value.trim();
  if (text.length === 0 || text.charAt(0) !== '#') {
    throw new Error('Unknown color: ' + value);
  }
  const digits = text.substring(1);
  if (digits.length !== 3 && digits.length !== 4 && digits.length !== 6 && digits.length !== 8) {
    throw new Error('Unknown color: ' + value);
  }
  for (let index = 0; index < digits.length; index++) {
    if (!mangaIsHexDigit(digits.charCodeAt(index))) {
      throw new Error('Unknown color: ' + value);
    }
  }
  if (digits.length === 3 || digits.length === 4) {
    const alpha = digits.length === 4 ? parseInt(digits.charAt(0), 16) * 17 : 0xff;
    const red = parseInt(digits.charAt(digits.length - 3), 16) * 17;
    const green = parseInt(digits.charAt(digits.length - 2), 16) * 17;
    const blue = parseInt(digits.charAt(digits.length - 1), 16) * 17;
    return (alpha << 24) | (red << 16) | (green << 8) | blue;
  }
  const alpha = digits.length === 8 ? parseInt(digits.substring(0, 2), 16) : 0xff;
  const red = parseInt(digits.substring(digits.length - 6, digits.length - 4), 16);
  const green = parseInt(digits.substring(digits.length - 4, digits.length - 2), 16);
  const blue = parseInt(digits.substring(digits.length - 2), 16);
  return (alpha << 24) | (red << 16) | (green << 8) | blue;
}

function mangaIsHexDigit(code: number): boolean {
  return (code >= 0x30 && code <= 0x39) || (code >= 0x41 && code <= 0x46) || (code >= 0x61 && code <= 0x66);
}

/**
 * TODO(symbol: mangaInkContrast) 上游 MangaLetteringGeometry.kt:13 的 1:1 内联副本：
 * 单通道最大差 >= 阈值（不是三通道平均差，也不是亮度差）。
 */
function mangaInkContrast(color: number, background: number, threshold: number): boolean {
  const red = Math.abs(((color >>> 16) & 0xff) - ((background >>> 16) & 0xff));
  const green = Math.abs(((color >>> 8) & 0xff) - ((background >>> 8) & 0xff));
  const blue = Math.abs((color & 0xff) - (background & 0xff));
  return Math.max(red, Math.max(green, blue)) >= threshold;
}

/** 上游 Character.isLetterOrDigit（有界替身，见文件头 TODO）。 */
function mangaIsLetterOrDigit(point: number): boolean {
  return mangaIsLetter(point) || (point >= 0x30 && point <= 0x39) || (point >= 0xff10 && point <= 0xff19);
}

function mangaHasLetterOrDigit(text: string): boolean {
  let index = 0;
  while (index < text.length) {
    const code = text.codePointAt(index);
    const point = code === undefined ? 0 : code;
    if (mangaIsLetterOrDigit(point)) {
      return true;
    }
    index += point > 0xffff ? 2 : 1;
  }
  return false;
}

/** TODO(symbol: Character.isLetter) 码位区段的有界替身（可证/失效范围见文件头）。 */
function mangaIsLetter(point: number): boolean {
  if ((point >= 0x41 && point <= 0x5a) || (point >= 0x61 && point <= 0x7a)) {
    return true;
  }
  if (point === 0xaa || point === 0xb5 || point === 0xba) {
    return true;
  }
  if ((point >= 0xc0 && point <= 0xd6) || (point >= 0xd8 && point <= 0xf6) ||
    (point >= 0xf8 && point <= 0x2ff)) {
    return true;
  }
  if ((point >= 0x370 && point <= 0x3ff) || (point >= 0x400 && point <= 0x52f)) {
    return true;
  }
  if (point >= 0x1f00 && point <= 0x1fff) {
    return true;
  }
  if (mangaScriptIsCjk(point)) {
    return true;
  }
  return (point >= 0xff21 && point <= 0xff3a) || (point >= 0xff41 && point <= 0xff5a);
}

/** TODO(symbol: Character.UnicodeScript HAN|HIRAGANA|KATAKANA|HANGUL) 码位区段的有界替身。 */
function mangaScriptIsCjk(point: number): boolean {
  if ((point >= 0x3400 && point <= 0x4dbf) || (point >= 0x4e00 && point <= 0x9fff) ||
    (point >= 0xf900 && point <= 0xfaff) || (point >= 0x20000 && point <= 0x2fa1f)) {
    return true;
  }
  if (point >= 0x3040 && point <= 0x309f) {
    return true;
  }
  if ((point >= 0x30a0 && point <= 0x30ff) || (point >= 0x31f0 && point <= 0x31ff) ||
    (point >= 0xff66 && point <= 0xff9d)) {
    return true;
  }
  return (point >= 0x1100 && point <= 0x11ff) || (point >= 0x3130 && point <= 0x318f) ||
    (point >= 0xa960 && point <= 0xa97f) || (point >= 0xac00 && point <= 0xd7a3) ||
    (point >= 0xd7b0 && point <= 0xd7ff);
}

/** TODO(symbol: Kotlin Char.isWhitespace) Java 口径（排除 U+00A0 / U+2007 / U+202F 三个非断空格）。 */
function mangaIsWhitespace(point: number): boolean {
  if (point === 0x20 || (point >= 0x09 && point <= 0x0d) || (point >= 0x1c && point <= 0x1f)) {
    return true;
  }
  if (point === 0x1680 || (point >= 0x2000 && point <= 0x2006) || (point >= 0x2008 && point <= 0x200a)) {
    return true;
  }
  return point === 0x2028 || point === 0x2029 || point === 0x205f || point === 0x3000;
}

/** 上游 it.trim()（Kotlin 口径，不用 JS trim）。 */
function mangaKotlinTrim(text: string): string {
  let start = 0;
  let end = text.length;
  while (start < end) {
    const code = text.codePointAt(start);
    const point = code === undefined ? 0 : code;
    if (!mangaIsWhitespace(point)) {
      break;
    }
    start += point > 0xffff ? 2 : 1;
  }
  while (end > start) {
    const previous = text.codePointAt(end - 1);
    let point = previous === undefined ? 0 : previous;
    let step = 1;
    if (point >= 0xdc00 && point <= 0xdfff && end - 2 >= start) {
      const high = text.codePointAt(end - 2);
      const highPoint = high === undefined ? 0 : high;
      if (highPoint >= 0xd800 && highPoint <= 0xdbff) {
        point = 0x10000 + ((highPoint - 0xd800) << 10) + (point - 0xdc00);
        step = 2;
      }
    }
    if (!mangaIsWhitespace(point)) {
      break;
    }
    end -= step;
  }
  return text.substring(start, end);
}

/**
 * TODO(symbol: mangaVerticalGlyphs) 上游 MangaVerticalGlyphs.kt:10 的 1:1 内联副本：
 * 按字素簇切分，三个连续句点（. 或 ．）合成一格。
 */
export function mangaVerticalGlyphs(text: string): string[] {
  const clusters = mangaGraphemeClusters(text);
  const result: string[] = [];
  let index = 0;
  while (index < clusters.length) {
    const value = clusters[index];
    if ((value === '.' || value === '\uff0e') && index + 2 < clusters.length &&
      clusters[index + 1] === value && clusters[index + 2] === value) {
      result.push(value + value + value);
      index += 3;
    } else {
      result.push(value);
      index++;
    }
  }
  return result;
}

/** TODO(symbol: mangaVerticalDisplay) 上游 MangaVerticalGlyphs.kt:32：三个句点显示成省略号。 */
function mangaVerticalDisplay(value: string): string {
  if (value === '...' || value === '\uff0e\uff0e\uff0e') {
    return '\u2026';
  }
  return value;
}

/** 上游 MangaVerticalGlyphs.kt:38 的 rotatedPunctuation（必须旋转 90° 的横排标点与括号）。 */
const MANGA_ROTATED_PUNCTUATION: string[] = [
  '\u2026', '\u22ef', '\u2025', '\u2014', '\u2015', '\u2013', '\u30fc',
  '\uff08', '\uff09', '(', ')', '\u300c', '\u300d', '\u300e', '\u300f',
  '\u3010', '\u3011', '\u3008', '\u3009', '\u300a', '\u300b',
  '\uff3b', '\uff3d', '\uff5b', '\uff5d',
];

/** TODO(symbol: mangaVerticalRotates) 上游 MangaVerticalGlyphs.kt:41。 */
function mangaVerticalRotates(value: string): boolean {
  return MANGA_ROTATED_PUNCTUATION.indexOf(mangaVerticalDisplay(value)) >= 0;
}

/**
 * TODO(symbol: BreakIterator.getCharacterInstance) UAX#29 扩展字素簇的有界替身：
 * 代理对、组合符号、变体选择符、ZWJ 序列、区域指示符对、CRLF。失效范围见文件头。
 */
function mangaGraphemeClusters(text: string): string[] {
  const clusters: string[] = [];
  let index = 0;
  while (index < text.length) {
    const start = index;
    const firstCode = text.codePointAt(index);
    const first = firstCode === undefined ? 0 : firstCode;
    index += first > 0xffff ? 2 : 1;
    if (first === 0x0d && index < text.length && text.charCodeAt(index) === 0x0a) {
      index++;
      clusters.push(text.substring(start, index));
      continue;
    }
    let regionalIndicators = mangaIsRegionalIndicator(first) ? 1 : 0;
    while (index < text.length) {
      const code = text.codePointAt(index);
      const point = code === undefined ? 0 : code;
      if (point === 0x200d) {
        index += 1;
        if (index < text.length) {
          const joinedCode = text.codePointAt(index);
          const joined = joinedCode === undefined ? 0 : joinedCode;
          index += joined > 0xffff ? 2 : 1;
        }
        continue;
      }
      if (mangaIsGraphemeExtend(point)) {
        index += point > 0xffff ? 2 : 1;
        continue;
      }
      if (mangaIsRegionalIndicator(point) && regionalIndicators % 2 === 1) {
        regionalIndicators++;
        index += 2;
        continue;
      }
      break;
    }
    clusters.push(text.substring(start, index));
  }
  return clusters;
}

function mangaIsRegionalIndicator(point: number): boolean {
  return point >= 0x1f1e6 && point <= 0x1f1ff;
}

/** 组合符号（Mn/Mc/Me 的有界区段）+ 变体选择符 + 肤色修饰符。 */
function mangaIsGraphemeExtend(point: number): boolean {
  if ((point >= 0x0300 && point <= 0x036f) || (point >= 0x0483 && point <= 0x0489) ||
    (point >= 0x0591 && point <= 0x05bd) || (point >= 0x0610 && point <= 0x061a) ||
    (point >= 0x064b && point <= 0x065f) || (point >= 0x0e31 && point <= 0x0e3a) ||
    (point >= 0x0e47 && point <= 0x0e4e) || (point >= 0x1ab0 && point <= 0x1aff) ||
    (point >= 0x1dc0 && point <= 0x1dff) || (point >= 0x20d0 && point <= 0x20ff) ||
    (point >= 0xfe20 && point <= 0xfe2f) || (point >= 0x3099 && point <= 0x309a)) {
    return true;
  }
  if (point >= 0xfe00 && point <= 0xfe0f) {
    return true;
  }
  if (point >= 0x1f3fb && point <= 0x1f3ff) {
    return true;
  }
  return point >= 0xe0100 && point <= 0xe01ef;
}
