// 上游 Kotlin 标准库 / 工具类的最小等价物。
//
// 语义对齐（都是 Kotlin/JVM 与 JS 的真实差异，逐条按 JVM 行为实现）：
//   1. Char.isWhitespace() = Character.isWhitespace(c) || Character.isSpaceChar(c)：
//      含 U+00A0/U+2007/U+202F/U+3000，不含 U+FEFF/U+200B/U+0085。JS 的 trim()/\s 正好相反。
//   2. String.isBlank() 逐 UTF-16 单元判定（不是逐码点）。
//   3. substringAfter：找不到分隔符返回原串。
//   4. \s 的正则方言：Java \s = [ \t\n\x0B\f\r]；JS \s 还含 U+3000/U+00A0 等，故 padRegex 显式展开。
//   5. MD5：JVM MessageDigest("MD5") 的 UTF-8 取字节 + 小写十六进制，孤立代理项写 '?'。
//   6. wordCountFormat：words * 1.0f 先按 float32 取整，再 /10000.0，DecimalFormat("#.#") 默认 HALF_EVEN。

import { utf8Encode } from "../../utils/Charsets";

/** 上游 EmptyFileException（继承 NoStackTraceException，这里只保留同名类型与 message）。 */
export class EmptyFileException extends Error {
  constructor(msg: string) {
    super(msg);
    this.name = "EmptyFileException";
  }
}

/** Java NullPointerException 的等价物（对应 Kotlin 的 !!）。 */
export class NullPointerException extends Error {
  constructor(msg: string) {
    super(msg);
    this.name = "NullPointerException";
  }
}

/** java.util.regex.Matcher 一次命中的等价物：range.first / range.last / value。 */
export class KMatch {
  readonly value: string;
  readonly start: number;
  readonly endInclusive: number;

  constructor(value: string, start: number, endInclusive: number) {
    this.value = value;
    this.start = start;
    this.endInclusive = endInclusive;
  }
}

/** kotlin.text.Regex 的最小等价物（findAll / containsMatchIn / pattern）。 */
export class KRegex {
  readonly pattern: string;
  private readonly flags: string;
  private readonly re: RegExp;

  constructor(pattern: string, flags: string = "") {
    this.pattern = pattern;
    this.flags = flags;
    this.re = new RegExp(pattern, flags);
  }

  findAll(input: string): KMatch[] {
    const global = new RegExp(this.pattern, this.flags + "g");
    const out: KMatch[] = [];
    let m: RegExpExecArray | null = global.exec(input);
    while (m !== null) {
      out.push(new KMatch(m[0], m.index, m.index + m[0].length - 1));
      if (m[0].length === 0) {
        global.lastIndex++;
      }
      m = global.exec(input);
    }
    return out;
  }

  containsMatchIn(input: string): boolean {
    this.re.lastIndex = 0;
    const found = this.re.test(input);
    this.re.lastIndex = 0;
    return found;
  }
}

/** java.io.InputStream（只实现 TextFile 用到的 read/skip/available/close）。 */
export class InputStream {
  private readonly data: Uint8Array;
  private pos: number;

  constructor(data: Uint8Array) {
    this.data = data;
    this.pos = 0;
  }

  /** Java 语义：len == 0 返回 0；EOF 返回 -1。 */
  read(buf: Uint8Array, off: number = 0, len: number = buf.length - off): number {
    if (len === 0) {
      return 0;
    }
    if (this.pos >= this.data.length) {
      return -1;
    }
    const n = Math.min(len, this.data.length - this.pos);
    buf.set(this.data.subarray(this.pos, this.pos + n), off);
    this.pos += n;
    return n;
  }

  skip(n: number): number {
    const k = Math.min(n, this.data.length - this.pos);
    if (k <= 0) {
      return 0;
    }
    this.pos += k;
    return k;
  }

  available(): number {
    return this.data.length - this.pos;
  }

  close(): void {
    // no-op
  }
}

function isWhitespaceCodeUnit(c: number): boolean {
  if (c === 0x09 || c === 0x0a || c === 0x0b || c === 0x0c || c === 0x0d) {
    return true;
  }
  if (c >= 0x1c && c <= 0x1f) {
    return true;
  }
  if (c === 0x20 || c === 0xa0 || c === 0x1680) {
    return true;
  }
  if (c >= 0x2000 && c <= 0x200a) {
    return true;
  }
  if (c === 0x2028 || c === 0x2029 || c === 0x202f || c === 0x205f || c === 0x3000) {
    return true;
  }
  return false;
}

/** CharSequence.isBlank() */
export function isBlank(s: string): boolean {
  for (let i = 0; i < s.length; i++) {
    if (!isWhitespaceCodeUnit(s.charCodeAt(i))) {
      return false;
    }
  }
  return true;
}

/** String?.isNullOrBlank() */
export function isNullOrBlank(s: string | null): boolean {
  return s === null || isBlank(s);
}

/** String.substringAfter(delimiter) */
export function substringAfter(s: string, delimiter: string): string {
  const idx = s.indexOf(delimiter);
  if (idx < 0) {
    return s;
  }
  return s.substring(idx + delimiter.length);
}

/** StringUtils.wordCountFormat(words: Int) */
export function wordCountFormat(words: number): string {
  let wordsS = "";
  if (words > 0) {
    if (words > 10000) {
      wordsS = formatWordCount(Math.fround(words) / 10000) + "万字";
    } else {
      wordsS = words.toString() + "字";
    }
  }
  return wordsS;
}

/** DecimalFormat("#.#")：最多 1 位小数、HALF_EVEN、无分组、locale 无关。 */
function formatWordCount(v: number): string {
  const scaled = v * 10;
  const lower = Math.floor(scaled);
  const frac = scaled - lower;
  let n: number;
  if (frac > 0.5) {
    n = lower + 1;
  } else if (frac < 0.5) {
    n = lower;
  } else {
    n = lower % 2 === 0 ? lower : lower + 1;
  }
  const whole = Math.floor(n / 10);
  const digit = n % 10;
  return digit === 0 ? whole.toString() : whole.toString() + "." + digit.toString();
}

const MD5_S: number[] = [
  7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22,
  5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20,
  4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23,
  6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21,
];

function buildMd5K(): number[] {
  const k: number[] = [];
  for (let i = 0; i < 64; i++) {
    k.push(Math.floor(Math.abs(Math.sin(i + 1)) * 4294967296));
  }
  return k;
}

// ArkTS 禁 function expression，用具名函数替代原来的 IIFE
const MD5_K: number[] = buildMd5K();

function hexLE(v: number): string {
  let s = "";
  for (let i = 0; i < 4; i++) {
    const b = (v >>> (i * 8)) & 0xff;
    s += (b < 16 ? "0" : "") + b.toString(16);
  }
  return s;
}

/** RFC 1321 MD5，输出小写十六进制。 */
export function md5Hex(input: Uint8Array): string {
  const len = input.length;
  const totalLen = (((len + 8) >>> 6) + 1) * 64;
  const padded = new Uint8Array(totalLen);
  padded.set(input);
  padded[len] = 0x80;
  const view = new DataView(padded.buffer);
  view.setUint32(totalLen - 8, (len * 8) >>> 0, true);
  view.setUint32(totalLen - 4, Math.floor(len / 536870912), true);

  let a0 = 0x67452301;
  let b0 = 0xefcdab89;
  let c0 = 0x98badcfe;
  let d0 = 0x10325476;
  const m: number[] = new Array<number>(16);
  for (let off = 0; off < totalLen; off += 64) {
    for (let j = 0; j < 16; j++) {
      m[j] = view.getUint32(off + j * 4, true);
    }
    let a = a0;
    let b = b0;
    let c = c0;
    let d = d0;
    for (let i = 0; i < 64; i++) {
      let f: number;
      let g: number;
      if (i < 16) {
        f = (b & c) | (~b & d);
        g = i;
      } else if (i < 32) {
        f = (d & b) | (~d & c);
        g = (5 * i + 1) % 16;
      } else if (i < 48) {
        f = b ^ c ^ d;
        g = (3 * i + 5) % 16;
      } else {
        f = c ^ (b | ~d);
        g = (7 * i) % 16;
      }
      f = (f + a + MD5_K[i] + m[g]) >>> 0;
      a = d;
      d = c;
      c = b;
      const shift = MD5_S[i];
      b = (b + ((f << shift) | (f >>> (32 - shift)))) >>> 0;
    }
    a0 = (a0 + a) >>> 0;
    b0 = (b0 + b) >>> 0;
    c0 = (c0 + c) >>> 0;
    d0 = (d0 + d) >>> 0;
  }
  return hexLE(a0) + hexLE(b0) + hexLE(c0) + hexLE(d0);
}

/** MD5Utils.md5Encode16：小写十六进制 MD5 的 substring(8, 24)。 */
export function md5Encode16(str: string): string {
  return md5Hex(utf8Encode(str)).substring(8, 24);
}

/** Utf8BomUtils.hasBom */
export function hasBom(bytes: Uint8Array): boolean {
  return (bytes.length > 3
    && bytes[0] === 0xef
    && bytes[1] === 0xbb
    && bytes[2] === 0xbf);
}
