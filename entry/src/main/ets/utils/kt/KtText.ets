/**
 * Kotlin/JVM 字符串语义的最小工具集（与 JVM 对齐，避免 JS 内建方法的偏差）。
 *
 * 上游 feature/reader/core/source 层大量使用 trim() / isBlank() / split('
')，
 * 换掉任何一个都会在边界字符上悄悄偏航：
 *   1. Kotlin String.trim() 走 Char.isWhitespace() = Character.isWhitespace(c) || Character.isSpaceChar(c)，
 *      含 U+3000/NBSP，但不含 U+200B；JS String.prototype.trim 反而不含 U+200B 也不含 U+0085，
 *      却会吞 U+FEFF。用显式码点集合才能逐字节对齐。
 *   2. Kotlin String.isBlank() 用同一套 Char.isWhitespace()。
 *   3. 逐 Char 遍历一律 charCodeAt/charAt（Kotlin Char = UTF-16 code unit），
 *      不用 for..of（那是 code point 语义，会吞孤立代理项）。
 */

/** Character.isWhitespace(c) || Character.isSpaceChar(c)。与 TextProjection.ts 的同名实现一致。 */
export function isKotlinWhitespace(code: number): boolean {
  return (code >= 0x0009 && code <= 0x000d) || (code >= 0x001c && code <= 0x0020) ||
    code === 0x1680 || (code >= 0x2000 && code <= 0x2006) || (code >= 0x2008 && code <= 0x200a) ||
    code === 0x2028 || code === 0x2029 || code === 0x205f || code === 0x3000 ||
    code === 0x00a0 || code === 0x2007 || code === 0x202f;
}

/** Kotlin String.trim()。 */
export function ktTrim(value: string): string {
  let start: number = 0;
  let end: number = value.length;
  while (start < end && isKotlinWhitespace(value.charCodeAt(start))) start++;
  while (end > start && isKotlinWhitespace(value.charCodeAt(end - 1))) end--;
  return value.substring(start, end);
}

/** Kotlin String.isBlank()。 */
export function ktIsBlank(value: string): boolean {
  for (let i = 0; i < value.length; i++) {
    if (!isKotlinWhitespace(value.charCodeAt(i))) return false;
  }
  return true;
}

/** Kotlin String.isNotEmpty() 的取反（避免误用 JS 的 `!` 真值判断）。 */
export function ktIsEmpty(value: string): boolean {
  return value.length === 0;
}

/** Kotlin Char.isHighSurrogate()。 */
export function isHighSurrogate(code: number): boolean {
  return code >= 0xd800 && code <= 0xdbff;
}

/** Kotlin Char.isLowSurrogate()。 */
export function isLowSurrogate(code: number): boolean {
  return code >= 0xdc00 && code <= 0xdfff;
}

/** Kotlin String.take(n)：n <= 0 返回空串，n 超出长度返回自身。 */
export function ktTake(value: string, n: number): string {
  if (n <= 0) return "";
  if (n >= value.length) return value;
  return value.substring(0, n);
}

/** Kotlin String.substring(start)：越界抛 StringIndexOutOfBoundsException。 */
export function ktSubstringFrom(value: string, start: number): string {
  if (start < 0 || start > value.length) {
    throw new Error("StringIndexOutOfBoundsException: begin " + start + ", end " + value.length + ", length " + value.length);
  }
  return value.substring(start);
}

/** Kotlin String.indexOf(Char, fromIndex)；找不到返回 -1（与 JS 一致，单列出来避免误用）。 */
export function ktIndexOfFrom(value: string, ch: string, fromIndex: number): number {
  return value.indexOf(ch, fromIndex);
}
