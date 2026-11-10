/**
 * Kotlin 源: feature/reader/core/semantic/ReaderSemanticLocation.kt（41 行）
 *
 * Body coordinates are UTF-16 code units; ranges are [start, endExclusive).
 * 逐方法与 Kotlin 对齐；Java 的 String.regionMatches 用 startsWith(other, at) 等价替代。
 */

import { isHighSurrogate, isLowSurrogate } from "../../../../utils/kt/KtText";

/** Kotlin data class SemanticRange（init 里 require(start >= 0 && endExclusive >= start)）。 */
export class SemanticRange {
  readonly start: number;
  readonly endExclusive: number;

  constructor(start: number, endExclusive: number) {
    if (!(start >= 0 && endExclusive >= start)) {
      throw new Error("IllegalArgumentException: Failed requirement.");
    }
    this.start = start;
    this.endExclusive = endExclusive;
  }
}

/** Kotlin object ReaderSemanticLocation。 */
export class ReaderSemanticLocation {
  /** Kotlin: offset in 0..text.length && 不切在代理对中间。 */
  static isValidOffset(text: string, offset: number): boolean {
    return offset >= 0 && offset <= text.length && !(offset > 0 && offset < text.length &&
      isHighSurrogate(text.charCodeAt(offset - 1)) && isLowSurrogate(text.charCodeAt(offset)));
  }

  static validateRange(text: string, range: SemanticRange): boolean {
    return ReaderSemanticLocation.isValidOffset(text, range.start) &&
      ReaderSemanticLocation.isValidOffset(text, range.endExclusive);
  }

  static matchesAt(
    text: string,
    position: number,
    expected: string,
    before: string = "",
    after: string = "",
  ): boolean {
    // Kotlin: text.regionMatches(position, expected, 0, expected.length) —— 越界返回 false，
    // JS 的 startsWith(..., at) 越界同样返回 false，语义一致。
    return expected.length > 0 && ReaderSemanticLocation.isValidOffset(text, position) &&
      expected.length <= text.length - position &&
      ReaderSemanticLocation.isValidOffset(text, position + expected.length) &&
      text.startsWith(expected, position) &&
      (before.length === 0 || (position >= before.length && text.startsWith(before, position - before.length))) &&
      (after.length === 0 || text.startsWith(after, position + expected.length));
  }

  /** A page snippet may surround the stored position; only a unique occurrence is evidence. */
  static matchesContainingText(text: string, position: number, expected: string): boolean {
    if (expected.length === 0 || ReaderSemanticLocation.isBlankText(expected) ||
      !ReaderSemanticLocation.isValidOffset(text, position)) return false;
    const start: number = text.indexOf(expected);
    return start >= 0 && ReaderSemanticLocation.matchesAt(text, start, expected) &&
      position >= start && position < start + expected.length &&
      text.indexOf(expected, start + 1) < 0;
  }

  /** Range correction only; this does not establish the identity of the target text. */
  static clampOffset(text: string, position: number): number {
    const clamped: number = Math.min(Math.max(position, 0), text.length);
    return ReaderSemanticLocation.isValidOffset(text, clamped) ? clamped : clamped - 1;
  }

  /** Kotlin String.isBlank()（仅用于 matchesContainingText 的 before/after 判空分支）。 */
  private static isBlankText(value: string): boolean {
    for (let i = 0; i < value.length; i++) {
      const code: number = value.charCodeAt(i);
      const white: boolean = (code >= 0x0009 && code <= 0x000d) || (code >= 0x001c && code <= 0x0020) ||
        code === 0x1680 || (code >= 0x2000 && code <= 0x2006) || (code >= 0x2008 && code <= 0x200a) ||
        code === 0x2028 || code === 0x2029 || code === 0x205f || code === 0x3000 ||
        code === 0x00a0 || code === 0x2007 || code === 0x202f;
      if (!white) return false;
    }
    return true;
  }
}
