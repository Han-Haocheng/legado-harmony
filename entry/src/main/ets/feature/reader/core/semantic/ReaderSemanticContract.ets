/**
 * Kotlin 源: feature/reader/core/semantic/ReaderSemanticContract.kt（82 行）
 *
 * Validates existing projections, without parsing, repairing or owning chapter content.
 * 逐行对齐：when(block) 的分支顺序、previousEnd 的推进规则、Violation 文本全部保持原样。
 * Kotlin 的 buildList 用数组 push；maxOfOrNull 用显式循环。
 */

import type { ReaderChapterInlineSource, ReaderChapterSource, ReaderChapterSourceBlock } from "../source/ReaderChapterSource";
import { ReaderSemanticLocation } from "./ReaderSemanticLocation";

/** Kotlin data class ReaderSemanticContract.Violation。 */
export class ReaderSemanticViolation {
  readonly position: number;
  readonly message: string;

  constructor(position: number, message: string) {
    this.position = position;
    this.message = message;
  }
}

/** Kotlin object ReaderSemanticContract。 */
export class ReaderSemanticContract {
  static readonly IMAGE_CHAR: string = "\uFFFC";
  static readonly PARAGRAPH_BREAK: string = "\n";

  static validate(source: ReaderChapterSource): ReaderSemanticViolation[] {
    const violations: ReaderSemanticViolation[] = [];
    const text: string = source.semanticContent;
    if (source.characterCount !== text.length) {
      violations.push(new ReaderSemanticViolation(0, "characterCount differs from semantic length"));
    }
    let previousEnd: number = 0;
    for (const block of source.blocks) {
      if (block.kind === "Text" && block.isTitle) continue;
      const pos: number = block.chapterPosition;
      if (!ReaderSemanticLocation.isValidOffset(text, pos) || pos < previousEnd) {
        violations.push(new ReaderSemanticViolation(pos, "Invalid or unordered block offset"));
      }
      if (block.kind === "Paragraph") {
        for (const violation of ReaderSemanticContract.validateInlines(text, block.items)) {
          violations.push(violation);
        }
        let precedes: boolean = false;
        for (const item of block.items) {
          if (item.chapterPosition < pos) precedes = true;
        }
        if (precedes) violations.push(new ReaderSemanticViolation(pos, "Inline precedes its paragraph"));
      } else if (block.kind === "Text") {
        if (!ReaderSemanticLocation.matchesAt(text, pos, block.value)) {
          violations.push(new ReaderSemanticViolation(pos, "Text differs from semantic content"));
        }
      } else if (block.kind === "Image") {
        if (!(pos < text.length && text.charAt(pos) === ReaderSemanticContract.IMAGE_CHAR)) {
          violations.push(new ReaderSemanticViolation(pos, "Image placeholder missing"));
        }
      } else if (block.kind === "Html") {
        if (block.semanticLength < 0 || block.semanticLength > text.length - pos ||
          !ReaderSemanticLocation.isValidOffset(text, pos + block.semanticLength)) {
          violations.push(new ReaderSemanticViolation(pos, "Invalid HTML extent"));
        }
      } else if (block.kind === "PageBreak") {
        // Unit
      }
      if (block.kind === "Text") {
        previousEnd = pos + block.value.length;
      } else if (block.kind === "Image") {
        previousEnd = pos + 1;
      } else if (block.kind === "Html") {
        previousEnd = pos + block.semanticLength;
      } else if (block.kind === "Paragraph") {
        let max: number | null = null;
        for (const item of block.items) {
          const end: number = item.chapterPosition + ReaderSemanticContract.inlineLength(item);
          if (max === null || end > max) max = end;
        }
        previousEnd = max === null ? pos : max;
      } else if (block.kind === "PageBreak") {
        previousEnd = pos;
      }
    }
    return violations;
  }

  private static inlineLength(item: ReaderChapterInlineSource): number {
    if (item.kind === "Text") return item.value.length;
    if (item.kind === "Image" || item.kind === "BlankLine") return 1;
    return 0;
  }

  /** [origin] is the chapter offset of an independently projected HTML fragment. */
  static validateInlines(
    text: string,
    items: ReaderChapterInlineSource[],
    origin: number = 0,
  ): ReaderSemanticViolation[] {
    const violations: ReaderSemanticViolation[] = [];
    let previousEnd: number = 0;
    for (const item of items) {
      const pos: number = item.chapterPosition - origin;
      if (!ReaderSemanticLocation.isValidOffset(text, pos) || pos < previousEnd) {
        violations.push(new ReaderSemanticViolation(item.chapterPosition, "Invalid or overlapping inline offset"));
      }
      let expected: string = "";
      if (item.kind === "Text") expected = item.value;
      else if (item.kind === "Image") expected = ReaderSemanticContract.IMAGE_CHAR;
      else if (item.kind === "BlankLine") expected = ReaderSemanticContract.PARAGRAPH_BREAK;
      else expected = "";
      if (expected.length > 0 && !ReaderSemanticLocation.matchesAt(text, pos, expected)) {
        violations.push(new ReaderSemanticViolation(item.chapterPosition, "Inline differs from semantic content"));
      }
      previousEnd = pos + expected.length;
    }
    return violations;
  }
}
