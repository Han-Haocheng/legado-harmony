// 由 app/feature/reader/core/layout/ChineseLineBreaker.kt 逐行转写（第三层 · 渲染核心：几何算法）。
// 平台宽度由调用方传入（widthsPx），本文件不读字体、不读 locale、不读系统宽度表。
//
// Java 字符分类在 TS 侧用 Unicode 属性转义等价替换（V8 支持 \p{...}）：
//   Character.isLetter                              -> \p{L}
//   Character.isDigit                               -> \p{Nd}
//   Character.getType == NON_SPACING_MARK(6)        -> \p{Mn}
//   Character.getType == COMBINING_SPACING_MARK(9)  -> \p{Mc}
//   Character.UnicodeScript.of == LATIN             -> \p{Script=Latin}
//   Character.isSpaceChar（Zs|Zl|Zp）                -> \p{Zs}|\p{Zl}|\p{Zp}
//   Character.isWhitespace                          -> 显式集合，见 isJavaWhitespaceChar

const OPEN_ROLE: number = 1;
const CLOSE_ROLE: number = 2;

const MODE_NORMAL: number = 0;
const MODE_PULL_PREVIOUS: number = 1;
const MODE_REWIND: number = 2;
const MODE_HANG: number = 3;

const NON_SPACING_MARK_TYPE: number = 6;
const COMBINING_SPACING_MARK_TYPE: number = 9;

const RE_LETTER = /\p{L}/u;
const RE_DIGIT = /\p{Nd}/u;
const RE_NON_SPACING_MARK = /\p{Mn}/u;
const RE_COMBINING_SPACING_MARK = /\p{Mc}/u;
const RE_LATIN_SCRIPT = /\p{Script=Latin}/u;
const RE_SPACE_CHAR = /\p{Zs}|\p{Zl}|\p{Zp}/u;

const SYMMETRIC_MARKS: Array<string> = ["\"", "'", "|", "\u0060"];
const CLOSING: Array<string> = [
  "！", "，", "。", "、", "；", "：", "？", "”", "’", "）", "］", "｝", "》",
  "〉", "〕", "】", "〗", "」", "』", "﹂", "﹄", "…", "—", "～", "·",
  "!", ",", ".", ":", ";", "?", ")", "]", "}", ">",
];
const OPENING: Array<string> = [
  "“", "‘", "（", "［", "｛", "《", "〈", "〔", "【", "〖", "『", "「", "﹁", "﹃",
  "(", "[", "{", "<",
];

/** Kotlin 的 x in list。 */
function contains(list: Array<string>, value: string): boolean {
  return list.indexOf(value) >= 0;
}

/** Kotlin 的 mutableSet.remove(v)：删掉一个并返回是否删到。 */
function removeOne(list: Array<string>, value: string): boolean {
  const at: number = list.indexOf(value);
  if (at < 0) return false;
  list.splice(at, 1);
  return true;
}

/** Kotlin String.codePointAt：索引必在范围内，故这里把 undefined 收敛掉。 */
function codePointAt(value: string, index: number): number {
  const code: number | undefined = value.codePointAt(index);
  return code === undefined ? 0 : code;
}

/** Kotlin Character.charCount。 */
function charCount(codePoint: number): number {
  return codePoint > 0xffff ? 2 : 1;
}

function isUnicodeLetter(codePoint: number): boolean {
  return RE_LETTER.test(String.fromCodePoint(codePoint));
}

function isUnicodeDigit(codePoint: number): boolean {
  return RE_DIGIT.test(String.fromCodePoint(codePoint));
}

function isLatinScript(codePoint: number): boolean {
  return RE_LATIN_SCRIPT.test(String.fromCodePoint(codePoint));
}

/** Character.getType 只用到两个取值，其余归 0。 */
function javaCharacterType(codePoint: number): number {
  const ch: string = String.fromCodePoint(codePoint);
  if (RE_NON_SPACING_MARK.test(ch)) return NON_SPACING_MARK_TYPE;
  if (RE_COMBINING_SPACING_MARK.test(ch)) return COMBINING_SPACING_MARK_TYPE;
  return 0;
}

/** Character.isSpaceChar：Zs / Zl / Zp。 */
function isSpaceCharOfCharCode(code: number): boolean {
  return RE_SPACE_CHAR.test(String.fromCharCode(code));
}

/** Character.isWhitespace(char)：Java 明确排除不换行空格。 */
function isJavaWhitespaceChar(code: number): boolean {
  if (code === 0x09 || code === 0x0a || code === 0x0b || code === 0x0c || code === 0x0d) return true;
  if (code >= 0x1c && code <= 0x1f) return true;
  if (code === 0x00a0 || code === 0x2007 || code === 0x202f) return false;
  return isSpaceCharOfCharCode(code);
}

/** Kotlin Char.isWhitespace()。 */
function charIsWhitespace(value: string, index: number): boolean {
  return isJavaWhitespaceChar(value.charCodeAt(index));
}

/** Kotlin Char.isDigit()。 */
function charIsDigit(value: string, index: number): boolean {
  return isUnicodeDigit(value.charCodeAt(index));
}

/** companion object：String.isLatinWordPart()。 */
function isLatinWordPart(cluster: string): boolean {
  let hasLatinLetter: boolean = false;
  let offset: number = 0;
  while (offset < cluster.length) {
    const codePoint: number = codePointAt(cluster, offset);
    const type: number = javaCharacterType(codePoint);
    if (isUnicodeLetter(codePoint)) {
      if (!isLatinScript(codePoint)) return false;
      hasLatinLetter = true;
    } else if (
      isUnicodeDigit(codePoint) ||
      type === NON_SPACING_MARK_TYPE ||
      type === COMBINING_SPACING_MARK_TYPE ||
      codePoint === 0x0027 ||
      codePoint === 0x2019
    ) {
      // 与上游一样：这些字符既不否决也不构成拉丁字母
    } else {
      return false;
    }
    offset = offset + charCount(codePoint);
  }
  if (hasLatinLetter) return true;
  for (let i: number = 0; i < cluster.length; i = i + 1) {
    if (!charIsDigit(cluster, i) && cluster.charAt(i) !== "'" && cluster.charAt(i) !== "\u2019") return false;
  }
  return true;
}

/** companion object：词间空格（含不换行空格、全角空格等）。 */
export function isWordSpace(cluster: string): boolean {
  if (cluster.length === 0) return false;
  for (let i: number = 0; i < cluster.length; i = i + 1) {
    if (!charIsWhitespace(cluster, i) && !isSpaceCharOfCharCode(cluster.charCodeAt(i))) return false;
  }
  return true;
}

/** companion object：避头尾判据。 */
export function isForbiddenBreak(previous: string, next: string): boolean {
  return (contains(CLOSING, next) && previous !== next) || contains(OPENING, previous);
}

export class ChineseLineBreaker {
  private readonly clusters: Array<string>;
  private readonly widthsPx: Array<number>;
  private readonly indentCharacters: number;
  private readonly ideographWidthPx: number;
  private readonly starts: Array<number> = [0];
  private readonly clusterStarts: Array<number> = [0];
  private readonly widths: Array<number> = [];
  private readonly widthLimit: number;
  private readonly firstWidthLimit: number;
  private readonly symmetricRoles: Array<number>;

  constructor(
    clusters: Array<string>,
    widthsPx: Array<number>,
    indentCharacters: number,
    widthPx: number,
    ideographWidthPx: number,
    letterSpacingPx: number,
    firstLineWidthPx: number = widthPx,
  ) {
    this.clusters = clusters;
    this.widthsPx = widthsPx;
    this.indentCharacters = indentCharacters;
    this.ideographWidthPx = ideographWidthPx;
    this.widthLimit = Math.fround(widthPx + letterSpacingPx); // F32
    this.firstWidthLimit = Math.fround(firstLineWidthPx + letterSpacingPx); // F32
    this.symmetricRoles = new Array<number>(clusters.length);
    for (let i: number = 0; i < this.symmetricRoles.length; i = i + 1) this.symmetricRoles[i] = 0;

    if (clusters.length !== widthsPx.length) {
      throw new Error("clusters.size == widthsPx.size required");
    }
    this.classifySymmetricMarks();
    this.breakLines();
  }

  get lineStarts(): Array<number> {
    return this.starts.slice();
  }

  get lineClusterStarts(): Array<number> {
    return this.clusterStarts.slice();
  }

  get lineWidthsPx(): Array<number> {
    return this.widths.slice();
  }

  get lineCount(): number {
    return this.widths.length;
  }

  /** Straight quotes and pipes have the same glyph at both ends; punctuation sets cannot tell them apart. */
  private classifySymmetricMarks(): void {
    const opened: Array<string> = [];
    for (let index: number = 0; index < this.clusters.length; index = index + 1) {
      const mark: string = this.clusters[index];
      if (!contains(SYMMETRIC_MARKS, mark)) continue;
      const previous: string | null = index - 1 >= 0 ? this.clusters[index - 1] : null;
      const next: string | null = index + 1 < this.clusters.length ? this.clusters[index + 1] : null;
      // Keep contractions and unquoted possessives in their Latin word, including inside 'dialogue'.
      if (
        mark === "'" &&
        previous !== null && isLatinWordPart(previous) &&
        ((next !== null && isLatinWordPart(next)) || !contains(opened, mark))
      ) {
        continue;
      }

      if (removeOne(opened, mark)) {
        this.symmetricRoles[index] = CLOSE_ROLE;
      } else if (
        next !== null && !isWordSpace(next) &&
        (previous === null || isWordSpace(previous) || this.isOpeningAt(index - 1) || contains(CLOSING, previous))
      ) {
        this.symmetricRoles[index] = OPEN_ROLE;
        opened.push(mark);
      } else if (
        previous !== null && !isWordSpace(previous) &&
        (next === null || isWordSpace(next) || contains(CLOSING, next))
      ) {
        // Dialogue can continue from another paragraph, so an unmatched final mark still closes.
        this.symmetricRoles[index] = CLOSE_ROLE;
      }
    }
  }

  private isOpeningAt(index: number): boolean {
    return index >= 0 && index < this.clusters.length &&
      (contains(OPENING, this.clusters[index]) || this.symmetricRoles[index] === OPEN_ROLE);
  }

  private isClosingAt(index: number): boolean {
    return index >= 0 && index < this.clusters.length &&
      (contains(CLOSING, this.clusters[index]) || this.symmetricRoles[index] === CLOSE_ROLE);
  }

  /** Used again during pagination so refinement cannot undo a contextual quote boundary. */
  isForbiddenBreakAt(index: number): boolean {
    return index >= 1 && index < this.clusters.length && (
      isForbiddenBreak(this.clusters[index - 1], this.clusters[index]) ||
      (this.symmetricRoles[index] === CLOSE_ROLE && this.clusters[index - 1] !== this.clusters[index]) ||
      this.symmetricRoles[index - 1] === OPEN_ROLE
    );
  }

  private breakLines(): void {
    if (this.clusters.length === 0) return;
    let lineWidth: number = 0;
    let textLength: number = 0;
    for (let index: number = 0; index < this.clusters.length; index = index + 1) {
      const cluster: string = this.clusters[index];
      const currentWidth: number = this.widthsPx[index];
      lineWidth = Math.fround(lineWidth + currentWidth); // F32
      let carriedWidth: number = 0;
      let carriedCharacters: number = 0;
      let carriedClusters: number = 0;
      let hungLine: boolean = false;
      const currentWidthLimit: number = this.widths.length === 0 ? this.firstWidthLimit : this.widthLimit;
      // 行首不留词间空格：本行已经放下内容时，溢出到这里的空格留在本行行尾（尾随空格
      // 不可见），由紧随其后的词首字符触发正常的整词回退断行。若在这里直接断行，
      // 空格会被整块携带到下一行，英文正文每次断在词间都会在行首多出一个空格。
      const keepSpaceAtLineEnd: boolean = isWordSpace(cluster) && index > this.clusterStarts[this.clusterStarts.length - 1];
      if (lineWidth > currentWidthLimit && !keepSpaceAtLineEnd) {
        const lineStart: number = this.clusterStarts[this.clusterStarts.length - 1];
        const carryFrom = (candidate: number): void => {
          const start: number = this.safeBreakStart(candidate, lineStart);
          let widthSum: number = 0;
          let characterSum: number = 0;
          let clusterCount: number = 0;
          for (let at: number = start; at <= index; at = at + 1) {
            widthSum = widthSum + this.widthsPx[at];
            characterSum = characterSum + this.clusters[at].length;
            clusterCount = clusterCount + 1;
          }
          carriedWidth = Math.fround(widthSum); // F32: 上游 sumOf{toDouble}.toFloat()
          carriedCharacters = characterSum;
          carriedClusters = clusterCount;
          this.addStart(textLength - carriedCharacters + cluster.length, start);
        };
        // 旧 ZhLayout 把行尾标点的处置分成两类：可压缩的窄标点回退到更早的合法边界
        // （BREAK_MORE_CHAR），全角标点则直接悬挂在本行右边界之外（CPS_1/2/3）。
        const compressibleAt = (at: number): boolean =>
          at >= 0 && at < this.widthsPx.length && this.widthsPx[at] < this.ideographWidthPx;

        const currentClosing: boolean = this.isClosingAt(index);
        const previousClosing: boolean = this.isClosingAt(index - 1);
        const previousOpening: boolean = this.isOpeningAt(index - 1);
        const secondPreviousOpening: boolean = this.isOpeningAt(index - 2);
        const nextClosing: boolean = this.isClosingAt(index + 1);
        let compressibleAround: boolean = false;
        if (previousOpening && secondPreviousOpening) {
          compressibleAround = compressibleAt(index - 1) || compressibleAt(index - 2);
        } else if (currentClosing && previousClosing) {
          compressibleAround = compressibleAt(index) || compressibleAt(index - 1);
        } else if (currentClosing && secondPreviousOpening) {
          compressibleAround = compressibleAt(index) || compressibleAt(index - 2);
        }
        // 悬挂条件同时排除了「下一字仍是行尾标点」——旧版此时会 reCheck 成回退。
        const hangs: boolean = index > 0 && !compressibleAround && !nextClosing &&
          ((previousOpening && secondPreviousOpening) ||
            (currentClosing && (previousClosing || secondPreviousOpening)));
        let mode: number = MODE_NORMAL;
        if (
          this.symmetricRoles[index] === CLOSE_ROLE && index > lineStart &&
          isWordSpace(this.clusters[index - 1])
        ) {
          // Keep the closing mark attached even when the source has a space before it (#2483).
          mode = MODE_HANG;
        } else if (hangs) {
          mode = MODE_HANG;
        } else if (index > 0 && currentClosing && this.clusters[index - 1] === cluster) {
          // 同一标点连打整块比行尾剩余空间宽时就地断行、本行填满。
          mode = MODE_NORMAL;
        } else if (index > 0 && (previousOpening || currentClosing)) {
          mode = MODE_PULL_PREVIOUS;
        } else {
          mode = MODE_NORMAL;
        }
        let rewindClusters: number = 0;
        // 可压缩标点会把收尾标点留到下一行行首，必须回退到更早的非标点边界
        const needsRecheck: boolean = mode === MODE_PULL_PREVIOUS && (previousClosing || nextClosing);
        if (needsRecheck && index > 2) {
          const recheckLineStart: number = this.widths.length === 0 ? this.indentCharacters : this.clusterStarts[this.clusterStarts.length - 1];
          mode = MODE_NORMAL;
          for (let candidate: number = index; candidate >= recheckLineStart + 1; candidate = candidate - 1) {
            if (candidate !== index) {
              rewindClusters = rewindClusters + 1;
            }
            if (!this.isClosingAt(candidate) && !this.isOpeningAt(candidate - 1)) {
              mode = MODE_REWIND;
              break;
            }
          }
        }
        if (mode === MODE_NORMAL) {
          carryFrom(index);
        } else if (mode === MODE_PULL_PREVIOUS) {
          carryFrom(index - 1);
        } else if (mode === MODE_HANG) {
          // 标点留在本行（行宽超出右边界），下一行从它之后重新开始，本行不向下一行携带宽度。
          carriedWidth = 0;
          this.addStart(textLength + cluster.length, index + 1);
          carriedCharacters = 0;
          carriedClusters = 0;
          hungLine = true;
        } else {
          carryFrom(index - rewindClusters);
        }
        this.widths.push(Math.fround(lineWidth - carriedWidth)); // F32
        lineWidth = carriedWidth;
      }
      if (index === this.clusters.length - 1) {
        if (this.starts.length === this.widths.length + 1) {
          // 悬挂已把标点留在本行、并让下一行从它之后开始，旧 ZhLayout 在
          // breakCharCnt == 0 时同样不再补一行。未发生断行的普通收尾仍要补行。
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
      textLength = textLength + cluster.length;
    }
  }

  private addStart(character: number, cluster: number): void {
    this.starts.push(character);
    this.clusterStarts.push(cluster);
  }

  /**
   * Keeps a candidate line start from splitting a Latin word that fits on a fresh line.
   * 词首（或断点本身）前紧贴开引号/开括号时，连开标点一起回退（#2449）。
   */
  private safeBreakStart(candidate: number, lineStart: number): number {
    const wordStart: number | null = this.latinWordStartBefore(candidate);
    const start: number = wordStart === null ? candidate : wordStart;
    if (start <= lineStart) return candidate;
    let breakStart: number = start;
    while (breakStart > lineStart + 1 && this.isOpeningAt(breakStart - 1)) breakStart = breakStart - 1;
    return this.isOpeningAt(breakStart - 1) ? candidate : breakStart;
  }

  /**
   * Returns the start of the Latin word containing index, or null when the overflow
   * is not inside one.
   */
  private latinWordStartBefore(index: number): number | null {
    if (
      index === 0 ||
      !isLatinWordPart(this.clusters[index]) ||
      !isLatinWordPart(this.clusters[index - 1])
    ) {
      return null;
    }

    let start: number = index - 1;
    while (start > 0 && isLatinWordPart(this.clusters[start - 1])) start = start - 1;
    return start;
  }
}
