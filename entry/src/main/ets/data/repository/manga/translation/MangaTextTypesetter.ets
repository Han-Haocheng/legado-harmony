/**
 * MangaTextTypesetter —— 上游 data/repository/manga/translation/MangaTextTypesetter.kt（166 行）逐项复刻。
 * 判据：**同一次度量**既用来判「装不装得下」又用来画最终字，所以量字号、断列、墨迹中心三处口径必须同一份。
 *
 * 三层判类（docs/arkts-three-layer-spec.md §2 Q1：能脱离 UI 独立算 → 数据面 1:1 + oracle）：
 *  | 上游成员                      | 判类                                        | 本文件状态                        |
 *  | MangaTextLayout（字段 + draw） | 值对象真实现 / draw 是像素绘制              | 字段与构造真实现；draw 竖排分支已接画字层，横排分支待 StaticLayout 段落绘制 |
 *  | MangaTextTypesetter.typeface  | 平台字体资源（C 类替身）                    | 字体族名 'sans-serif'（不新造字体） |
 *  | closing / opening             | 常量（禁则字符集）                          | 真实现（private static readonly）  |
 *  | inkRatio                      | 纯计算（度量注入）                          | 真实现                            |
 *  | vertical                      | 纯计算                                      | 真实现，导出 mangaTextVertical     |
 *  | fit                           | 纯计算（16 次二分，粒度 0.25px）            | 真实现                            |
 *  | atSize                        | 纯计算（度量注入；水平分支吃 StaticLayout 结果）| 真实现                        |
 *  | graphemes                      | 纯计算（UAX#29 有界替身）                   | 真实现，导出 mangaTextGraphemes    |
 *
 * 形态差异（本仓既有惯例，见同目录 MangaAiTypesetter.ets / MangaShapeTextLayout.ets）：
 *  - object MangaTextTypesetter -> export class + static 成员（上游 private 成员仍为 private static）。
 *  - android TextPaint / Typeface / StaticLayout / Canvas 无 ArkTS 等价物，抽成两个接缝：
 *    ① MangaTextPaint（paint 取值投影）+ MangaTextMeasurer（getTextBounds / measureText / StaticLayout）；
 *    ② MangaTextHorizontalLayout（StaticLayout 的可观测结果：height / lineWidths）。
 *    接缝是**平台绑定点**，不是替身实现：换行策略 / 断词 / includePad 由将来的 ImageKit 文本引擎提供，
 *    本文件只保证「拿到结果后的判据」与上游逐项一致。
 *  - android.graphics.Rect -> MangaShapeRect（MangaShapeGeometry.ets；width()/height() -> width/height 取值器）。
 *  - List<List<String>> -> string[][]；Float/Int -> number；require(...) -> throw new Error（消息与上游逐字一致）。
 *
 * TODO(symbol: MangaTextTypesetter.vertical) **本文件已是 owner**：导出 mangaTextVertical。
 *   同目录 MangaAiTypesetter.ets 内联的私有副本（该文件 634–657 行，函数体 638–657 行）可改为
 *   `import { mangaTextVertical } from './MangaTextTypesetter';` 并删除副本；本文件不代改（写域见任务书）。
 *
 * 静默数值差异（不报错只算错，审计先看这里）：
 *  1. `ceil(max(2f, strokeWidth / 2 + 1)).toInt()` 是**外扩留边**，只有一层 ceil；漏掉 ceil 会让描边被裁掉半像素。
 *  2. `capacity = (availableHeight / cellHeight).toInt()` 是 Float 除后**向零截断** → Math.trunc（本处两值非负，
 *     与 floor 同值，但口径写 trunc，避免日后把负数情形带偏）。
 *  3. `columns.size * cellWidth > availableWidth` 是 Int * Float 的**大于**判据（不是 >=），
 *     差一列会多排一列，视觉上就是溢出。
 *  4. `closing.contains(paragraph[end])` 是字符串包含（字素簇字符串），不是 Char 包含；多码点字素簇会整段命中。
 *  5. `inkRatio` 的 `if (vertical)` 用的是**入参 vertical**，而 sample 用的是 `vertical(text, true)`；
 *     两个判据不是同一件事，合并会让横排短文本拿到竖排分母。
 *  6. `sample.codePointCount(0, sample.length)` 分母是**码点数**（代理对算 1），`take(128)` 截的是 UTF-16 单元数。
 *  7. `toSet()` 在 Kotlin 是 LinkedHashSet：**按字符（UTF-16 单元）去重且保留首次出现顺序**，
 *     不是按码点、也不是排序后去重。
 */
import { MangaShapeRect } from './MangaShapeGeometry';
import {
  MangaDrawingFontMeasurer, MangaTextCanvas, MangaTextDrawStyle, MangaTextFontSpec, MangaTextJoinStyle,
  MangaTextRect, MangaTextRowPlacement, mangaTextColumnGlyphCenter, mangaTextColumnLeft, mangaTextColumnTop,
  mangaTextDrawStyleOf, mangaTextFontSpecOf, mangaTextRectOf
} from '../../../../domain/reader/MangaTextCanvas';
import {
  mangaColorBlue, mangaColorGreen, mangaColorRed, mangaColorRgb
} from '../../../../domain/reader/MangaPixelBuffer';

/** 上游 android.graphics.Paint.Join（ordinal 与上游一致：MITER / ROUND / BEVEL）。 */
export enum MangaPaintJoin {
  MITER,
  ROUND,
  BEVEL,
}

/** 上游 `paint.strokeJoin`（Paint.Join）→ 画字层的 JoinStyle：两边都是 MITER=0 / ROUND=1 / BEVEL=2。 */
function mangaTextJoinStyleOfPaint(join: MangaPaintJoin): MangaTextJoinStyle {
  if (join === MangaPaintJoin.MITER) {
    return MangaTextJoinStyle.MITER;
  }
  if (join === MangaPaintJoin.ROUND) {
    return MangaTextJoinStyle.ROUND;
  }
  return MangaTextJoinStyle.BEVEL;
}

/** 上游 TextPaint 的取值投影：只承载 paint 的字段，绘制动作仍缺（见 MangaTextLayout.draw 的 TODO）。 */
export class MangaTextPaint {
  readonly typeface: string;
  readonly textSize: number;
  readonly strokeWidth: number;
  readonly strokeJoin: MangaPaintJoin;
  readonly antiAlias: boolean;

  constructor(typeface: string, textSize: number, strokeWidth: number, strokeJoin: MangaPaintJoin,
    antiAlias: boolean) {
    this.typeface = typeface;
    this.textSize = textSize;
    this.strokeWidth = strokeWidth;
    this.strokeJoin = strokeJoin;
    this.antiAlias = antiAlias;
  }
}

/**
 * 上游 StaticLayout 的**可观测结果**投影：本文件只读 height / lineCount / getLineWidth(i) 三样，
 * 绘制动作在 MangaTextLayout.draw 的 TODO 里。构建器（断行策略、includePad）属平台能力，不在此重写。
 */
export class MangaTextHorizontalLayout {
  readonly height: number;
  readonly lineWidths: number[];

  constructor(height: number, lineWidths: number[]) {
    this.height = height;
    this.lineWidths = lineWidths;
  }

  get lineCount(): number {
    return this.lineWidths.length;
  }
}

/**
 * 上游 TextPaint 的度量绑定点：`getTextBounds` / `measureText` / `StaticLayout.Builder` 三处平台能力。
 * 量字号、断列、行宽检查全部经它，于是 fit / atSize / inkRatio 可脱离 Bitmap 计算并对拍。
 */
export interface MangaTextMeasurer {
  /** 上游 `paint.getTextBounds(text, 0, text.length, ink)`：返回墨迹包围盒（整数四边）。 */
  textBounds(text: string, paint: MangaTextPaint): MangaShapeRect;
  /** 上游 `paint.measureText(text)`：前进宽度（Float）。 */
  measureText(text: string, paint: MangaTextPaint): number;
  /** 上游 `StaticLayout.Builder.obtain(...).setAlignment(CENTER).setIncludePad(true)
   *  .setBreakStrategy(BALANCED).setHyphenationFrequency(NONE).build()` 的可观测结果。 */
  staticLayout(text: string, paint: MangaTextPaint, availableWidth: number): MangaTextHorizontalLayout;
}

/** 上游 private class MangaTextLayout：一次度量的产物，既用于判空间也用于绘制。 */
export class MangaTextLayout {
  readonly fontSize: number;
  readonly paint: MangaTextPaint;
  readonly inset: number;
  readonly horizontal: MangaTextHorizontalLayout | null;
  readonly columns: string[][];
  readonly cellWidth: number;
  readonly cellHeight: number;

  constructor(fontSize: number, paint: MangaTextPaint, inset: number,
    horizontal: MangaTextHorizontalLayout | null, columns: string[][],
    cellWidth: number = 0, cellHeight: number = 0) {
    this.fontSize = fontSize;
    this.paint = paint;
    this.inset = inset;
    this.horizontal = horizontal;
    this.columns = columns;
    this.cellWidth = cellWidth;
    this.cellHeight = cellHeight;
  }

  /**
   * 上游 `fun draw(canvas, area: Rect, color: Int)`：每个字形两遍落笔（描边先、填充后，见上游 `outlined`）。
   * 竖排分支已接画字层 `MangaTextCanvas.drawText`（逐字基线 + 面积裁剪 + 两遍绘制都在画字层）；
   * 横排分支仍缺 StaticLayout 的**段落绘制**——本端 `MangaTextHorizontalLayout` 只投影了 height / lineWidths，
   * 没有逐行文本与基线，画字层也明确不提供断行/塑形（MangaTextCanvas 头注 §5「不提供」），故仍抛 TODO，
   * 不写自证替身。纯计算部分（字号、列宽、行高、字素切分、装不装得下）全部由 fit / atSize / graphemes 提供。
   */
  draw(canvas: MangaTextCanvas, area: MangaShapeRect, color: number): void {
    // 上游 `(Color.red + Color.green + Color.blue) / 3 > 128` 是 Int 除法（非负处 trunc == floor）。
    const outline: number =
      Math.trunc((mangaColorRed(color) + mangaColorGreen(color) + mangaColorBlue(color)) / 3) > 128
        ? mangaColorRgb(0, 0, 0) : mangaColorRgb(255, 255, 255);
    const style: MangaTextDrawStyle = mangaTextDrawStyleOf(color, outline);
    const areaRect: MangaTextRect = mangaTextRectOf(area.left, area.top, area.right, area.bottom);
    const font: MangaTextFontSpec = mangaTextFontSpecOf(this.paint.typeface, this.fontSize,
      this.paint.strokeWidth, mangaTextJoinStyleOfPaint(this.paint.strokeJoin), this.paint.antiAlias);
    if (this.horizontal !== null) {
      // 上游 `canvas.translate(...); outlined { horizontal.draw(canvas) }`：StaticLayout.draw 是段落绘制。
      throw new Error('TODO(依赖段落排版): MangaTextLayout.draw 横排分支需要 StaticLayout.draw 的逐行文本与基线，'
        + 'MangaTextCanvas 不提供断行/塑形（头注 §5）');
    }
    if (this.columns.length === 0) {
      // 上游 `columns.maxOf { it.size }` 在空集合上抛 NoSuchElementException（消息与 Kotlin 一致）。
      throw new Error('Collection is empty.');
    }
    let maxColumnSize = 0;
    for (const column of this.columns) {
      maxColumnSize = Math.max(maxColumnSize, column.length);
    }
    const left: number = mangaTextColumnLeft(areaRect, this.columns.length, this.cellWidth);
    const top: number = mangaTextColumnTop(areaRect, maxColumnSize, this.cellHeight);
    // 墨迹中心：上游 `paint.getTextBounds(char, 0, char.length, ink)`（int Rect，exactCenter 取浮点中点）。
    const measurer: MangaDrawingFontMeasurer = new MangaDrawingFontMeasurer();
    for (let column = 0; column < this.columns.length; column++) {
      const glyphs: string[] = this.columns[column];
      for (let row = 0; row < glyphs.length; row++) {
        const value: string = glyphs[row];
        const ink: MangaTextRect = measurer.bounds(value, this.fontSize);
        const center: number[] = mangaTextColumnGlyphCenter(left, top, column, row,
          this.columns.length, this.cellWidth, this.cellHeight);
        const x: number = center[0] - (ink.left + ink.right) / 2;
        const baseline: number = center[1] - (ink.top + ink.bottom) / 2;
        canvas.drawText(font, [new MangaTextRowPlacement(value, x, baseline)], style, areaRect);
      }
    }
  }
}

/** 上游 object MangaTextTypesetter。 */
export class MangaTextTypesetter {
  /** 上游 `Typeface.create("sans-serif", Typeface.NORMAL)`：C 类替身，只保留字体族名。 */
  private static readonly TYPEFACE: string = 'sans-serif';
  /** 上游 `private const val closing`：不能出现在竖排行末的标点。 */
  private static readonly CLOSING: string =
    '、。，．！？!?：:；;)]）］｝〉》」』】〕〗〙〛’”ーぁぃぅぇぉっゃゅょァィゥェォッャュョ';
  /** 上游 `private const val opening`：不能出现在竖排行首的括号。 */
  private static readonly OPENING: string = '([（［｛〈《「『【〔〖〘〚‘“';

  /**
   * 上游 `inkRatio(text, vertical)`：跨字系比较**可见正文字形**的墨迹比，而不是假定同字号看起来一样大。
   * 上游两条分支分别用 width / 高度作分子；分母的 codePointCount 至少为 1，最后除以 100 并夹到 >= 0.1。
   */
  static inkRatio(text: string, vertical: boolean, measurer: MangaTextMeasurer): number {
    const sample = mangaTextVertical(text, true) ? '国' : mangaInkRatioSample(text);
    const paint = new MangaTextPaint(MangaTextTypesetter.TYPEFACE, 100, 0, MangaPaintJoin.MITER, false);
    const bounds = measurer.textBounds(sample, paint);
    const raw = vertical
      ? bounds.width / Math.max(mangaCodePointCount(sample), 1)
      : bounds.height;
    return Math.max(raw / 100, 0.1);
  }

  /**
   * 上游 `fit(text, vertical, width, height, preferredSize)`：先试首选字号，再从
   * `min(8f, preferred)` 到 preferred 做最多 16 次二分，粒度 0.25px。
   */
  static fit(text: string, vertical: boolean, width: number, height: number, preferredSize: number,
    measurer: MangaTextMeasurer): MangaTextLayout {
    if (!(Number.isFinite(preferredSize) && preferredSize > 0)) {
      throw new Error('Invalid preferred text size');
    }
    const preferred = preferredSize;
    const preferredLayout = MangaTextTypesetter.atSize(text, vertical, width, height, preferred, measurer);
    if (preferredLayout !== null) {
      return preferredLayout;
    }
    const minimum = Math.min(8, preferred);
    const minimumLayout = MangaTextTypesetter.atSize(text, vertical, width, height, minimum, measurer);
    if (minimumLayout === null) {
      throw new Error('Translation does not fit its text area');
    }
    let best = minimumLayout;
    let low = minimum;
    let high = preferred;
    for (let probe = 0; probe < 16; probe++) {
      if (high - low <= 0.25) {
        return best;
      }
      const middle = (low + high) / 2;
      const candidate = MangaTextTypesetter.atSize(text, vertical, width, height, middle, measurer);
      if (candidate === null) {
        high = middle;
      } else {
        low = middle;
        best = candidate;
      }
    }
    return best;
  }

  /**
   * 上游 `atSize(text, vertical, width, height, size)`：按给定字号度量一次；装不下返回 null。
   * 留边 inset 由描边宽度推出，水平分支吃 StaticLayout 结果，竖排分支自行按字素簇切列。
   */
  static atSize(text: string, vertical: boolean, width: number, height: number, size: number,
    measurer: MangaTextMeasurer): MangaTextLayout | null {
    const strokeWidth = Math.max(1, size * 0.08);
    const paint = new MangaTextPaint(MangaTextTypesetter.TYPEFACE, size, strokeWidth, MangaPaintJoin.ROUND, true);
    const inset = Math.ceil(Math.max(2, strokeWidth / 2 + 1));
    const availableWidth = width - inset * 2;
    const availableHeight = height - inset * 2;
    if (availableWidth < 1 || availableHeight < 1) {
      return null;
    }
    if (!vertical) {
      const layout = measurer.staticLayout(text, paint, availableWidth);
      if (layout.height > availableHeight) {
        return null;
      }
      for (let line = 0; line < layout.lineWidths.length; line++) {
        if (layout.lineWidths[line] > availableWidth + 0.1) {
          return null;
        }
      }
      return new MangaTextLayout(size, paint, inset, layout, []);
    }
    const paragraphs = mangaVerticalParagraphs(text);
    if (paragraphs.length === 0) {
      return null;
    }
    let cellWidth = size * 1.15;
    let cellHeight = size * 1.2;
    for (let paragraph = 0; paragraph < paragraphs.length; paragraph++) {
      const glyphs = paragraphs[paragraph];
      for (let glyph = 0; glyph < glyphs.length; glyph++) {
        const ink = measurer.textBounds(glyphs[glyph], paint);
        const advance = measurer.measureText(glyphs[glyph], paint);
        cellWidth = Math.max(cellWidth, Math.max(ink.width, advance) + strokeWidth + 2);
        cellHeight = Math.max(cellHeight, ink.height + strokeWidth + 2);
      }
    }
    const capacity = Math.trunc(availableHeight / cellHeight);
    if (capacity < 1) {
      return null;
    }
    const columns: string[][] = [];
    for (let paragraph = 0; paragraph < paragraphs.length; paragraph++) {
      const glyphs = paragraphs[paragraph];
      let start = 0;
      while (start < glyphs.length) {
        let end = Math.min(start + capacity, glyphs.length);
        while (end > start && end < glyphs.length &&
          (MangaTextTypesetter.CLOSING.indexOf(glyphs[end]) >= 0 ||
            MangaTextTypesetter.OPENING.indexOf(glyphs[end - 1]) >= 0)) {
          end--;
        }
        if (end === start) {
          return null;
        }
        columns.push(glyphs.slice(start, end));
        if (columns.length * cellWidth > availableWidth) {
          return null;
        }
        start = end;
      }
    }
    return new MangaTextLayout(size, paint, inset, null, columns, cellWidth, cellHeight);
  }
}

/**
 * 上游 MangaTextTypesetter.vertical(text, sourceVertical)：非源竖排直接 false；
 * 否则要求 cjk 字母数 > 0 且 cjk * 2 >= 字母数（标点 / 数字 / 拉丁文都不计入 cjk）。
 * 导出给同目录 MangaAiTypesetter.ets 改 import（见文件头 TODO）。
 */
export function mangaTextVertical(text: string, sourceVertical: boolean): boolean {
  if (!sourceVertical) {
    return false;
  }
  let letters = 0;
  let cjk = 0;
  let index = 0;
  while (index < text.length) {
    const point = mangaCodePointAt(text, index);
    if (mangaIsLetter(point)) {
      letters++;
      if (mangaScriptIsCjk(point)) {
        cjk++;
      }
    }
    index += mangaCodePointWidth(point);
  }
  return cjk > 0 && cjk * 2 >= letters;
}

/**
 * 上游 private fun graphemes(text)：按 UAX#29 扩展字素簇切分，丢弃空白簇。
 * TODO(symbol: BreakIterator.getCharacterInstance) ArkTS 无 BreakIterator；mangaTextGraphemes 是
 *   代理对 / 组合符号 / 变体选择符 / ZWJ / 区域指示符对 / CRLF 的有界替身，区段表与同目录
 *   MangaAiTypesetter.ets 的 mangaGraphemeClusters、MangaShapeTextLayout.ets 的 mangaTextClusters 同一口径。
 *   失效范围：完整 emoji ZWJ 家族不保证逐簇合并（本文件只排中日文正文，不影响列宽与字号判定）。
 * 上游每个 .kt 各自持有一份私有实现，故本文件保留自己的 owner 版本，并导出为 mangaTextGraphemes
 *   供其它两处日后改 import（本卡片写域不含那两个文件）。
 */
export function mangaTextGraphemes(text: string): string[] {
  const clusters: string[] = [];
  let index = 0;
  while (index < text.length) {
    const start = index;
    const code = mangaCodePointAt(text, index);
    let end = index + mangaCodePointWidth(code);
    // GB3：CR × LF
    if (code === 0x0d && end < text.length && text.charCodeAt(end) === 0x0a) {
      end += 1;
    }
    end = mangaTextAbsorbSequence(text, end, code);
    let lastIsPictographic = mangaIsExtendedPictographic(code);
    let pendingPrepend = mangaIsPrepend(code);
    // GB4/GB5：GCB=Control 的基字之后必须先断，不吸收任何组合符号。
    if (!mangaIsControlBase(code)) {
      while (end < text.length) {
        const next = mangaCodePointAt(text, end);
        const width = mangaCodePointWidth(next);
        if (pendingPrepend) {
          // GB9b：Prepend × 任意字符（GB5 的 Control 前必断优先）；Prepend 可连续串联。
          if (mangaIsControlBase(next)) {
            break;
          }
          end += width;
          end = mangaTextAbsorbSequence(text, end, next);
          pendingPrepend = mangaIsPrepend(next);
          lastIsPictographic = mangaIsExtendedPictographic(next);
          continue;
        }
        if (next === 0x200d) {
          // GB9：ZWJ 前不断；GB11 只在 "EP Extend* ZWJ × EP" 时继续吸收。
          end += width;
          let joinedPictographic = false;
          if (lastIsPictographic && end < text.length) {
            const joined = mangaCodePointAt(text, end);
            if (mangaIsExtendedPictographic(joined)) {
              end += mangaCodePointWidth(joined);
              joinedPictographic = true;
            }
          }
          // ZWJ 既不是 Extend 也不是 EP：没接上 EP 时前缀失效，后续 ZWJ 不得再靠旧 EP 成立。
          lastIsPictographic = joinedPictographic;
          continue;
        }
        if (mangaIsGraphemeExtend(next)) {
          // GB9 / GB9a：× (Extend | ZWJ | SpacingMark)
          end += width;
          continue;
        }
        break;
      }
    }
    clusters.push(text.substring(start, end));
    index = end;
  }
  return clusters;
}

/** GB6/GB7/GB8（Hangul 序列）与 GB12/GB13（区域指示符成对）：簇基字之后的可吸收序列。 */
function mangaTextAbsorbSequence(text: string, end: number, point: number): number {
  let cursor = end;
  if (mangaIsRegionalIndicator(point)) {
    if (cursor < text.length) {
      const next = mangaCodePointAt(text, cursor);
      if (mangaIsRegionalIndicator(next)) {
        cursor += mangaCodePointWidth(next);
      }
    }
  } else if (mangaHangulClass(point) !== '') {
    cursor = mangaHangulAbsorb(text, cursor, point);
  }
  return cursor;
}

/** Hangul 字素簇类别：L / V / T / LV / LVT（非 Hangul 返回空串）。 */
function mangaHangulClass(point: number): string {
  if ((point >= 0x1100 && point <= 0x115f) || (point >= 0xa960 && point <= 0xa97c)) {
    return 'L';
  }
  if ((point >= 0x1160 && point <= 0x11a7) || (point >= 0xd7b0 && point <= 0xd7c6)) {
    return 'V';
  }
  if ((point >= 0x11a8 && point <= 0x11ff) || (point >= 0xd7cb && point <= 0xd7fb)) {
    return 'T';
  }
  if (point >= 0xac00 && point <= 0xd7a3) {
    return (point - 0xac00) % 28 === 0 ? 'LV' : 'LVT';
  }
  return '';
}

/** GB6/GB7/GB8：Hangul L/V/T/预组合音节的序列不断行。 */
function mangaHangulAbsorb(text: string, end: number, point: number): number {
  let cursor = end;
  let lastClass = mangaHangulClass(point);
  while (cursor < text.length) {
    const next = mangaCodePointAt(text, cursor);
    const nextClass = mangaHangulClass(next);
    const joins = (lastClass === 'L' && (nextClass === 'L' || nextClass === 'V' ||
      nextClass === 'LV' || nextClass === 'LVT')) ||
      ((lastClass === 'V' || lastClass === 'LV') && (nextClass === 'V' || nextClass === 'T')) ||
      ((lastClass === 'T' || lastClass === 'LVT') && nextClass === 'T');
    if (!joins) {
      break;
    }
    cursor += mangaCodePointWidth(next);
    lastClass = nextClass;
  }
  return cursor;
}

/** GB9b 的 Prepend 集合（UAX#29 Grapheme_Cluster_Break=Prepend 的有界区段）。 */
function mangaIsPrepend(point: number): boolean {
  return (point >= 0x0600 && point <= 0x0605) || point === 0x06dd || point === 0x070f ||
    (point >= 0x0890 && point <= 0x0891) || point === 0x08e2 || point === 0x0d4e ||
    point === 0x110bd || point === 0x110cd || (point >= 0x111c2 && point <= 0x111c3) ||
    point === 0x1193f || point === 0x11941 || point === 0x11a3a ||
    (point >= 0x11a84 && point <= 0x11a89) || point === 0x11d46 || point === 0x11f02;
}

/** GB4/GB5 的 GCB=Control：Cc / Zl / Zp / 除 ZWNJ、ZWJ 与 Prepend 外的 Cf。 */
function mangaIsControlBase(point: number): boolean {
  if ((point >= 0 && point <= 0x1f) || (point >= 0x7f && point <= 0x9f)) {
    return true;
  }
  if (point === 0x2028 || point === 0x2029) {
    return true;
  }
  if (point === 0xad || point === 0x61c || point === 0x180e || point === 0xfeff ||
    (point >= 0x200b && point <= 0x200c) || (point >= 0x200e && point <= 0x200f) ||
    (point >= 0x202a && point <= 0x202e) || (point >= 0x2060 && point <= 0x2064) ||
    (point >= 0x2066 && point <= 0x206f) || (point >= 0xfff9 && point <= 0xfffb) ||
    point === 0x110bd || point === 0x110cd || (point >= 0x13430 && point <= 0x13438) ||
    (point >= 0x1bca0 && point <= 0x1bca3) || (point >= 0x1d173 && point <= 0x1d17a) ||
    point === 0xe0001 || (point >= 0xe0020 && point <= 0xe007f)) {
    return true;
  }
  return false;
}

/** GB11 的 Extended_Pictographic（有界区段；只用于判断 ZWJ 之后是否继续成簇）。 */
function mangaIsExtendedPictographic(point: number): boolean {
  if (point === 0xa9 || point === 0xae || point === 0x203c || point === 0x2049 ||
    point === 0x2122 || point === 0x2139 || point === 0x2388 || point === 0x24c2 ||
    point === 0x2714 || point === 0x2716 || point === 0x271d || point === 0x2721 ||
    point === 0x2728 || point === 0x2744 || point === 0x2747 || point === 0x274c ||
    point === 0x274e || point === 0x2757 || point === 0x27a1 || point === 0x27b0 ||
    point === 0x27bf || point === 0x2b50 || point === 0x2b55 || point === 0x3030 ||
    point === 0x303d || point === 0x3297 || point === 0x3299) {
    return true;
  }
  if ((point >= 0x2194 && point <= 0x21aa) || (point >= 0x231a && point <= 0x231b) ||
    (point >= 0x23cf && point <= 0x23fa) || (point >= 0x25aa && point <= 0x25fe)) {
    return true;
  }
  if (point >= 0x2600 && point <= 0x27bf) {
    return true;
  }
  if ((point >= 0x2934 && point <= 0x2935) || (point >= 0x2b05 && point <= 0x2b07) ||
    (point >= 0x2b1b && point <= 0x2b1c) || (point >= 0x2753 && point <= 0x2755)) {
    return true;
  }
  return (point >= 0x1f000 && point <= 0x1faff) || (point >= 0x1fc00 && point <= 0x1fffd);
}

/** 上游 `replace("\r\n", "\n").replace('\r', '\n').split('\n').filter { isNotBlank }.map(::graphemes)`。 */
function mangaVerticalParagraphs(text: string): string[][] {
  const normalized = mangaReplaceAll(mangaReplaceAll(text, '\r\n', '\n'), '\r', '\n');
  const raw = normalized.split('\n');
  const paragraphs: string[][] = [];
  for (let index = 0; index < raw.length; index++) {
    if (mangaIsKotlinBlank(raw[index])) {
      continue;
    }
    paragraphs.push(mangaTextGraphemes(raw[index]));
  }
  return paragraphs;
}

/** 上游 `text.filter { it.isLetterOrDigit() }.toSet().joinToString("").take(128).ifEmpty { "Hg" }`。 */
function mangaInkRatioSample(text: string): string {
  const seen: string[] = [];
  for (let index = 0; index < text.length; index++) {
    const unit = text.charAt(index);
    if (!mangaIsLetterOrDigit(text.charCodeAt(index))) {
      continue;
    }
    if (seen.indexOf(unit) >= 0) {
      continue;
    }
    seen.push(unit);
  }
  const joined = seen.join('');
  const sample = joined.length > 128 ? joined.substring(0, 128) : joined;
  return sample.length === 0 ? 'Hg' : sample;
}

/** 上游 `String.replace(old, new)` 的全量替换（JS 的字符串 replace 只换第一处）。 */
function mangaReplaceAll(text: string, from: string, to: string): string {
  return text.split(from).join(to);
}

/** 上游 `sample.codePointCount(0, sample.length)`：代理对算 1 个码点。 */
function mangaCodePointCount(text: string): number {
  let count = 0;
  let index = 0;
  while (index < text.length) {
    index += mangaCodePointWidth(mangaCodePointAt(text, index));
    count++;
  }
  return count;
}

/** 上游 `text.codePointAt(index)`（越界返回 0，与 Java 不同，仅用于本文件内部不越界调用）。 */
function mangaCodePointAt(text: string, index: number): number {
  if (index < 0 || index >= text.length) {
    return 0;
  }
  const first = text.charCodeAt(index);
  if (first >= 0xd800 && first <= 0xdbff && index + 1 < text.length) {
    const second = text.charCodeAt(index + 1);
    if (second >= 0xdc00 && second <= 0xdfff) {
      return 0x10000 + ((first - 0xd800) << 10) + (second - 0xdc00);
    }
  }
  return first;
}

/** 码位占用的 UTF-16 单元数。 */
function mangaCodePointWidth(point: number): number {
  return point > 0xffff ? 2 : 1;
}

/** TODO(symbol: Character.isLetter) 码位区段的有界替身（与同目录既有副本同一区段表）。 */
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

/** 上游 `Character.isLetterOrDigit`（有界替身：拉丁 / 全角数字）。 */
function mangaIsLetterOrDigit(point: number): boolean {
  return mangaIsLetter(point) || (point >= 0x30 && point <= 0x39) || (point >= 0xff10 && point <= 0xff19);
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

/** 上游 `CharSequence.isNotBlank()` 的取反：全部是 Kotlin 口径空白即为 blank。 */
function mangaIsKotlinBlank(text: string): boolean {
  for (let index = 0; index < text.length; index++) {
    if (!mangaIsWhitespace(text.charCodeAt(index))) {
      return false;
    }
  }
  return true;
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
