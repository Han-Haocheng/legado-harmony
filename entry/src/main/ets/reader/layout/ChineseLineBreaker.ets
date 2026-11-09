// Kotlin 源: .refs/pag-exp/src/layout/ChineseLineBreaker.kt
//
// 约定同 model/ReaderPage.ts。另外两个刻意的转写决定：
//   1. Kotlin 的 Char/Character Unicode 判定（isLetter / UnicodeScript / getType / isDigit /
//      isWhitespace / isSpaceChar）用 Unicode 属性正则与显式码位区间等价实现，
//      ASCII 走快速路径，保证与 JVM 同一判定。
//   2. Kotlin 的 private enum class Mode 改成字符串字面量联合：enum 不是可擦除语法。

/** ChineseLineBreaker 的构造参数。 */
export interface ChineseLineBreakerOptions {
  clusters: string[];
  widthsPx: number[];
  indentCharacters: number;
  widthPx: number;
  ideographWidthPx: number;
  letterSpacingPx: number;
  firstLineWidthPx?: number;
}

/** Platform-free Chinese line breaking. Widths are supplied by a platform text measurer. */
export class ChineseLineBreaker {
  private readonly clusters: string[];
  private readonly widthsPx: number[];
  private readonly indentCharacters: number;
  private readonly ideographWidthPx: number;
  private readonly starts: number[] = [0];
  private readonly clusterStarts: number[] = [0];
  private readonly widths: number[] = [];
  private readonly widthLimit: number;
  private readonly firstWidthLimit: number;
  private readonly symmetricRoles: number[];

  constructor(options: ChineseLineBreakerOptions) {
    this.clusters = options.clusters;
    this.widthsPx = options.widthsPx;
    this.indentCharacters = options.indentCharacters;
    this.ideographWidthPx = options.ideographWidthPx;
    // F32: widthPx(Int) + letterSpacingPx(Float)
    this.widthLimit = options.widthPx + options.letterSpacingPx;
    const firstLineWidthPx = options.firstLineWidthPx !== undefined
      ? options.firstLineWidthPx
      : options.widthPx;
    // F32: firstLineWidthPx(Int) + letterSpacingPx(Float)
    this.firstWidthLimit = firstLineWidthPx + options.letterSpacingPx;
    this.symmetricRoles = new Array<number>(options.clusters.length).fill(0);
    if (!(options.clusters.length === options.widthsPx.length)) {
      throw new Error("require failed: clusters.size == widthsPx.size");
    }
    this.classifySymmetricMarks();
    this.breakLines();
  }

  get lineStarts(): number[] {
    return this.starts.slice();
  }

  get lineClusterStarts(): number[] {
    return this.clusterStarts.slice();
  }

  get lineWidthsPx(): number[] {
    return this.widths.slice();
  }

  get lineCount(): number {
    return this.widths.length;
  }

  /** Straight quotes and pipes have the same glyph at both ends; punctuation sets cannot tell them apart. */
  private classifySymmetricMarks(): void {
    const opened = new Set<string>();
    for (let index = 0; index < this.clusters.length; index++) {
      const mark = this.clusters[index];
      if (!SYMMETRIC_MARKS.has(mark)) continue;
      const previous = index - 1 >= 0 ? this.clusters[index - 1] : null;
      const next = index + 1 < this.clusters.length ? this.clusters[index + 1] : null;
      // Keep contractions and unquoted possessives in their Latin word, including inside 'dialogue'.
      if (mark === "'" && previous !== null && isLatinWordPart(previous) &&
        ((next !== null && isLatinWordPart(next)) || !opened.has(mark))
      ) continue;

      if (opened.delete(mark)) {
        this.symmetricRoles[index] = CLOSE;
      } else if (next !== null && !isWordSpace(next) &&
        (previous === null || isWordSpace(previous) || this.isOpeningAt(index - 1) || CLOSING.has(previous))
      ) {
        this.symmetricRoles[index] = OPEN;
        opened.add(mark);
      } else if (previous !== null && !isWordSpace(previous) &&
        (next === null || isWordSpace(next) || CLOSING.has(next))
      ) {
        // Dialogue can continue from another paragraph, so an unmatched final mark still closes.
        this.symmetricRoles[index] = CLOSE;
      }
    }
  }

  private isOpeningAt(index: number): boolean {
    return index >= 0 && index < this.clusters.length &&
      (OPENING.has(this.clusters[index]) || this.symmetricRoles[index] === OPEN);
  }

  private isClosingAt(index: number): boolean {
    return index >= 0 && index < this.clusters.length &&
      (CLOSING.has(this.clusters[index]) || this.symmetricRoles[index] === CLOSE);
  }

  /** Used again during pagination so refinement cannot undo a contextual quote boundary. */
  isForbiddenBreakAt(index: number): boolean {
    return index >= 1 && index < this.clusters.length &&
      (isForbiddenBreak(this.clusters[index - 1], this.clusters[index]) ||
        (this.symmetricRoles[index] === CLOSE && this.clusters[index - 1] !== this.clusters[index]) ||
        this.symmetricRoles[index - 1] === OPEN);
  }

  private breakLines(): void {
    if (this.clusters.length === 0) return;
    let lineWidth = 0;
    let textLength = 0;
    for (let index = 0; index < this.clusters.length; index++) {
      const cluster = this.clusters[index];
      const currentWidth = this.widthsPx[index];
      // F32: lineWidth 是本行宽度的 32 位浮点累加
      lineWidth += currentWidth;
      let carriedWidth = 0;
      let carriedCharacters = 0;
      let carriedClusters = 0;
      let hungLine = false;
      const currentWidthLimit = this.widths.length === 0 ? this.firstWidthLimit : this.widthLimit;
      // 行首不留词间空格：本行已经放下内容时，溢出到这里的空格留在本行行尾。
      const keepSpaceAtLineEnd = isWordSpace(cluster) &&
        index > this.clusterStarts[this.clusterStarts.length - 1];
      if (lineWidth > currentWidthLimit && !keepSpaceAtLineEnd) {
        const lineStart = this.clusterStarts[this.clusterStarts.length - 1];
        const carryFrom = (candidate: number): void => {
          const start = this.safeBreakStart(candidate, lineStart);
          let widthSum = 0;
          let characters = 0;
          let clusterCount = 0;
          for (let inner = start; inner <= index; inner++) {
            // F32: carriedRange.sumOf { widthsPx[it].toDouble() }.toFloat()
            widthSum += this.widthsPx[inner];
            characters += this.clusters[inner].length;
            clusterCount += 1;
          }
          carriedWidth = widthSum;
          carriedCharacters = characters;
          carriedClusters = clusterCount;
          this.addStart(textLength - carriedCharacters + cluster.length, start);
        };
        // 旧 ZhLayout 把行尾标点的处置分成两类：可压缩的窄标点回退到更早的合法边界，
        // 全角标点则直接悬挂在本行右边界之外。
        const compressibleAt = (at: number): boolean =>
          at >= 0 && at < this.widthsPx.length && this.widthsPx[at] < this.ideographWidthPx;

        const currentClosing = this.isClosingAt(index);
        const previousClosing = this.isClosingAt(index - 1);
        const previousOpening = this.isOpeningAt(index - 1);
        const secondPreviousOpening = this.isOpeningAt(index - 2);
        const nextClosing = this.isClosingAt(index + 1);
        let compressibleAround: boolean;
        if (previousOpening && secondPreviousOpening) {
          compressibleAround = compressibleAt(index - 1) || compressibleAt(index - 2);
        } else if (currentClosing && previousClosing) {
          compressibleAround = compressibleAt(index) || compressibleAt(index - 1);
        } else if (currentClosing && secondPreviousOpening) {
          compressibleAround = compressibleAt(index) || compressibleAt(index - 2);
        } else {
          compressibleAround = false;
        }
        // 悬挂条件同时排除了「下一字仍是行尾标点」——旧版此时会 reCheck 成回退。
        const hangs = index > 0 && !compressibleAround && !nextClosing &&
          ((previousOpening && secondPreviousOpening) ||
            (currentClosing && (previousClosing || secondPreviousOpening)));
        let mode: Mode;
        if (this.symmetricRoles[index] === CLOSE && index > lineStart &&
          isWordSpace(this.clusters[index - 1])
        ) {
          // Keep the closing mark attached even when the source has a space before it.
          mode = "HANG";
        } else if (hangs) {
          mode = "HANG";
        } else if (index > 0 && currentClosing && this.clusters[index - 1] === cluster) {
          // 同一标点连打时就地断行：串内相邻两个标点之间是合法断点。
          mode = "NORMAL";
        } else if (index > 0 && (previousOpening || currentClosing)) {
          mode = "PULL_PREVIOUS";
        } else {
          mode = "NORMAL";
        }
        let rewindClusters = 0;
        // 可压缩标点会把收尾标点留到下一行行首，必须回退到更早的非标点边界。
        const needsRecheck = mode === "PULL_PREVIOUS" && (previousClosing || nextClosing);
        if (needsRecheck && index > 2) {
          const recheckLineStart = this.widths.length === 0
            ? this.indentCharacters
            : this.clusterStarts[this.clusterStarts.length - 1];
          mode = "NORMAL";
          for (let candidate = index; candidate >= recheckLineStart + 1; candidate--) {
            if (candidate !== index) {
              rewindClusters++;
            }
            if (!this.isClosingAt(candidate) && !this.isOpeningAt(candidate - 1)) {
              mode = "REWIND";
              break;
            }
          }
        }
        if (mode === "NORMAL") {
          carryFrom(index);
        } else if (mode === "PULL_PREVIOUS") {
          carryFrom(index - 1);
        } else if (mode === "HANG") {
          // 标点留在本行（行宽超出右边界），下一行从它之后重新开始，本行不向下一行携带任何宽度。
          carriedWidth = 0;
          this.addStart(textLength + cluster.length, index + 1);
          carriedCharacters = 0;
          carriedClusters = 0;
          hungLine = true;
        } else {
          carryFrom(index - rewindClusters);
        }
        // F32: widths += lineWidth - carriedWidth
        this.widths.push(lineWidth - carriedWidth);
        lineWidth = carriedWidth;
      }
      if (index === this.clusters.length - 1) {
        if (this.starts.length === this.widths.length + 1) {
          // 悬挂已把标点留在本行、并让下一行从它之后开始，此时不再补一行。
          if (!hungLine) {
            this.starts.push(textLength + cluster.length);
            this.clusterStarts.push(index + 1);
            this.widths.push(lineWidth);
          }
        } else if (carriedClusters > 0) {
          this.starts.push(this.starts[this.starts.length - 1] + carriedCharacters);
          this.clusterStarts.push(this.clusterStarts[this.clusterStarts.length - 1] + carriedClusters);
          this.widths.push(lineWidth);
        }
      }
      textLength += cluster.length;
    }
  }

  private addStart(character: number, cluster: number): void {
    this.starts.push(character);
    this.clusterStarts.push(cluster);
  }

  /**
   * Keeps a candidate line start from splitting a Latin word that fits on a fresh line.
   *
   * 词首（或断点本身）前紧贴开引号/开括号时，连开标点一起回退；开标点串一直贴到本行行首时
   * 无处再退，保留原断点。
   */
  private safeBreakStart(candidate: number, lineStart: number): number {
    const wordStart = this.latinWordStartBefore(candidate);
    const start = wordStart !== null ? wordStart : candidate;
    if (start <= lineStart) return candidate;
    let breakStart = start;
    while (breakStart > lineStart + 1 && this.isOpeningAt(breakStart - 1)) breakStart--;
    return this.isOpeningAt(breakStart - 1) ? candidate : breakStart;
  }

  /**
   * Returns the start of the Latin word containing index, or null when the overflow
   * is not inside one.
   */
  private latinWordStartBefore(index: number): number | null {
    if (index === 0 ||
      !isLatinWordPart(this.clusters[index]) ||
      !isLatinWordPart(this.clusters[index - 1])
    ) return null;

    let start = index - 1;
    while (start > 0 && isLatinWordPart(this.clusters[start - 1])) start--;
    return start;
  }
}

type Mode = "NORMAL" | "PULL_PREVIOUS" | "REWIND" | "HANG";

const OPEN = 1;
const CLOSE = 2;
// Kotlin: setOf("\"", "'", "|", "\u0060") —— 反引号用码位写，避免污染本文件的模板字符串。
const SYMMETRIC_MARKS: Set<string> = new Set<string>(["\"", "'", "|", String.fromCharCode(96)]);

/**
 * 避头尾：收尾标点不落行首、开引号不留行尾。
 * 唯一例外是同一个标点连打（三个感叹号中间），见 breakLines 里那条 NORMAL。
 */
export function isForbiddenBreak(previous: string, next: string): boolean {
  return (CLOSING.has(next) && previous !== next) || OPENING.has(previous);
}

/** 词间空格（含不换行空格、全角空格等）：断行时只能留在行尾，不能出现在行首。 */
export function isWordSpace(cluster: string): boolean {
  if (cluster.length === 0) return false;
  for (let index = 0; index < cluster.length; index++) {
    const code = cluster.charCodeAt(index);
    if (!isKotlinWhitespace(code) && !isSpaceChar(code)) return false;
  }
  return true;
}

const CLOSING: Set<string> = new Set<string>([
  "！", "，", "。", "、", "；", "：", "？", "”", "’", "）", "］", "｝", "》",
  "〉", "〕", "】", "〗", "」", "』", "﹂", "﹄", "…", "—", "～", "·",
  "!", ",", ".", ":", ";", "?", ")", "]", "}", ">",
]);

const OPENING: Set<string> = new Set<string>([
  "“", "‘", "（", "［", "｛", "《", "〈", "〔", "【", "〖", "『", "「", "﹁", "﹃",
  "(", "[", "{", "<",
]);

/* ------------------------------------------------------------------------------------------
 * JVM 字符判定的等价实现（Kotlin 侧全部来自 java.lang.Character）
 * ---------------------------------------------------------------------------------------- */

const LETTER_REGEX: RegExp = new RegExp("^\\p{L}$", "u");
const LATIN_SCRIPT_REGEX: RegExp = new RegExp("^\\p{Script=Latin}$", "u");
const DIGIT_REGEX: RegExp = new RegExp("^\\p{Nd}$", "u");
const NON_SPACING_MARK_REGEX: RegExp = new RegExp("^\\p{Mn}$", "u");
const COMBINING_SPACING_MARK_REGEX: RegExp = new RegExp("^\\p{Mc}$", "u");

function isAsciiLetter(code: number): boolean {
  return (code >= 0x41 && code <= 0x5a) || (code >= 0x61 && code <= 0x7a);
}

/** Character.isLetter：Lu/Ll/Lt/Lm/Lo。 */
function isLetterCodePoint(codePoint: number): boolean {
  if (isAsciiLetter(codePoint)) return true;
  if (codePoint < 0x80) return false;
  return LETTER_REGEX.test(String.fromCodePoint(codePoint));
}

/** Character.UnicodeScript.of(codePoint) === LATIN。 */
function isLatinScriptCodePoint(codePoint: number): boolean {
  if (isAsciiLetter(codePoint)) return true;
  if (codePoint < 0x80) return false;
  return LATIN_SCRIPT_REGEX.test(String.fromCodePoint(codePoint));
}

/** Character.isDigit：Nd。 */
function isDigitCodePoint(codePoint: number): boolean {
  if (codePoint >= 0x30 && codePoint <= 0x39) return true;
  if (codePoint < 0x80) return false;
  return DIGIT_REGEX.test(String.fromCodePoint(codePoint));
}

/** Character.getType(codePoint) === NON_SPACING_MARK。 */
function isNonSpacingMarkCodePoint(codePoint: number): boolean {
  if (codePoint < 0x80) return false;
  return NON_SPACING_MARK_REGEX.test(String.fromCodePoint(codePoint));
}

/** Character.getType(codePoint) === COMBINING_SPACING_MARK。 */
function isCombiningSpacingMarkCodePoint(codePoint: number): boolean {
  if (codePoint < 0x80) return false;
  return COMBINING_SPACING_MARK_REGEX.test(String.fromCodePoint(codePoint));
}

/** Character.charCount。 */
function charCount(codePoint: number): number {
  return codePoint > 0xffff ? 2 : 1;
}

/** String.codePointAt（调用点都保证在界内）。 */
function codePointAtOr(value: string, index: number): number {
  const first = value.charCodeAt(index);
  if (first >= 0xd800 && first <= 0xdbff && index + 1 < value.length) {
    const second = value.charCodeAt(index + 1);
    if (second >= 0xdc00 && second <= 0xdfff) {
      return ((first - 0xd800) << 10) + (second - 0xdc00) + 0x10000;
    }
  }
  return first;
}

/** Character.isSpaceChar：Zs/Zl/Zp。 */
function isSpaceChar(code: number): boolean {
  return code === 0x20 || code === 0xa0 || code === 0x1680 ||
    (code >= 0x2000 && code <= 0x200a) || code === 0x2028 || code === 0x2029 ||
    code === 0x202f || code === 0x205f || code === 0x3000;
}

/** Character.isWhitespace。 */
function isJavaWhitespace(code: number): boolean {
  if (code === 0x09 || code === 0x0a || code === 0x0b || code === 0x0c || code === 0x0d) return true;
  if (code >= 0x1c && code <= 0x1f) return true;
  if (!isSpaceChar(code)) return false;
  return !(code === 0xa0 || code === 0x2007 || code === 0x202f);
}

/** Kotlin Char.isWhitespace() = Character.isWhitespace(c) || Character.isSpaceChar(c)。 */
function isKotlinWhitespace(code: number): boolean {
  return isJavaWhitespace(code) || isSpaceChar(code);
}

/**
 * Kotlin 里的 String.isLatinWordPart 扩展：
 * 含拉丁字母（且不含非拉丁字母），或整串只是数字/撇号。
 */
export function isLatinWordPart(value: string): boolean {
  let hasLatinLetter = false;
  let offset = 0;
  while (offset < value.length) {
    const codePoint = codePointAtOr(value, offset);
    if (isLetterCodePoint(codePoint)) {
      if (!isLatinScriptCodePoint(codePoint)) {
        return false;
      }
      hasLatinLetter = true;
    } else if (isDigitCodePoint(codePoint) ||
      isNonSpacingMarkCodePoint(codePoint) ||
      isCombiningSpacingMarkCodePoint(codePoint) ||
      codePoint === 0x27 || codePoint === 0x2019) {
      // continue
    } else {
      return false;
    }
    offset += charCount(codePoint);
  }
  if (hasLatinLetter) return true;
  for (let index = 0; index < value.length; index++) {
    const code = value.charCodeAt(index);
    if (!isDigitCodePoint(code) && code !== 0x27 && code !== 0x2019) return false;
  }
  return true;
}
