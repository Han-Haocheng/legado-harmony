// 上游 Kotlin 标准库 / 工具类在 JS 下的等价实现。
//
// 语义对齐（Kotlin/JVM 与 JS 的真实差异，逐条按 JVM 行为实现）：
//   1. String.isBlank()：逐 UTF-16 单元判定 Character.isWhitespace || isSpaceChar
//      （含 U+00A0/U+2007/U+202F/U+3000，不含 U+FEFF/U+200B/U+0085）；JS trimKey 口径不同。
//   2. String.trim { it <= ' ' }：去掉两端 code <= 0x20 的字符（不是 Unicode 空白）。
//   3. String.contains(other, ignoreCase = true)：Java regionMatches 的逐字符
//      toUpperCase/toLowerCase 比较（不是整串 toLowerCase 后 includes）。
//   4. String.endsWith(suffix, ignoreCase = true)：同上逐字符比较。
//   5. String.substringBeforeLast / substringAfterLast(分隔符, 缺省值)。
//   6. String.replace(Regex, "")：替换全部匹配；String.replace(字面量, "")：替换全部字面量。
//   7. Kotlin Regex.matches：整串匹配（AppPattern 里已显式补 ^...$）。
//   8. ConvertUtils.formatFileSize：Math.log10 分组 + DecimalFormat("#.##") HALF_EVEN。
//   9. AlphanumComparator：数字块按长度再逐位比较，非数字块按 String.compareTo（UTF-16 码元）。
//  10. String.lowercase() = lowercase(Locale.ROOT)；这里用 toLowerCase()（ASCII/CJK 一致）。

/**
 * Kotlin Char.isWhitespace() = Character.isWhitespace(c) || Character.isSpaceChar(c)。
 * 并集（逐条按 JDK 定义展开）：'\t'..'\r'、0x1C..0x1F、0x20、0x00A0、0x1680、
 * 0x2000..0x200A、0x2028、0x2029、0x202F、0x205F、0x3000。
 * 不含 0x0085（NEL）、0x200B（ZWSP）、0xFEFF（BOM）。
 */
function isJavaWhitespace(ch: number): boolean {
  if (ch >= 0x09 && ch <= 0x0d) return true;
  if (ch >= 0x1c && ch <= 0x20) return true;
  if (ch === 0x00a0 || ch === 0x1680) return true;
  if (ch >= 0x2000 && ch <= 0x200a) return true;
  if (ch === 0x2028 || ch === 0x2029) return true;
  if (ch === 0x202f || ch === 0x205f || ch === 0x3000) return true;
  return false;
}

export function isBlank(value: string): boolean {
  for (let i = 0; i < value.length; i++) {
    if (!isJavaWhitespace(value.charCodeAt(i))) return false;
  }
  return true;
}

export function isNullOrBlank(value: string | null): boolean {
  return value === null || isBlank(value);
}

/** String.trim { it <= ' ' } */
export function trimControl(value: string): string {
  let start = 0;
  let end = value.length;
  while (start < end && value.charCodeAt(start) <= 0x20) start++;
  while (end > start && value.charCodeAt(end - 1) <= 0x20) end--;
  return value.substring(start, end);
}

/** String.trim()（Java）：去掉两端 code <= 0x20 的字符 */
export function trimJava(value: string): string {
  return trimControl(value);
}

function charEqualsIgnoreCase(a: number, b: number): boolean {
  if (a === b) return true;
  const ua = upperChar(a);
  const ub = upperChar(b);
  if (ua === ub) return true;
  return lowerChar(a) === lowerChar(b);
}

function upperChar(ch: number): number {
  const s = String.fromCharCode(ch).toUpperCase();
  return s.length === 1 ? s.charCodeAt(0) : ch;
}

function lowerChar(ch: number): number {
  const s = String.fromCharCode(ch).toLowerCase();
  return s.length === 1 ? s.charCodeAt(0) : ch;
}

/** String.contains(other, ignoreCase = true)：逐起始位置做 Java regionMatches */
export function containsIgnoreCase(value: string, other: string): boolean {
  if (other.length === 0) return true;
  const max = value.length - other.length;
  for (let i = 0; i <= max; i++) {
    if (regionMatchesIgnoreCase(value, i, other)) return true;
  }
  return false;
}

function regionMatchesIgnoreCase(value: string, offset: number, other: string): boolean {
  for (let i = 0; i < other.length; i++) {
    if (!charEqualsIgnoreCase(value.charCodeAt(offset + i), other.charCodeAt(i))) return false;
  }
  return true;
}

/** String.endsWith(suffix, ignoreCase = true) */
export function endsWithIgnoreCase(value: string, suffix: string): boolean {
  const offset = value.length - suffix.length;
  if (offset < 0) return false;
  return regionMatchesIgnoreCase(value, offset, suffix);
}

/** String.substringBeforeLast(分隔符) */
export function substringBeforeLast(value: string, delimiter: string): string {
  const index = value.lastIndexOf(delimiter);
  return index < 0 ? value : value.substring(0, index);
}

/** String.substringAfterLast(分隔符, 缺省值) */
export function substringAfterLast(value: string, delimiter: string, missing: string): string {
  const index = value.lastIndexOf(delimiter);
  return index < 0 ? missing : value.substring(index + delimiter.length);
}

/** String.replace(Regex, 替换串)：替换全部匹配 */
export function replaceAllRegex(value: string, regex: RegExp, replacement: string): string {
  const flags = regex.flags.indexOf("g") >= 0 ? regex.flags : regex.flags + "g";
  return value.replace(new RegExp(regex.source, flags), replacement);
}

/** String.replace(字面量, 替换串)：替换全部字面量出现 */
export function replaceAllLiteral(value: string, from: string, to: string): string {
  if (from.length === 0) return value;
  return value.split(from).join(to);
}

/** Kotlin Regex.find 的首个命中：返回 groupValues（下标 0 = 整段），无命中返回 null */
export function findGroupValues(regex: RegExp, value: string): string[] | null {
  const match = regex.exec(value);
  if (match === null) return null;
  const groups: string[] = [];
  for (let i = 0; i < match.length; i++) {
    const group = match[i];
    groups.push(group === undefined ? "" : group);
  }
  return groups;
}

/** Regex.matches：整串匹配（调用方传入的正则已带 ^...$） */
export function matchesRegex(regex: RegExp, value: string): boolean {
  return regex.test(value);
}

/** kotlin.text.splitNotBlank(vararg delimiter) */
export function splitNotBlank(value: string, delimiters: string[]): string[] {
  let parts: string[] = [value];
  for (let d = 0; d < delimiters.length; d++) {
    const delimiter = delimiters[d];
    const next: string[] = [];
    for (let i = 0; i < parts.length; i++) {
      const pieces = parts[i].split(delimiter);
      for (let j = 0; j < pieces.length; j++) next.push(pieces[j]);
    }
    parts = next;
  }
  const result: string[] = [];
  for (let i = 0; i < parts.length; i++) {
    const trimmed = trimJava(parts[i]);
    if (!isBlank(trimmed)) result.push(trimmed);
  }
  return result;
}

/** kotlin.collections.distinct()：保持首次出现顺序 */
export function distinctStrings(values: string[]): string[] {
  const seen = new Set<string>();
  const result: string[] = [];
  for (let i = 0; i < values.length; i++) {
    if (!seen.has(values[i])) {
      seen.add(values[i]);
      result.push(values[i]);
    }
  }
  return result;
}

/**
 * DecimalFormat("#.##")：最少 0 位、最多 2 位小数，HALF_EVEN（Java 默认 RoundingMode）。
 * 定义域与 golden 一致：x = 字节数 / 1024^digitGroups，量级 < 2^40，x*100 在 double 内可精确表示。
 */
export function formatHash2(x: number): string {
  if (x === 0) return "0";
  const negative = x < 0;
  const value = negative ? -x : x;
  const scaled = value * 100;
  const floorValue = Math.floor(scaled);
  const fraction = scaled - floorValue;
  let rounded: number;
  if (fraction > 0.5) {
    rounded = floorValue + 1;
  } else if (fraction < 0.5) {
    rounded = floorValue;
  } else {
    rounded = floorValue % 2 === 0 ? floorValue : floorValue + 1;
  }
  const intPart = Math.floor(rounded / 100);
  const fracPart = rounded % 100;
  let text = String(intPart);
  if (fracPart !== 0) {
    let frac = fracPart < 10 ? "0" + String(fracPart) : String(fracPart);
    while (frac.length > 0 && frac.charAt(frac.length - 1) === "0") {
      frac = frac.substring(0, frac.length - 1);
    }
    text = text + "." + frac;
  }
  return negative ? "-" + text : text;
}

/** 上游 utils/ConvertExtensions.kt 的 ConvertUtils.formatFileSize（逐行对照） */
export function formatFileSize(length: number): string {
  if (length <= 0) return "0";
  const units: string[] = ["b", "kb", "M", "G", "T"];
  const digitGroups = Math.trunc(Math.log10(length) / Math.log10(1024.0));
  return formatHash2(length / Math.pow(1024.0, digitGroups)) + " " + units[digitGroups];
}

function isDigitChar(ch: string): boolean {
  return ch >= "0" && ch <= "9";
}

/** String.compareTo：逐 UTF-16 码元比较，长度差兜底 */
function compareStrings(a: string, b: string): number {
  const length = Math.min(a.length, b.length);
  for (let i = 0; i < length; i++) {
    const diff = a.charCodeAt(i) - b.charCodeAt(i);
    if (diff !== 0) return diff;
  }
  return a.length - b.length;
}

function getChunk(value: string, length: number, marker: number): string {
  let current = marker;
  const chunk: string[] = [];
  let ch = value.charAt(current);
  chunk.push(ch);
  current++;
  if (isDigitChar(ch)) {
    while (current < length) {
      ch = value.charAt(current);
      if (!isDigitChar(ch)) break;
      chunk.push(ch);
      current++;
    }
  } else {
    while (current < length) {
      ch = value.charAt(current);
      if (isDigitChar(ch)) break;
      chunk.push(ch);
      current++;
    }
  }
  return chunk.join("");
}

/** 上游 utils/AlphanumComparator.kt（逐行对照） */
export class AlphanumComparator {
  static compare(s1: string, s2: string): number {
    let thisMarker = 0;
    let thatMarker = 0;
    const s1Length = s1.length;
    const s2Length = s2.length;

    while (thisMarker < s1Length && thatMarker < s2Length) {
      const thisChunk = getChunk(s1, s1Length, thisMarker);
      thisMarker += thisChunk.length;

      const thatChunk = getChunk(s2, s2Length, thatMarker);
      thatMarker += thatChunk.length;

      let result: number;
      if (isDigitChar(thisChunk.charAt(0)) && isDigitChar(thatChunk.charAt(0))) {
        const thisChunkLength = thisChunk.length;
        result = thisChunkLength - thatChunk.length;
        if (result === 0) {
          for (let i = 0; i < thisChunkLength; i++) {
            result = thisChunk.charCodeAt(i) - thatChunk.charCodeAt(i);
            if (result !== 0) return result;
          }
        }
      } else {
        result = compareStrings(thisChunk, thatChunk);
      }

      if (result !== 0) return result;
    }

    return s1Length - s2Length;
  }

  private constructor() {}
}

/** 供 ArkTS 侧当作 Comparator<String> 使用 */
export function compareAlphanum(s1: string, s2: string): number {
  return AlphanumComparator.compare(s1, s2);
}
