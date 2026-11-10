// Kotlin 源: app/src/main/java/io/legado/app/domain/model/TextProjection.kt（178 行）
// 逐方法等价转写：方法名 / 局部变量名 / 分支顺序 / 循环边界 / 默认参数全部与 Kotlin 一致。
//
// 与 JVM 语义显式对齐的地方：
//   1. IntArray/BooleanArray 在 TS 用 number[]/boolean[] 承载；Kotlin 的默认值是 0/false，
//      所以 new Array(n) 后显式 fill(0)/fill(false)，不留 JS 的 undefined 空洞。
//   2. Kotlin 的 String 下标与 IntArray 下标都是 UTF-16 code unit；本文件所有下标运算都用
//      charCodeAt / substring，不用 codePoint 语义（否则孤立代理项会漂移）。
//   3. Char.isWhitespace() 是 java.lang.Character.isWhitespace，不等于 JS 的 \s：
//      U+00A0 / U+2007 / U+200B / U+FEFF 在 Java 里都不是空白。这里用显式码点集合实现。
//   4. IntRange 是闭区间；TS 用 TextRange(start, endInclusive) 保留闭区间语义。
//   5. 异常类型：Kotlin require() 抛 IllegalArgumentException，索引越界抛 IndexOutOfBounds；
//      这里用 Error 表示，消息不作为行为契约（上游没有 catch 这些异常）。

/** Kotlin IntRange 的等价表示（闭区间）。 */
export class TextRange {
  readonly start: number;
  readonly endInclusive: number;

  constructor(start: number, endInclusive: number) {
    this.start = start;
    this.endInclusive = endInclusive;
  }
}

/** Kotlin data class TextProjection.Edit 的等价类型。 */
export class TextProjectionEdit {
  readonly start: number;
  readonly endExclusive: number;
  readonly length: number;
  readonly inherit: boolean;
  readonly inheritPrevious: boolean;

  constructor(start: number, endExclusive: number, length: number, inherit: boolean = true, inheritPrevious: boolean = false) {
    this.start = start;
    this.endExclusive = endExclusive;
    this.length = length;
    this.inherit = inherit;
    this.inheritPrevious = inheritPrevious;
  }
}

/** Kotlin data class TextProjection.Piece 的等价类型。 */
export class TextProjectionPiece {
  readonly start: number;
  readonly endExclusive: number;
  readonly replacementLength: number | null;
  readonly inherit: boolean;

  constructor(start: number, endExclusive: number, replacementLength: number | null = null, inherit: boolean = true) {
    this.start = start;
    this.endExclusive = endExclusive;
    this.replacementLength = replacementLength;
    this.inherit = inherit;
  }
}

/**
 * Kotlin Char.isWhitespace() 的 JVM 实际语义：
 *   Character.isWhitespace(c) || Character.isSpaceChar(c)
 * 因此 NBSP(U+00A0)、U+2007、U+202F 也算空白（Java 的 isWhitespace 单用则不算）；
 * U+200B / U+FEFF / U+0085 不算。Kotlin String.trim() 用的正是这个集合。
 */
function isKotlinWhitespace(code: number): boolean {
  return (code >= 0x0009 && code <= 0x000d) || (code >= 0x001c && code <= 0x0020) ||
    code === 0x1680 || (code >= 0x2000 && code <= 0x2006) || (code >= 0x2008 && code <= 0x200a) ||
    code === 0x2028 || code === 0x2029 || code === 0x205f || code === 0x3000 ||
    code === 0x00a0 || code === 0x2007 || code === 0x202f;
}

/** Kotlin CharArray.copyOfRange / IntArray.copyOfRange。 */
function copyOfRangeNumber(source: number[], fromIndex: number, toIndex: number): number[] {
  if (fromIndex > toIndex) {
    throw new Error("fromIndex(" + fromIndex + ") > toIndex(" + toIndex + ")");
  }
  if (fromIndex < 0 || fromIndex > source.length) {
    throw new Error("Index out of bounds: " + fromIndex);
  }
  const newSize: number = toIndex - fromIndex;
  const result: number[] = new Array<number>(newSize).fill(0);
  const copyLength: number = Math.min(source.length - fromIndex, newSize);
  for (let i = 0; i < copyLength; i++) {
    result[i] = source[fromIndex + i];
  }
  return result;
}

function copyOfRangeBoolean(source: boolean[], fromIndex: number, toIndex: number): boolean[] {
  if (fromIndex > toIndex) {
    throw new Error("fromIndex(" + fromIndex + ") > toIndex(" + toIndex + ")");
  }
  if (fromIndex < 0 || fromIndex > source.length) {
    throw new Error("Index out of bounds: " + fromIndex);
  }
  const newSize: number = toIndex - fromIndex;
  const result: boolean[] = new Array<boolean>(newSize).fill(false);
  const copyLength: number = Math.min(source.length - fromIndex, newSize);
  for (let i = 0; i < copyLength; i++) {
    result[i] = source[fromIndex + i];
  }
  return result;
}

/** Kotlin IntArray.copyInto(destination, destinationOffset, startIndex, endIndex)。 */
function copyIntoNumber(source: number[], destination: number[], destinationOffset: number, startIndex: number, endIndex: number): void {
  for (let i = startIndex; i < endIndex; i++) {
    destination[destinationOffset + (i - startIndex)] = source[i];
  }
}

function copyIntoBoolean(source: boolean[], destination: boolean[], destinationOffset: number, startIndex: number, endIndex: number): void {
  for (let i = startIndex; i < endIndex; i++) {
    destination[destinationOffset + (i - startIndex)] = source[i];
  }
}

/** Transient UTF-16 provenance. Text remains owned by the existing content pipeline. */
export class TextProjection {
  private starts: number[];
  private ends: number[];
  private inherited: boolean[];
  private originLengthValue: number;
  private monotonic: boolean | null = null;

  constructor(length: number) {
    this.starts = new Array<number>(length).fill(0);
    this.ends = new Array<number>(length).fill(0);
    this.inherited = new Array<boolean>(length).fill(true);
    for (let i = 0; i < length; i++) {
      this.starts[i] = i;
      this.ends[i] = i + 1;
    }
    this.originLengthValue = length;
  }

  /** Kotlin 私有主构造器：仅由 slice() 使用。 */
  private static fromArrays(starts: number[], ends: number[], inherited: boolean[], originLength: number): TextProjection {
    const result: TextProjection = new TextProjection(0);
    result.starts = starts;
    result.ends = ends;
    result.inherited = inherited;
    result.originLengthValue = originLength;
    result.monotonic = null;
    return result;
  }

  get length(): number {
    return this.starts.length;
  }

  get originLength(): number {
    return this.originLengthValue;
  }

  private ordered(): boolean {
    if (this.monotonic !== null) return this.monotonic;
    let result: boolean = true;
    for (let i = 1; i < this.length; i++) {
      if (this.starts[i] < this.starts[i - 1] || this.ends[i] < this.ends[i - 1]) {
        result = false;
        break;
      }
    }
    this.monotonic = result;
    return result;
  }

  private firstEndAfter(position: number): number {
    let low: number = 0;
    let high: number = this.length;
    while (low < high) {
      const middle: number = (low + high) >>> 1;
      if (this.ends[middle] <= position) low = middle + 1;
      else high = middle;
    }
    return low;
  }

  replace(start: number, endExclusive: number, length: number, inherit: boolean = true): void {
    this.replaceEdits([new TextProjectionEdit(start, endExclusive, length, inherit)]);
  }

  /** Kotlin 重载 replace(edits: List<Edit>)。 */
  replaceEdits(edits: TextProjectionEdit[]): void {
    if (edits.length === 0) return;
    let cursor: number = 0;
    const pieces: TextProjectionPiece[] = [];
    for (const edit of edits) {
      if (!(edit.start >= cursor && edit.endExclusive >= edit.start && edit.endExclusive <= this.length)) {
        throw new Error("IllegalArgumentException: invalid edit [" + edit.start + ", " + edit.endExclusive + ")");
      }
      pieces.push(new TextProjectionPiece(cursor, edit.start));
      if (edit.inheritPrevious && edit.start > 0) {
        pieces.push(new TextProjectionPiece(edit.start - 1, edit.start, edit.length, edit.inherit));
      } else {
        pieces.push(new TextProjectionPiece(edit.start, edit.endExclusive, edit.length, edit.inherit));
      }
      cursor = edit.endExclusive;
    }
    pieces.push(new TextProjectionPiece(cursor, this.length));
    this.rebuild(pieces);
  }

  rebuild(pieces: TextProjectionPiece[]): void {
    let size: number = 0;
    for (const piece of pieces) {
      size += piece.replacementLength === null ? (piece.endExclusive - piece.start) : piece.replacementLength;
    }
    const newStarts: number[] = new Array<number>(size).fill(0);
    const newEnds: number[] = new Array<number>(size).fill(0);
    const newInherited: boolean[] = new Array<boolean>(size).fill(false);
    let offset: number = 0;
    for (const piece of pieces) {
      if (!(piece.start >= 0 && piece.start <= piece.endExclusive && piece.endExclusive <= this.length)) {
        throw new Error("IllegalArgumentException: invalid piece [" + piece.start + ", " + piece.endExclusive + ")");
      }
      const count: number | null = piece.replacementLength;
      if (count === null) {
        copyIntoNumber(this.starts, newStarts, offset, piece.start, piece.endExclusive);
        copyIntoNumber(this.ends, newEnds, offset, piece.start, piece.endExclusive);
        copyIntoBoolean(this.inherited, newInherited, offset, piece.start, piece.endExclusive);
        offset += piece.endExclusive - piece.start;
      } else {
        let from: number = piece.start < this.starts.length ? this.starts[piece.start] : this.originLengthValue;
        let until: number = piece.start === piece.endExclusive ? from : this.ends[piece.endExclusive - 1];
        if (piece.start < piece.endExclusive && !this.ordered()) {
          for (let index = piece.start; index < piece.endExclusive; index++) {
            from = Math.min(from, this.starts[index]);
            until = Math.max(until, this.ends[index]);
          }
        }
        const canInherit: boolean = piece.inherit && (piece.start !== piece.endExclusive ||
          piece.start === 0 || piece.start === this.length ||
          this.ends[piece.start - 1] === this.starts[piece.start]);
        for (let n = 0; n < count; n++) {
          newStarts[offset] = from;
          newEnds[offset] = until;
          newInherited[offset] = canInherit;
          offset++;
        }
      }
    }
    this.monotonic = null;
    this.starts = newStarts;
    this.ends = newEnds;
    this.inherited = newInherited;
  }

  slice(start: number, endExclusive: number): TextProjection {
    return TextProjection.fromArrays(
      copyOfRangeNumber(this.starts, start, endExclusive),
      copyOfRangeNumber(this.ends, start, endExclusive),
      copyOfRangeBoolean(this.inherited, start, endExclusive),
      this.originLengthValue
    );
  }

  join(parts: TextProjection[], prefixLength: number = 0, separatorLength: number = 0): void {
    let totalLength: number = 0;
    for (const part of parts) totalLength += part.length;
    const size: number = prefixLength + totalLength + separatorLength * Math.max(parts.length - 1, 0);
    const a: number[] = new Array<number>(size).fill(0);
    const b: number[] = new Array<number>(size).fill(0);
    const flags: boolean[] = new Array<boolean>(size).fill(false);
    let offset: number = 0;
    for (let index = 0; index < parts.length; index++) {
      const part: TextProjection = parts[index];
      if (part.originLengthValue !== this.originLengthValue) {
        throw new Error("IllegalArgumentException: originLength mismatch");
      }
      const gap: number = index === 0 ? prefixLength : separatorLength;
      const point: number = part.starts.length > 0 ? part.starts[0] : this.originLengthValue;
      for (let n = 0; n < gap; n++) {
        a[offset] = point;
        b[offset] = point;
        offset++;
      }
      copyIntoNumber(part.starts, a, offset, 0, part.length);
      copyIntoNumber(part.ends, b, offset, 0, part.length);
      copyIntoBoolean(part.inherited, flags, offset, 0, part.length);
      offset += part.length;
    }
    this.monotonic = null;
    this.starts = a;
    this.ends = b;
    this.inherited = flags;
  }

  /** Only whitespace may differ when binding a cached transport to its original source. */
  bindWhitespace(before: string, after: string): boolean {
    if (before.length !== this.length) {
      throw new Error("IllegalArgumentException: before.length(" + before.length + ") != length(" + this.length + ")");
    }
    const pieces: TextProjectionPiece[] = [];
    let from: number = 0;
    let to: number = 0;
    while (from < before.length || to < after.length) {
      const a: number = from;
      const b: number = to;
      while (from < before.length && isKotlinWhitespace(before.charCodeAt(from))) from++;
      while (to < after.length && isKotlinWhitespace(after.charCodeAt(to))) to++;
      if (a !== from || b !== to) pieces.push(new TextProjectionPiece(a, from, to - b));
      if (from === before.length || to === after.length) {
        if (from !== before.length || to !== after.length) return false;
        break;
      }
      if (before.charCodeAt(from) !== after.charCodeAt(to)) return false;
      const begin: number = from;
      do {
        from++;
        to++;
      } while (from < before.length && to < after.length &&
        before.charCodeAt(from) === after.charCodeAt(to) && !isKotlinWhitespace(before.charCodeAt(from)));
      pieces.push(new TextProjectionPiece(begin, from));
    }
    this.rebuild(pieces);
    return true;
  }

  ranges(start: number, endExclusive: number, styling: boolean = false): TextRange[] {
    if (start >= endExclusive) return [];
    const result: TextRange[] = [];
    let run: number = -1;
    const isOrdered: boolean = this.ordered();
    const from: number = isOrdered ? this.firstEndAfter(start) : 0;
    let stop: number = from;
    for (let i = from; i < this.length; i++) {
      if (isOrdered && this.starts[i] >= endExclusive) break;
      stop = i + 1;
      const point: boolean = this.starts[i] === this.ends[i];
      const inside: boolean = this.starts[i] >= start && this.ends[i] <= endExclusive &&
        (!point || (this.starts[i] > start && this.starts[i] < endExclusive)) &&
        (!styling || this.inherited[i]);
      if (inside && run < 0) run = i;
      if (!inside && run >= 0) {
        result.push(new TextRange(run, i - 1));
        run = -1;
      }
    }
    if (run >= 0) result.push(new TextRange(run, stop - 1));
    return result;
  }

  boundary(position: number, keepDeleted: boolean = false): number | null {
    if (position === this.originLengthValue) return this.length;
    if (this.ordered()) {
      const index: number = this.firstEndAfter(position);
      if (index < this.length && this.starts[index] <= position) return index;
      return keepDeleted ? index : null;
    }
    for (let i = 0; i < this.starts.length; i++) {
      if (this.starts[i] <= position && position < this.ends[i]) return i;
      if (keepDeleted && this.starts[i] >= position) return i;
    }
    return keepDeleted ? this.length : null;
  }
}
