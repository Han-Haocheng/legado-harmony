/**
 * MangaAiTypesetting —— 上游 domain/model/manga/MangaAiTypesetting.kt（166 行）逐项复刻。
 *
 * 形态差异：enum class -> enum；@Serializable data class -> class；`class X(message) : IllegalArgumentException(message)`
 * -> 继承 Error 的 MangaAiLayoutCoordinateException。
 *
 * 两个 TODO（依赖 kotlinx.serialization Json）：decodeMangaAiTypesetting / parseMangaAiTypesetting 依赖
 * Json.parseToJsonElement + JsonObject 规整（lines 单值转数组、align/verticalAlign 大写）+ decodeFromJsonElement，
 * 本端没有这层宽松解码，先抛 TODO，不造替身。纯计算部分（mangaAiLinesPreserveText、坐标校验）已实现。
 */
import { MangaTextBox, MangaTranslationPlan } from './MangaTranslation';

export enum MangaTextAlign { LEFT, CENTER, RIGHT }

export enum MangaTextVerticalAlign { TOP, CENTER, BOTTOM }

/** An AI-authored paragraph: the renderer keeps its region, direction and explicit rows/columns. */
export class MangaAiTypesetting {
  readonly lines: string[];
  /** Typeface em size, normalized by the attached frame's HEIGHT. */
  readonly fontSize: number;
  readonly vertical: boolean;
  readonly align: MangaTextAlign;
  readonly verticalAlign: MangaTextVerticalAlign;
  readonly lineSpacing: number;
  readonly bold: boolean;
  readonly color: string | null;

  constructor(fontSize: number, lines: string[] = [], vertical: boolean = false,
    align: MangaTextAlign = MangaTextAlign.CENTER,
    verticalAlign: MangaTextVerticalAlign = MangaTextVerticalAlign.CENTER,
    lineSpacing: number = 1.2, bold: boolean = false, color: string | null = null) {
    this.lines = lines;
    this.fontSize = fontSize;
    this.vertical = vertical;
    this.align = align;
    this.verticalAlign = verticalAlign;
    this.lineSpacing = lineSpacing;
    this.bold = bold;
    this.color = color;
  }

  copy(lines: string[]): MangaAiTypesetting {
    return new MangaAiTypesetting(this.fontSize, lines, this.vertical, this.align,
      this.verticalAlign, this.lineSpacing, this.bold, this.color);
  }

  validate(translation: string): void {
    const blank = this.lines.filter((line: string) => line.trim().length === 0).length;
    const controls = this.lines.filter((line: string) => hasIsoControl(line)).length;
    let total = 0;
    for (const line of this.lines) {
      total += line.length;
    }
    if (!(this.lines.length > 0 && this.lines.length <= 128 && blank === 0 && controls === 0 && total <= 8000)) {
      throw new Error('Invalid AI text rows (rows=' + this.lines.length + ', blank=' + blank +
        ', controls=' + controls + ')');
    }
    if (!(Number.isFinite(this.fontSize) && this.fontSize > 0 && this.fontSize <= 1000 &&
      Number.isFinite(this.lineSpacing) && this.lineSpacing >= 0.8 && this.lineSpacing <= 2)) {
      throw new Error('Invalid AI font size or spacing');
    }
    if (this.color !== null && !/^#[0-9a-fA-F]{6}$/.test(this.color)) {
      throw new Error('Invalid AI text color');
    }
    if (!mangaAiLinesPreserveText(this.lines, translation)) {
      throw new Error('AI typesetting changed or omitted translation text');
    }
  }
}

function hasIsoControl(value: string): boolean {
  for (let i = 0; i < value.length; i++) {
    const code = value.charCodeAt(i);
    if (code < 0x20 || code === 0x7f) {
      return true;
    }
  }
  return false;
}

/** 汉字/假名/谚文判定（等价于上游 UnicodeScript 集合判定）。 */
function isCjkScript(codePoint: number): boolean {
  return (codePoint >= 0x4e00 && codePoint <= 0x9fff) || (codePoint >= 0x3400 && codePoint <= 0x4dbf) ||
    (codePoint >= 0xf900 && codePoint <= 0xfaff) || (codePoint >= 0x20000 && codePoint <= 0x2fa1f) ||
    (codePoint >= 0x3040 && codePoint <= 0x309f) || (codePoint >= 0x30a0 && codePoint <= 0x30ff) ||
    (codePoint >= 0xac00 && codePoint <= 0xd7af);
}

/** 上游 wordLetter：字母/数字且不是汉字、假名、谚文。 */
function isWordLetter(codePoint: number): boolean {
  if (codePoint < 0) {
    return false;
  }
  const isLetterOrDigit = /[\p{L}\p{N}]/u.test(String.fromCodePoint(codePoint));
  return isLetterOrDigit && !isCjkScript(codePoint);
}

function isWhitespaceCode(codePoint: number): boolean {
  return codePoint === 0x20 || codePoint === 0x09 || codePoint === 0x0a || codePoint === 0x0d ||
    codePoint === 0x0b || codePoint === 0x0c || codePoint === 0xa0 || codePoint === 0x3000;
}

function plainText(value: string): string {
  let out = '';
  for (const ch of value) {
    const cp = ch.codePointAt(0);
    if (cp === undefined || isWhitespaceCode(cp)) {
      continue;
    }
    out += ch;
  }
  return out;
}

/** 空格间隙数量（上游 wordGaps）：仅在两侧都是词字母时计数。 */
function wordGaps(value: string): Set<number> {
  const gaps = new Set<number>();
  let index = 0;
  let count = 0;
  while (index < value.length) {
    const cp = value.codePointAt(index);
    if (cp === undefined) {
      break;
    }
    if (!isWhitespaceCode(cp)) {
      index += cp > 0xffff ? 2 : 1;
      count++;
      continue;
    }
    const start = index;
    let probe = index;
    while (probe < value.length) {
      const pcp = value.codePointAt(probe);
      if (pcp === undefined || !isWhitespaceCode(pcp)) {
        break;
      }
      probe += pcp > 0xffff ? 2 : 1;
    }
    index = probe;
    if (start > 0 && index < value.length) {
      const before = value.codePointAt(start - 1);
      const after = value.codePointAt(index);
      if (before !== undefined && after !== undefined && isWordLetter(before) && isWordLetter(after)) {
        gaps.add(count);
      }
    }
  }
  return gaps;
}

/** Reflow may consume existing whitespace, but may not rewrite text or break a Latin word. */
export function mangaAiLinesPreserveText(lines: string[], text: string): boolean {
  const planned = lines.join('\n');
  const content = plainText(text);
  if (plainText(planned) !== content) {
    return false;
  }
  const plannedGaps = wordGaps(planned);
  const textGaps = wordGaps(text);
  if (plannedGaps.size !== textGaps.size || !Array.from(plannedGaps).every((gap: number) => textGaps.has(gap))) {
    return false;
  }
  let boundary = 0;
  for (let i = 0; i < lines.length - 1; i++) {
    boundary += plainText(lines[i]).length;
    if (!(boundary > 0 && boundary < content.length)) {
      continue;
    }
    const after = content.codePointAt(boundary);
    if (after === undefined) {
      continue;
    }
    if (after >= 0xdc00 && after <= 0xdfff) {
      return false;
    }
    const before = content.codePointAt(boundary - 1);
    if (before === 0x200d || after === 0x200d || (after >= 0xfe00 && after <= 0xfe0f) ||
      (after >= 0x1f3fb && after <= 0x1f3ff)) {
      return false;
    }
    if ((after >= 0x0300 && after <= 0x036f) || (after >= 0x1ab0 && after <= 0x1aff) ||
      (after >= 0x1dc0 && after <= 0x1dff) || (after >= 0x20d0 && after <= 0x20ff) ||
      (after >= 0xfe20 && after <= 0xfe2f)) {
      return false;
    }
    if (after >= 0x1f1e6 && after <= 0x1f1ff) {
      let offset = boundary;
      let regional = 0;
      while (offset > 0) {
        const prev = content.codePointAt(offset - 1);
        if (prev === undefined || prev < 0x1f1e6 || prev > 0x1f1ff) {
          break;
        }
        offset -= 1;
        regional++;
      }
      if (regional % 2 !== 0) {
        return false;
      }
    }
  }
  return true;
}

/** Only coordinate failures are eligible for one visual correction; never retry arbitrary failures. */
export class MangaAiLayoutCoordinateException extends Error {
  constructor(message: string) {
    super(message);
    this.name = 'MangaAiLayoutCoordinateException';
  }
}

/** 上游 private fun MangaTextBox.validateAiLayout(path)：坐标必须 0..1000 且 left<right / top<bottom。 */
export function validateAiLayout(box: MangaTextBox, path: string): void {
  const values = 'left=' + box.left + ', top=' + box.top + ', right=' + box.right + ', bottom=' + box.bottom;
  const finite = [box.left, box.top, box.right, box.bottom].every((v: number) =>
    Number.isFinite(v) && v >= 0 && v <= 1000);
  if (!finite) {
    throw new MangaAiLayoutCoordinateException(path + ': coordinates must be in 0..1000 (' + values + ')');
  }
  if (box.right <= box.left || box.bottom <= box.top) {
    throw new MangaAiLayoutCoordinateException(path + ': require left < right and top < bottom (' + values + ')');
  }
}

/**
 * TODO(依赖 kotlinx.serialization Json)：上游 decodeMangaAiTypesetting 用 Json.parseToJsonElement 读 JSON 对象，
 * 把 typesetting.lines 的字符串单值转成数组、align/verticalAlign 转大写，再 decodeFromJsonElement 到
 * MangaAiPlannedPage，最后把 lines 里的显式换行/制表符规整成行数组。解码层未落地，先抛 TODO。
 */
export function parseMangaAiTypesetting(response: string, translated: MangaTranslationPlan | null = null,
  previousResponse: string | null = null): MangaTranslationPlan {
  throw new Error('TODO: parseMangaAiTypesetting 依赖 kotlinx.serialization Json，尚未落地');
}
