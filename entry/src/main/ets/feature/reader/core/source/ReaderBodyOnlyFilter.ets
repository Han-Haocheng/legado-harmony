/**
 * Kotlin 源: feature/reader/core/source/ReaderBodyOnlyFilter.kt（135 行）
 *
 * 「仅显示正文」折叠器：把阅读器**不以文字呈现**的片段换成占位标记（〔图片1〕/〔富文本2〕/〔分页3〕），
 * 供正文编辑弹层使用。判据与 ReaderChapterSourceParser 完全一致，否则会藏掉用户真正读到的字。
 *
 * 逐行对齐要点：
 *   - scan 的行走法（lineStart <= text.length，末尾空行也会被扫一次）必须保留：
 *     它决定行尾 \n 之后那次迭代是否产生 span。
 *   - adaptSpecialStyle 关闭时只折叠 <img>，[newpage] / <usehtml> 按字面文字显示。
 *   - reassemble 在标记缺失时把剩余原文顺序插回（最坏位置漂移，不丢内容）。
 *   - toBodyOnlyOffset 只统计「已扫过的 span」，而且 hidden 部分按 rawOffset 截断。
 */

import { AppPattern } from "../../../../constant/AppPattern";
import { findAllMatches } from "../../../../utils/kt/KtRegex";
import { ktTrim } from "../../../../utils/kt/KtText";

const USE_HTML_START: string = "<usehtml>";
const USE_HTML_END: string = "</usehtml>";
const PAGE_BREAK: string = "[newpage]";

/** Kotlin enum Kind(val label: String)。 */
export interface ReaderBodyOnlyFilterKindValue {
  readonly name: "Image" | "Html" | "PageBreak";
  readonly label: string;
}

export interface ReaderBodyOnlyFilterKindMap {
  readonly Image: ReaderBodyOnlyFilterKindValue;
  readonly Html: ReaderBodyOnlyFilterKindValue;
  readonly PageBreak: ReaderBodyOnlyFilterKindValue;
}

export const ReaderBodyOnlyFilterKind: ReaderBodyOnlyFilterKindMap = {
  Image: { name: "Image", label: "图片" },
  Html: { name: "Html", label: "富文本" },
  PageBreak: { name: "PageBreak", label: "分页" },
};

export interface ReaderBodyOnlyFilterHiddenSpanOptions {
  index: number;
  start: number;
  end: number;
  raw: string;
  kind: ReaderBodyOnlyFilterKindValue;
}

/** 一段被折叠的原文。index 从 1 开始，标记里带序号。 */
export class ReaderBodyOnlyFilterHiddenSpan {
  readonly index: number;
  readonly start: number;
  readonly end: number;
  readonly raw: string;
  readonly kind: ReaderBodyOnlyFilterKindValue;

  constructor(options: ReaderBodyOnlyFilterHiddenSpanOptions) {
    this.index = options.index;
    this.start = options.start;
    this.end = options.end;
    this.raw = options.raw;
    this.kind = options.kind;
  }

  get marker(): string {
    return "〔" + this.kind.label + this.index + "〕";
  }
}

/** Kotlin object ReaderBodyOnlyFilter：用类的静态方法承载单例。 */
export class ReaderBodyOnlyFilter {
  /**
   * 按出现顺序扫描全部非正文片段（toBodyOnly / reassemble 共用同一份结果）。
   */
  static scan(text: string, adaptSpecialStyle: boolean = true): ReaderBodyOnlyFilterHiddenSpan[] {
    const spans: ReaderBodyOnlyFilterHiddenSpan[] = [];
    let lineStart: number = 0;
    while (lineStart <= text.length) {
      const found: number = text.indexOf("\n", lineStart);
      const lineEnd: number = found < 0 ? text.length : found;
      const line: string = text.substring(lineStart, lineEnd);
      const trimmed: string = ktTrim(line);
      if (adaptSpecialStyle && trimmed === PAGE_BREAK) {
        spans.push(ReaderBodyOnlyFilter.makeSpan(spans.length, lineStart, lineEnd, line, ReaderBodyOnlyFilterKind.PageBreak));
      } else if (adaptSpecialStyle && trimmed.startsWith(USE_HTML_START) && trimmed.endsWith(USE_HTML_END)) {
        spans.push(ReaderBodyOnlyFilter.makeSpan(spans.length, lineStart, lineEnd, line, ReaderBodyOnlyFilterKind.Html));
      } else {
        for (const match of findAllMatches(AppPattern.imgPattern, line)) {
          spans.push(ReaderBodyOnlyFilter.makeSpan(
            spans.length,
            lineStart + match.index,
            lineStart + match.index + match[0].length,
            match[0],
            ReaderBodyOnlyFilterKind.Image,
          ));
        }
      }
      if (lineEnd >= text.length) break;
      lineStart = lineEnd + 1;
    }
    return spans;
  }

  /** 把 spans 换成占位标记；spans 必须由同一份 text 扫描得到。 */
  static toBodyOnly(
    text: string,
    spans: ReaderBodyOnlyFilterHiddenSpan[] | null = null,
  ): string {
    const target: ReaderBodyOnlyFilterHiddenSpan[] = spans === null ? ReaderBodyOnlyFilter.scan(text) : spans;
    if (target.length === 0) return text;
    let out: string = "";
    let cursor: number = 0;
    for (const span of target) {
      if (span.start < cursor || span.end > text.length) continue;
      out += text.substring(cursor, span.start);
      out += span.marker;
      cursor = span.end;
    }
    if (cursor < text.length) out += text.substring(cursor);
    return out;
  }

  /** 按标记出现顺序把原始片段插回 bodyOnlyText；标记缺失时顺序插回，不丢内容。 */
  static reassemble(bodyOnlyText: string, spans: ReaderBodyOnlyFilterHiddenSpan[]): string {
    if (spans.length === 0) return bodyOnlyText;
    let out: string = "";
    let cursor: number = 0;
    for (const span of spans) {
      const found: number = bodyOnlyText.indexOf(span.marker, cursor);
      const at: number = found >= 0 ? found : bodyOnlyText.length;
      out += bodyOnlyText.substring(cursor, at);
      out += span.raw;
      cursor = found >= 0 ? at + span.marker.length : bodyOnlyText.length;
    }
    if (cursor < bodyOnlyText.length) out += bodyOnlyText.substring(cursor);
    return out;
  }

  /** 原文光标位置 → 折叠后文本的光标位置（折叠掉的字符换成标记长度）。 */
  static toBodyOnlyOffset(rawOffset: number, spans: ReaderBodyOnlyFilterHiddenSpan[]): number {
    let offset: number = rawOffset;
    for (const span of spans) {
      if (span.start >= rawOffset) break;
      const hidden: number = Math.max(Math.min(span.end, rawOffset) - span.start, 0);
      offset += span.marker.length - hidden;
    }
    return Math.max(offset, 0);
  }

  /** Kotlin: private fun span(index, start, end, raw, kind) = HiddenSpan(index + 1, ...)。 */
  private static makeSpan(
    index: number,
    start: number,
    end: number,
    raw: string,
    kind: ReaderBodyOnlyFilterKindValue,
  ): ReaderBodyOnlyFilterHiddenSpan {
    return new ReaderBodyOnlyFilterHiddenSpan({ index: index + 1, start: start, end: end, raw: raw, kind: kind });
  }
}
