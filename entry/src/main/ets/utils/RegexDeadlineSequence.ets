// Kotlin 源: app/src/main/java/io/legado/app/utils/RegexDeadlineSequence.kt
//
// 差异（平台边界，README §3 边界 8）：JS 无法把自定义 charAt 的 CharSequence 传给 RegExp，
// 所以单次匹配**内部**无法按字符访问打断；这里保留 charAt 的截止时间检查（供 indexOf 循环与
// 跨匹配的粗略看门狗使用），单次病态回溯仍可能拖死线程。ArkTS 侧同样无解。

import { RegexTimeoutException } from "../exception/RegexTimeoutException";

export class RegexDeadlineSequence {
  readonly source: string;
  private readonly deadline: number;
  private readonly timeoutMillis: number;

  constructor(source: string, timeoutMillis: number) {
    this.source = source;
    this.timeoutMillis = timeoutMillis;
    this.deadline = Date.now() + timeoutMillis;
  }

  getLength(): number {
    return this.source.length;
  }

  charAt(index: number): string {
    if (Date.now() > this.deadline) {
      throw new RegexTimeoutException("正则匹配超时：表达式回溯过多，请简化表达式");
    }
    return this.source.charAt(index);
  }

  /** 每次进入/离开一次匹配时调用，等价于上游「按字符访问检查截止时间」的粗粒度版本。 */
  check(): void {
    if (Date.now() > this.deadline) {
      throw new RegexTimeoutException("正则匹配超时：表达式回溯过多，请简化表达式");
    }
  }

  toString(): string {
    return this.source;
  }
}

/** Kotlin `Char.isLowSurrogate()` */
export function isLowSurrogate(code: number): boolean {
  return code >= 0xdc00 && code <= 0xdfff;
}

/** Kotlin `Char.isHighSurrogate()` */
export function isHighSurrogate(code: number): boolean {
  return code >= 0xd800 && code <= 0xdbff;
}

/** Kotlin `String.trimEnd(vararg chars: Char)`：只去尾部给定的字符，不去空白。 */
export function trimEndChars(text: string, chars: string): string {
  let end: number = text.length;
  while (end > 0 && chars.indexOf(text.charAt(end - 1)) >= 0) {
    end -= 1;
  }
  return text.substring(0, end);
}

/** Kotlin `String.isNotBlank()`（Character.isWhitespace || isSpaceChar 的常用集合）。 */
export function isNotBlank(text: string): boolean {
  for (let i = 0; i < text.length; i++) {
    if (!isWhitespaceChar(text.charCodeAt(i))) {
      return true;
    }
  }
  return false;
}

function isWhitespaceChar(code: number): boolean {
  if (code === 0x20 || (code >= 0x09 && code <= 0x0d)) {
    return true;
  }
  if (code === 0x1c || code === 0x1d || code === 0x1e || code === 0x1f) {
    return true;
  }
  return code === 0x85 || code === 0xa0 || code === 0x1680
    || (code >= 0x2000 && code <= 0x200a)
    || code === 0x2028 || code === 0x2029 || code === 0x202f || code === 0x205f
    || code === 0x3000 || code === 0xfeff;
}

/** Kotlin `String.repeat` 的替身（ArkTS 对 String.prototype.repeat 支持不一）。 */
export function repeatText(text: string, count: number): string {
  const parts: string[] = [];
  for (let i = 0; i < count; i++) {
    parts.push(text);
  }
  return parts.join("");
}

/** Kotlin `String.replace(oldValue, newValue)`：替换**全部**字面量（JS 的 replace 只换第一个）。 */
export function replaceLiteralAll(text: string, oldValue: string, newValue: string): string {
  if (oldValue.length === 0) {
    return text;
  }
  return text.split(oldValue).join(newValue);
}

/** Kotlin `String.replace(regex, replacement)`：替换全部正则命中（JS 需要 g 标记）。 */
export function replaceRegexAll(text: string, pattern: string, replacement: string): string {
  return text.replace(new RegExp(pattern, "g"), replacement);
}
