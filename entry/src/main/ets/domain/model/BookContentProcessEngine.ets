/**
 * BookContentProcessEngine —— 上游 domain/model/BookContentProcessEngine.kt（209 行）逐项复刻。
 *
 * 形态差异：
 *  - `object BookContentProcessEngine` -> 全静态方法类；
 *  - 嵌套 `data class ApplyResult` -> 顶层 `BookContentProcessApplyResult`（ArkTS 无嵌套类）；
 *  - Kotlin IntRange -> domain/model/TextProjection.ets 的 TextRange（闭区间）；内部区间用
 *    ProcessTextRange（start, endExclusive）承载；
 *  - GSON.fromJsonObject<TextProcessAnchor|TextProcessAction> -> JSON.parse + 缺字段默认值（B 档局部替身）；
 *  - BookContentProcess.STATUS_ACTIVE / STAGE_CONTENT / KIND_USER_UNDERLINE / KIND_USER_HIGHLIGHT：
 *    产品实体未导出这些常量，按字面量 + 上游锚使用。
 */
import { BookContentProcess } from '../../data/entities/BookContentProcess';
import { TextProcessAction, TextProcessAnchor } from './BookContentProcessModels';
import { TextRange } from './TextProjection';

/** 上游 BookContentProcess.STATUS_ACTIVE */
const PROCESS_STATUS_ACTIVE: number = 1;
/** 上游 BookContentProcess.STAGE_CONTENT */
const PROCESS_STAGE_CONTENT: string = 'content';
/** 上游 BookContentProcess.KIND_USER_UNDERLINE */
const PROCESS_KIND_USER_UNDERLINE: string = 'user_underline';
/** 上游 BookContentProcess.KIND_USER_HIGHLIGHT */
const PROCESS_KIND_USER_HIGHLIGHT: string = 'user_highlight';

/** anchorJson 的读入形状：字段可缺，按缺字段默认值兜底。 */
interface AnchorReadShape {
  chapterIndex?: number;
  chapterPosition?: number | null;
  selectedText?: string;
  contextBefore?: string;
  contextAfter?: string;
  normalizedTextHash?: string;
}

/** actionJson 的读入形状。 */
interface ActionReadShape {
  type?: string;
  replacement?: string | null;
  text?: string | null;
}

/** 上游 BookContentProcessEngine.ApplyResult（嵌套 data class，顶层化）。 */
export class BookContentProcessApplyResult {
  readonly text: string;
  readonly effectiveProcesses: BookContentProcess[];

  constructor(text: string, effectiveProcesses: BookContentProcess[]) {
    this.text = text;
    this.effectiveProcesses = effectiveProcesses;
  }
}

class ProcessTextRange {
  readonly start: number;
  readonly endExclusive: number;

  constructor(start: number, endExclusive: number) {
    this.start = start;
    this.endExclusive = endExclusive;
  }
}

class NormalizedText {
  readonly text: string;
  readonly sourceIndices: number[];

  constructor(text: string, sourceIndices: number[]) {
    this.text = text;
    this.sourceIndices = sourceIndices;
  }
}

export class BookContentProcessEngine {
  /**
   * 上游 apply(content, processes) 与 internal apply(content, processes, onReplace) 合并为带可选回调的同名入口。
   * 顺序应用 replace / delete / insert_before / insert_after，并收集 effectiveProcesses。
   */
  static apply(content: string, processes: BookContentProcess[],
    onReplace: ((start: number, end: number, replacement: string) => void) | null = null): BookContentProcessApplyResult {
    if (content.length === 0 || processes.length === 0) {
      return new BookContentProcessApplyResult(content, []);
    }
    let output: string = content;
    const effectiveProcesses: BookContentProcess[] = [];
    for (const process of processes) {
      if (!(process.enabled && process.status === PROCESS_STATUS_ACTIVE
        && process.stage === PROCESS_STAGE_CONTENT)) {
        continue;
      }
      if (process.kind === PROCESS_KIND_USER_UNDERLINE || process.kind === PROCESS_KIND_USER_HIGHLIGHT) {
        // Resolve against the final semantic body in the style mapper, after all edits.
        const anchor = BookContentProcessEngine.parseAnchor(process.anchorJson);
        if (anchor === null) {
          continue;
        }
        if (BookContentProcessEngine.hasNonWhitespace(anchor.selectedText)
          && (output.indexOf('<usehtml>') >= 0
            || BookContentProcessEngine.findTargetRange(output, anchor) !== null)) {
          effectiveProcesses.push(process);
        }
        continue;
      }
      const anchor = BookContentProcessEngine.parseAnchor(process.anchorJson);
      if (anchor === null) {
        continue;
      }
      const action = BookContentProcessEngine.parseAction(process.actionJson);
      if (action === null) {
        continue;
      }
      const range = BookContentProcessEngine.findTargetRange(output, anchor);
      if (range === null) {
        continue;
      }
      let next: string = output;
      if (action.type === TextProcessAction.TYPE_REPLACE) {
        next = BookContentProcessEngine.replaceRange(output, range.start, range.endExclusive,
          BookContentProcessEngine.normalizeProcessText(action.replacement === null ? '' : action.replacement));
      } else if (action.type === TextProcessAction.TYPE_DELETE) {
        next = BookContentProcessEngine.replaceRange(output, range.start, range.endExclusive, '');
      } else if (action.type === TextProcessAction.TYPE_INSERT_BEFORE) {
        next = BookContentProcessEngine.replaceRange(output, range.start, range.start,
          BookContentProcessEngine.normalizeProcessText(action.text === null ? '' : action.text));
      } else if (action.type === TextProcessAction.TYPE_INSERT_AFTER) {
        next = BookContentProcessEngine.replaceRange(output, range.endExclusive, range.endExclusive,
          BookContentProcessEngine.normalizeProcessText(action.text === null ? '' : action.text));
      }
      if (next !== output) {
        if (onReplace !== null) {
          const start: number = action.type === TextProcessAction.TYPE_INSERT_AFTER
            ? range.endExclusive : range.start;
          const end: number = (action.type === TextProcessAction.TYPE_INSERT_BEFORE
            || action.type === TextProcessAction.TYPE_INSERT_AFTER) ? start : range.endExclusive;
          const count: number = next.length - output.length + end - start;
          onReplace(start, end, next.substring(start, start + count));
        }
        output = next;
        effectiveProcesses.push(process);
      }
    }
    return new BookContentProcessApplyResult(output, effectiveProcesses);
  }

  /**
   * 在给定正文里解析锚点对应的字符区间，供渲染层把用户划线/高亮应用到该区间。
   * 容错：按文本匹配 + 就近章节位置取最近命中，跨空白归一化。
   */
  static resolveRange(content: string, anchor: TextProcessAnchor): TextRange | null {
    const range = BookContentProcessEngine.findTargetRange(content, anchor);
    if (range === null) {
      return null;
    }
    return new TextRange(range.start, range.endExclusive - 1);
  }

  static normalizeProcessText(text: string): string {
    const lines: string[] = BookContentProcessEngine.splitLines(text);
    const trimmed: string[] = [];
    for (const line of lines) {
      trimmed.push(BookContentProcessEngine.trimWhere(line));
    }
    return BookContentProcessEngine.trimWhitespace(trimmed.join('\n'));
  }

  private static findTargetRange(content: string, anchor: TextProcessAnchor): ProcessTextRange | null {
    const raw: string[] = [anchor.selectedText, BookContentProcessEngine.normalizeProcessText(anchor.selectedText)];
    const candidates: string[] = [];
    for (const item of raw) {
      const trimmed: string = BookContentProcessEngine.trimWhitespace(item);
      if (trimmed.length > 0 && candidates.indexOf(trimmed) < 0) {
        candidates.push(trimmed);
      }
    }
    const approximatePosition: number = anchor.chapterPosition === null ? 0 : anchor.chapterPosition;
    for (const candidate of candidates) {
      const start = BookContentProcessEngine.findClosestOccurrence(content, candidate, approximatePosition);
      if (start >= 0) {
        return new ProcessTextRange(start, start + candidate.length);
      }
    }
    const normalizedContent = BookContentProcessEngine.normalizeForMatching(content);
    for (const candidate of candidates) {
      const normalizedCandidate = BookContentProcessEngine.normalizeForMatching(candidate).text;
      if (normalizedCandidate.length === 0) {
        continue;
      }
      const range = BookContentProcessEngine.findClosestNormalizedOccurrence(
        normalizedContent, normalizedCandidate, approximatePosition);
      if (range !== null) {
        return range;
      }
    }
    return null;
  }

  private static normalizeForMatching(text: string): NormalizedText {
    let normalized: string = '';
    const sourceIndices: number[] = [];
    for (let index = 0; index < text.length; index++) {
      const code: number = text.charCodeAt(index);
      if (!BookContentProcessEngine.isProcessWhitespace(code)) {
        normalized += text.charAt(index);
        sourceIndices.push(index);
      }
    }
    return new NormalizedText(normalized, sourceIndices);
  }

  /** Kotlin Char.isProcessWhitespace(): isWhitespace() || this == '　' */
  private static isProcessWhitespace(code: number): boolean {
    return BookContentProcessEngine.isWhitespace(code) || code === 0x3000;
  }

  /**
   * Kotlin Char.isWhitespace() 的 JVM 实际语义：Character.isWhitespace(c) || Character.isSpaceChar(c)；
   * 因此 NBSP(U+00A0)、U+2007、U+202F 也算空白，U+200B / U+FEFF / U+0085 不算（与 TextProjection.ets 同口径）。
   */
  private static isWhitespace(code: number): boolean {
    return (code >= 0x0009 && code <= 0x000d) || (code >= 0x001c && code <= 0x0020)
      || code === 0x1680 || (code >= 0x2000 && code <= 0x2006) || (code >= 0x2008 && code <= 0x200a)
      || code === 0x2028 || code === 0x2029 || code === 0x205f || code === 0x3000
      || code === 0x00a0 || code === 0x2007 || code === 0x202f;
  }

  /** Kotlin String.isNotBlank(): 存在任一非空白字符。 */
  private static hasNonWhitespace(text: string): boolean {
    for (let i = 0; i < text.length; i++) {
      if (!BookContentProcessEngine.isWhitespace(text.charCodeAt(i))) {
        return true;
      }
    }
    return false;
  }

  private static findClosestNormalizedOccurrence(normalizedContent: NormalizedText,
    normalizedSelectedText: string, approximatePosition: number): ProcessTextRange | null {
    let match = normalizedContent.text.indexOf(normalizedSelectedText);
    if (match < 0) {
      return null;
    }
    let closestStart: number = normalizedContent.sourceIndices[match];
    let closestEnd: number = normalizedContent.sourceIndices[match + normalizedSelectedText.length - 1] + 1;
    let closestDistance: number = Math.abs(closestStart - approximatePosition);
    while (match >= 0) {
      const sourceStart: number = normalizedContent.sourceIndices[match];
      const distance: number = Math.abs(sourceStart - approximatePosition);
      if (distance < closestDistance) {
        closestStart = sourceStart;
        closestEnd = normalizedContent.sourceIndices[match + normalizedSelectedText.length - 1] + 1;
        closestDistance = distance;
      }
      match = normalizedContent.text.indexOf(normalizedSelectedText, match + 1);
    }
    return new ProcessTextRange(closestStart, closestEnd);
  }

  private static findClosestOccurrence(content: string, selectedText: string, approximatePosition: number): number {
    let match = content.indexOf(selectedText);
    if (match < 0) {
      return -1;
    }
    let closest: number = match;
    let closestDistance: number = Math.abs(match - approximatePosition);
    while (match >= 0) {
      const distance: number = Math.abs(match - approximatePosition);
      if (distance < closestDistance) {
        closest = match;
        closestDistance = distance;
      }
      match = content.indexOf(selectedText, match + 1);
    }
    return closest;
  }

  /** Kotlin String.lines()：按 \r\n、\n、\r 切行。 */
  private static splitLines(text: string): string[] {
    const result: string[] = [];
    let current: string = '';
    let index: number = 0;
    while (index < text.length) {
      const ch: string = text.charAt(index);
      if (ch === '\r') {
        result.push(current);
        current = '';
        index += (index + 1 < text.length && text.charAt(index + 1) === '\n') ? 2 : 1;
      } else if (ch === '\n') {
        result.push(current);
        current = '';
        index += 1;
      } else {
        current += ch;
        index += 1;
      }
    }
    result.push(current);
    return result;
  }

  /** 上游行内 trim { it.code <= 0x20 || it == '　' }。 */
  private static trimWhere(text: string): string {
    let start: number = 0;
    let end: number = text.length;
    while (start < end && BookContentProcessEngine.isProcessTrimChar(text.charCodeAt(start))) {
      start += 1;
    }
    while (end > start && BookContentProcessEngine.isProcessTrimChar(text.charCodeAt(end - 1))) {
      end -= 1;
    }
    return text.substring(start, end);
  }

  private static isProcessTrimChar(code: number): boolean {
    return code <= 0x20 || code === 0x3000;
  }

  /** Kotlin String.trim()：按 Char.isWhitespace 去掉两端空白。 */
  private static trimWhitespace(text: string): string {
    let start: number = 0;
    let end: number = text.length;
    while (start < end && BookContentProcessEngine.isWhitespace(text.charCodeAt(start))) {
      start += 1;
    }
    while (end > start && BookContentProcessEngine.isWhitespace(text.charCodeAt(end - 1))) {
      end -= 1;
    }
    return text.substring(start, end);
  }

  private static replaceRange(text: string, start: number, endExclusive: number, replacement: string): string {
    return text.substring(0, start) + replacement + text.substring(endExclusive);
  }

  /** 上游 GSON.fromJsonObject<TextProcessAnchor>(json).getOrNull() 的本端等价（解析失败 -> null）。 */
  private static parseAnchor(json: string | null): TextProcessAnchor | null {
    if (json === null) {
      return null;
    }
    try {
      const raw: AnchorReadShape = JSON.parse(json) as AnchorReadShape;
      if (raw === null || typeof raw !== 'object') {
        return null;
      }
      return new TextProcessAnchor(
        raw.chapterIndex === undefined ? 0 : raw.chapterIndex,
        raw.selectedText === undefined ? '' : raw.selectedText,
        raw.normalizedTextHash === undefined ? '' : raw.normalizedTextHash,
        raw.chapterPosition === undefined || raw.chapterPosition === null ? null : raw.chapterPosition,
        raw.contextBefore === undefined ? '' : raw.contextBefore,
        raw.contextAfter === undefined ? '' : raw.contextAfter,
      );
    } catch (err) {
      return null;
    }
  }

  /** 上游 GSON.fromJsonObject<TextProcessAction>(json).getOrNull() 的本端等价（解析失败 -> null）。 */
  private static parseAction(json: string | null): TextProcessAction | null {
    if (json === null) {
      return null;
    }
    try {
      const raw: ActionReadShape = JSON.parse(json) as ActionReadShape;
      if (raw === null || typeof raw !== 'object') {
        return null;
      }
      return new TextProcessAction(
        raw.type === undefined ? '' : raw.type,
        raw.replacement === undefined ? null : raw.replacement,
        raw.text === undefined ? null : raw.text,
      );
    } catch (err) {
      return null;
    }
  }
}
