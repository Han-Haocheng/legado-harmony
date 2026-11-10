/**
 * Kotlin 源: feature/reader/core/cast/CastMarkers.kt（267 行）
 *
 * 多角色分配标记 `<<角色名（声音池）>>` 的生成 / 查找 / 抹除。
 * ReaderChapterSource 用 injectParagraph + CastQuoteTracker（注入侧），
 * ReaderLocalPresentation 用 findMarkers（测量侧的 safeCut 边界）。
 *
 * 逐行对齐要点：
 *   - CastQuoteTracker 是**章级共享**的，feed 顺序与 ordinal 推进必须与测量侧一致；
 *     嵌套开引号入栈但不占 ordinal（只有深度 0 的开引号才算锚点）。
 *   - CloseOnlyQuotes 的「一路弹栈」分支不能省，否则一个漏掉的半边引号会让整章只剩第一条胶囊。
 *   - stripKeepingOffsets 的还原表是按「引擎下标 → 正文下标」算的，删标记不能改正文偏移。
 */

import { CastSyntax, CastSyntaxHolder } from "./CastSyntax";
import { findAllMatches, replaceAllBy } from "../../../../utils/kt/KtRegex";
import { ktTrim, ktIsBlank } from "../../../../utils/kt/KtText";

/** Kotlin data class CastMarkers.Match（标记在段内的出现）。 */
export interface CastMarkerMatchOptions {
  start: number;
  end: number;
  raw: string;
  name: string;
  voicePoolLabel: string;
}

export class CastMarkerMatch {
  readonly start: number;
  readonly end: number;
  readonly raw: string;
  readonly name: string;
  readonly voicePoolLabel: string;

  constructor(options: CastMarkerMatchOptions) {
    this.start = options.start;
    this.end = options.end;
    this.raw = options.raw;
    this.name = options.name;
    this.voicePoolLabel = options.voicePoolLabel;
  }
}

/** Kotlin data class CastMarkers.Parsed。 */
export interface CastMarkersParsed {
  name: string;
  voicePoolLabel: string;
}

/** Kotlin data class CastQuoteTracker.ClosedSpan（一段锚点对话）。 */
export interface CastQuoteTrackerClosedSpanOptions {
  ordinal: number;
  start: number;
  endExclusive: number;
}

export class CastQuoteTrackerClosedSpan {
  readonly ordinal: number;
  readonly start: number;
  readonly endExclusive: number;

  constructor(options: CastQuoteTrackerClosedSpanOptions) {
    this.ordinal = options.ordinal;
    this.start = options.start;
    this.endExclusive = options.endExclusive;
  }
}

/** Kotlin private class CastMarkers.Frame（一个还没闭合的引号）。 */
class CastQuoteFrame {
  readonly close: string;
  readonly ordinal: number;
  readonly openAt: number;

  constructor(close: string, ordinal: number, openAt: number) {
    this.close = close;
    this.ordinal = ordinal;
    this.openAt = openAt;
  }
}

/**
 * 章级「分配锚点引号」跟踪器：注入侧与测量侧各持一个实例、喂同一字符流、同规则。
 */
export class CastQuoteTracker {
  private readonly stack: CastQuoteFrame[] = [];
  private nextOrdinal: number = 0;
  private position: number = 0;
  private lastCastOrdinalValue: number = -1;
  private lastClosedSpanValue: CastQuoteTrackerClosedSpan | null = null;

  /** 最近一次命中的锚点 ordinal（仅 feed 返回 true 后有效）。 */
  get lastCastOrdinal(): number {
    return this.lastCastOrdinalValue;
  }

  /**
   * 已经喂进去多少个字符。跟踪器是章级共享的，lastClosedSpan 的下标因此是整章的；
   * 一段一段喂的调用方要先记下进段前的这个数，再减回去才能落回本段字符串。
   */
  get fedCharacters(): number {
    return this.position;
  }

  /** 本次 feed 是否刚好闭合了一段锚点对话（每次 feed 重置，仅返回后有效）。 */
  get lastClosedSpan(): CastQuoteTrackerClosedSpan | null {
    return this.lastClosedSpanValue;
  }

  feed(ch: string): boolean {
    this.lastClosedSpanValue = null;
    const at: number = this.position++;
    const top: CastQuoteFrame | null = this.stack.length > 0 ? this.stack[this.stack.length - 1] : null;
    if (top !== null && ch === top.close) {
      this.stack.pop();
      if (top.ordinal >= 0) {
        this.lastClosedSpanValue = new CastQuoteTrackerClosedSpan({
          ordinal: top.ordinal, start: top.openAt, endExclusive: at + 1,
        });
      }
      return false;
    }
    if (CastMarkers.CloseOnlyQuotes.has(ch)) {
      let depth: number = -1;
      for (let i = this.stack.length - 1; i >= 0; i--) {
        if (this.stack[i].close === ch) {
          depth = i;
          break;
        }
      }
      if (depth >= 0) {
        while (this.stack.length > depth + 1) this.stack.pop();
        const frame: CastQuoteFrame = this.stack.pop() as CastQuoteFrame;
        if (frame.ordinal >= 0) {
          this.lastClosedSpanValue = new CastQuoteTrackerClosedSpan({
            ordinal: frame.ordinal, start: frame.openAt, endExclusive: at + 1,
          });
        }
      }
      return false;
    }
    for (const pair of CastMarkers.QuotePairs) {
      if (ch === pair[0]) {
        const numbered: boolean = this.stack.length === 0;
        this.stack.push(new CastQuoteFrame(pair[1], numbered ? this.nextOrdinal : -1, at));
        if (numbered) {
          this.lastCastOrdinalValue = this.nextOrdinal;
          this.nextOrdinal++;
          return true;
        }
        return false;
      }
    }
    return false;
  }
}

/**
 * 送进引擎的那一句：文本 + 把引擎回传的下标换回正文绝对下标的 storedOf。
 */
export class CastMarkersSpoken {
  readonly text: string;
  private readonly storedEnd: number;
  private readonly map: (index: number) => number;

  constructor(text: string, storedEnd: number, map: (index: number) => number) {
    this.text = text;
    this.storedEnd = storedEnd;
    this.map = map;
  }

  /** 原样送给引擎（标记不删）：两份下标天然一致。Kotlin companion passThrough。 */
  static passThrough(text: string, base: number = 0): CastMarkersSpoken {
    return new CastMarkersSpoken(
      text,
      base + text.length,
      (index: number): number => Math.min(Math.max(base + index, base), base + text.length),
    );
  }

  /** 引擎回传的下标 → 正文（含标记）的绝对下标。 */
  storedOf(spokenIndex: number): number {
    return Math.min(Math.max(this.map(spokenIndex), 0), this.storedEnd);
  }
}

/** Kotlin object CastMarkers：用类的静态方法承载单例。 */
export class CastMarkers {
  /** 当前生效的符号配置；名字里禁止出现的字符由它定义。 */
  private static get syntax(): CastSyntax {
    return CastSyntaxHolder.current;
  }

  /** 成对引号表（与朗读分段器一致）：开 → 闭。不参与用户配置。 */
  static readonly QuotePairs: string[][] = [
    ["“", "”"], ["‘", "’"], ["「", "」"], ["『", "』"], ["\"", "\""], ["'", "'"],
  ];

  /** 只当闭符号、从不作开符号的那几个引号。 */
  static readonly CloseOnlyQuotes: Set<string> = CastMarkers.buildCloseOnlyQuotes();

  /** QuotePairs 里「单引号」那一类的开字符（弯单引号与直单引号）。 */
  static readonly SingleQuoteOpens: Set<string> = new Set<string>(["‘", "'"]);

  private static buildCloseOnlyQuotes(): Set<string> {
    const closes: Set<string> = new Set<string>();
    const opens: Set<string> = new Set<string>();
    for (const pair of CastMarkers.QuotePairs) {
      closes.add(pair[1]);
      opens.add(pair[0]);
    }
    const result: Set<string> = new Set<string>();
    for (const close of closes) {
      if (!opens.has(close)) result.add(close);
    }
    return result;
  }

  /** 名字合法性（弹层输入与标记语法双重约束）。 */
  static isValidName(name: string): boolean {
    return CastMarkers.syntax.isValidName(name);
  }

  /** 已分配标记全文；名字非法返回 null。 */
  static markerText(characterName: string, voicePoolLabel: string): string | null {
    return CastMarkers.syntax.markerText(characterName, voicePoolLabel);
  }

  /** 胶囊显示标签：`名字（池）`。 */
  static labelOf(characterName: string, voicePoolLabel: string): string {
    return CastMarkers.syntax.labelOf(characterName, voicePoolLabel);
  }

  /**
   * 朗读侧：把标记换成**等长**空格，偏移量不变。
   */
  static blank(text: string): string {
    return replaceAllBy(CastMarkers.syntax.markerRegex, text, (match: string): string => {
      let out: string = "";
      for (let i = 0; i < match.length; i++) out += " ";
      return out;
    });
  }

  /** 整段删掉标记：只在偏移已经用完、马上要发声或上屏的最后一步用。 */
  static strip(text: string): string {
    return CastMarkers.stripKeepingOffsets(text).text;
  }

  /**
   * 去掉标记的那一句 + **引擎下标 → 正文下标**的还原表。
   */
  static stripKeepingOffsets(text: string, base: number = 0): CastMarkersSpoken {
    const markers: number[][] = [];
    for (const match of findAllMatches(CastMarkers.syntax.markerRegex, text)) {
      markers.push([match.index, match.index + match[0].length]);
    }
    if (markers.length === 0) {
      return new CastMarkersSpoken(
        text,
        base + text.length,
        (index: number): number => Math.min(Math.max(base + index, base), base + text.length),
      );
    }
    let stripped: string = "";
    let cursor: number = 0;
    for (const range of markers) {
      stripped += text.substring(cursor, range[0]);
      cursor = range[1];
    }
    stripped += text.substring(cursor);
    const spokenLength: number = stripped.length;
    const storedEnd: number = base + text.length;
    return new CastMarkersSpoken(stripped, storedEnd, (index: number): number => {
      const spoken: number = Math.min(Math.max(index, 0), spokenLength);
      let removed: number = 0;
      for (const range of markers) {
        // 引擎下标落在这一段标记之前：它前面删掉的字符数就是 removed
        if (spoken < range[0] - removed) break;
        removed += range[1] - range[0];
      }
      return Math.min(Math.max(base + spoken + removed, base), storedEnd);
    });
  }

  /** 段内标记出现位置（绝对偏移由调用方补）。 */
  static markerRanges(text: string): number[][] {
    const result: number[][] = [];
    for (const match of findAllMatches(CastMarkers.syntax.markerRegex, text)) {
      result.push([match.index, match.index + match[0].length]);
    }
    return result;
  }

  /** 从标记原文或 `名字（池）` 标签解析。 */
  static parse(text: string): CastMarkersParsed | null {
    const parsed = CastMarkers.syntax.parse(text);
    if (parsed === null) return null;
    return { name: parsed.name, voicePoolLabel: parsed.voicePoolLabel };
  }

  static findMarkers(paragraph: string): CastMarkerMatch[] {
    const result: CastMarkerMatch[] = [];
    for (const match of findAllMatches(CastMarkers.syntax.markerRegex, paragraph)) {
      const group2: string = match[2] === undefined ? "" : match[2];
      const group3: string = match[3] === undefined ? "" : match[3];
      result.push(new CastMarkerMatch({
        start: match.index,
        end: match.index + match[0].length,
        raw: match[0],
        name: ktTrim(match[1] === undefined ? "" : match[1]),
        voicePoolLabel: ktTrim(ktIsBlank(group2) ? group3 : group2),
      }));
    }
    return result;
  }

  /**
   * 把已分配标记注入一个段落的可见文本：锚点开引号后插 assignmentLabels 命中的标记
   * （未命中不插，由测量侧就地合成占位胶囊）。tracker 章级共享、每段都要喂。
   */
  static injectParagraph(
    paragraph: string,
    tracker: CastQuoteTracker,
    assignmentLabels: Map<number, string>,
    onInsert: ((offset: number, count: number) => void) | null = null,
  ): string {
    if (paragraph.length === 0 || assignmentLabels.size === 0) {
      // 即使没有分配也要推进 tracker，保持与测量侧序号一致
      if (assignmentLabels.size === 0) {
        for (let i = 0; i < paragraph.length; i++) tracker.feed(paragraph.charAt(i));
      }
      return paragraph;
    }
    let out: string = "";
    for (let index = 0; index < paragraph.length; index++) {
      const ch: string = paragraph.charAt(index);
      out += ch;
      if (tracker.feed(ch)) {
        const label: string | undefined = assignmentLabels.get(tracker.lastCastOrdinal);
        if (label !== undefined) {
          out += label;
          if (onInsert !== null) onInsert(index + 1, label.length);
        }
      }
    }
    return out;
  }
}
