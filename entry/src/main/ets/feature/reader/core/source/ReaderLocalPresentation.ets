/**
 * Kotlin 源: feature/reader/core/source/ReaderLocalPresentation.kt（152 行）
 *
 * 本地书籍的「版面呈现」：样式区间、段几何、线与空段、锚点。它不是业务正文——
 * bind/remap 只做坐标搬迁，搬不动就返回 null（宁可丢呈现，也不能让章节文本失败）。
 *
 * 平台依赖评估：本文件**不碰 Android**（没有 Bitmap / Drawable / Typeface / Context），
 * 只依赖 TextProjection、ReaderSemanticLocation、CastMarkers、以及 layout 包里的两个纯类型。
 * 因此可 100% 翻译；真正碰 Android 的是 layout/ReaderChapterBlockMeasurer（本批不做）。
 *
 * 逐行对齐要点：
 *   - remapOrNull 的两处 offset 合法性检查（first 与 last+1）不能省，否则会切在代理对中间。
 *   - merged span 的合并条件必须是「首尾相接且 style 结构相等」，且默认样式 span 直接丢弃。
 *   - applyTo 的 hintCursor / spanCursor 是**跨 block 单调推进**的游标，不能每块重置。
 *   - safeCut 用 markers 上的二分查找挡住把 intext 切断在多角色标记内部。
 */

import { TextProjection } from "../../../../domain/model/TextProjection";
import type { TextRange } from "../../../../domain/model/TextProjection";
import { CastMarkers } from "../cast/CastMarkers";
import type { CastMarkerMatch } from "../cast/CastMarkers";
import { IllegalStateException } from "../../../../utils/kt/KtErrors";
import { ReaderSemanticLocation } from "../semantic/ReaderSemanticLocation";
import {
  ReaderChapterInlineSourceText,
  ReaderChapterSourceBlockParagraph,
  ReaderInlineSourceStyle,
} from "./ReaderChapterSource";
import type {
  ReaderChapterInlineSource,
  ReaderChapterSource,
  ReaderChapterSourceBlock,
} from "./ReaderChapterSource";
import { ReaderParagraphDecorationKind } from "../layout/ParagraphDecoration";
import type { ReaderParagraphDecoration } from "../layout/ParagraphDecoration";
import type { ReaderTextAlignmentValue } from "../layout/ReaderPaginator";

// ---------------------------------------------------------------------------
// ReaderLocalPresentation.Span
// ---------------------------------------------------------------------------

export interface ReaderLocalPresentationSpanOptions {
  start: number;
  endExclusive: number;
  style: ReaderInlineSourceStyle;
}

export interface ReaderLocalPresentationSpanPatch {
  start?: number;
  endExclusive?: number;
  style?: ReaderInlineSourceStyle;
}

/** Kotlin data class ReaderLocalPresentation.Span。 */
export class ReaderLocalPresentationSpan {
  readonly start: number;
  readonly endExclusive: number;
  readonly style: ReaderInlineSourceStyle;

  constructor(options: ReaderLocalPresentationSpanOptions) {
    this.start = options.start;
    this.endExclusive = options.endExclusive;
    this.style = options.style;
  }

  copy(patch: ReaderLocalPresentationSpanPatch): ReaderLocalPresentationSpan {
    return new ReaderLocalPresentationSpan({
      start: patch.start ?? this.start,
      endExclusive: patch.endExclusive ?? this.endExclusive,
      style: patch.style ?? this.style,
    });
  }
}

// ---------------------------------------------------------------------------
// ReaderLocalPresentation.Paragraph
// ---------------------------------------------------------------------------

export interface ReaderLocalPresentationParagraphOptions {
  start: number;
  endExclusive: number;
  /** // F32: Kotlin Float */
  firstMargin: number;
  /** // F32: Kotlin Float */
  restMargin: number;
  alignment: ReaderTextAlignmentValue | null;
  decorations: ReaderParagraphDecoration[];
  preserveBodyIndent: boolean;
  rule?: boolean;
  blankLine?: boolean;
  listItemKey?: number | null;
}

export interface ReaderLocalPresentationParagraphPatch {
  start?: number;
  endExclusive?: number;
  /** // F32: Kotlin Float */
  firstMargin?: number;
  /** // F32: Kotlin Float */
  restMargin?: number;
  alignment?: ReaderTextAlignmentValue | null;
  decorations?: ReaderParagraphDecoration[];
  preserveBodyIndent?: boolean;
  rule?: boolean;
  blankLine?: boolean;
  listItemKey?: number | null;
}

/** Geometry uses the parser's neutral 10px font and is scaled only while measuring. */
export class ReaderLocalPresentationParagraph {
  readonly start: number;
  readonly endExclusive: number;
  /** // F32: Kotlin Float */
  readonly firstMargin: number;
  /** // F32: Kotlin Float */
  readonly restMargin: number;
  readonly alignment: ReaderTextAlignmentValue | null;
  readonly decorations: ReaderParagraphDecoration[];
  readonly preserveBodyIndent: boolean;
  readonly rule: boolean;
  readonly blankLine: boolean;
  readonly listItemKey: number | null;

  constructor(options: ReaderLocalPresentationParagraphOptions) {
    this.start = options.start;
    this.endExclusive = options.endExclusive;
    this.firstMargin = options.firstMargin;
    this.restMargin = options.restMargin;
    this.alignment = options.alignment;
    this.decorations = options.decorations;
    this.preserveBodyIndent = options.preserveBodyIndent;
    this.rule = options.rule ?? false;
    this.blankLine = options.blankLine ?? false;
    this.listItemKey = options.listItemKey !== undefined ? options.listItemKey : null;
  }

  copy(patch: ReaderLocalPresentationParagraphPatch): ReaderLocalPresentationParagraph {
    return new ReaderLocalPresentationParagraph({
      start: patch.start ?? this.start,
      endExclusive: patch.endExclusive ?? this.endExclusive,
      firstMargin: patch.firstMargin ?? this.firstMargin,
      restMargin: patch.restMargin ?? this.restMargin,
      alignment: patch.alignment !== undefined ? patch.alignment : this.alignment,
      decorations: patch.decorations ?? this.decorations,
      preserveBodyIndent: patch.preserveBodyIndent ?? this.preserveBodyIndent,
      rule: patch.rule ?? this.rule,
      blankLine: patch.blankLine ?? this.blankLine,
      listItemKey: patch.listItemKey !== undefined ? patch.listItemKey : this.listItemKey,
    });
  }
}

// ---------------------------------------------------------------------------
// ReaderLocalPresentation
// ---------------------------------------------------------------------------

export interface ReaderLocalPresentationOptions {
  content: string;
  spans: ReaderLocalPresentationSpan[];
  paragraphs: ReaderLocalPresentationParagraph[];
  rules: number[];
  anchors: Map<string, number>;
  chapterStartAnchors?: Set<string>;
}

export interface ReaderLocalPresentationPatch {
  content?: string;
  spans?: ReaderLocalPresentationSpan[];
  paragraphs?: ReaderLocalPresentationParagraph[];
  rules?: number[];
  anchors?: Map<string, number>;
  chapterStartAnchors?: Set<string>;
}

/** Appearance ranges follow the actual text mutations; they never define business text. */
export class ReaderLocalPresentation {
  readonly content: string;
  readonly spans: ReaderLocalPresentationSpan[];
  readonly paragraphs: ReaderLocalPresentationParagraph[];
  readonly rules: number[];
  readonly anchors: Map<string, number>;
  readonly chapterStartAnchors: Set<string>;

  constructor(options: ReaderLocalPresentationOptions) {
    this.content = options.content;
    this.spans = options.spans;
    this.paragraphs = options.paragraphs;
    this.rules = options.rules;
    this.anchors = options.anchors;
    this.chapterStartAnchors = options.chapterStartAnchors === undefined ? new Set<string>() : options.chapterStartAnchors;
  }

  copy(patch: ReaderLocalPresentationPatch): ReaderLocalPresentation {
    return new ReaderLocalPresentation({
      content: patch.content ?? this.content,
      spans: patch.spans ?? this.spans,
      paragraphs: patch.paragraphs ?? this.paragraphs,
      rules: patch.rules ?? this.rules,
      anchors: patch.anchors ?? this.anchors,
      chapterStartAnchors: patch.chapterStartAnchors ?? this.chapterStartAnchors,
    });
  }

  bind(text: string): ReaderLocalPresentation | null {
    if (text === this.content) return this;
    const projection: TextProjection = new TextProjection(this.content.length);
    if (projection.bindWhitespace(this.content, text)) {
      return this.remapOrNull(projection, text, true);
    }
    return null;
  }

  /**
   * Optional presentation must never fail the authoritative chapter text: a projection that no
   * longer matches is dropped (returns null) instead of throwing inside the content pipeline.
   */
  remapOrNull(
    projection: TextProjection,
    text: string,
    keepDeletedAnchors: boolean = false,
  ): ReaderLocalPresentation | null {
    if (projection.originLength !== this.content.length || projection.length !== text.length) return null;
    const mappedSpans: ReaderLocalPresentationSpan[] = [];
    for (const span of this.spans) {
      const ranges: TextRange[] = projection.ranges(span.start, span.endExclusive, true);
      for (const range of ranges) {
        if (!ReaderSemanticLocation.isValidOffset(text, range.start)) continue;
        if (!ReaderSemanticLocation.isValidOffset(text, range.endInclusive + 1)) continue;
        mappedSpans.push(new ReaderLocalPresentationSpan({
          start: range.start,
          endExclusive: range.endInclusive + 1,
          style: span.style,
        }));
      }
    }
    mappedSpans.sort((a: ReaderLocalPresentationSpan, b: ReaderLocalPresentationSpan): number => a.start - b.start);
    const merged: ReaderLocalPresentationSpan[] = [];
    for (const span of mappedSpans) {
      if (span.style.isDefault()) continue;
      const previous: ReaderLocalPresentationSpan | null = merged.length > 0 ? merged[merged.length - 1] : null;
      if (previous !== null && previous.endExclusive === span.start && previous.style.equals(span.style)) {
        merged[merged.length - 1] = previous.copy({ endExclusive: span.endExclusive });
      } else {
        merged.push(span);
      }
    }
    const mappedParagraphs: ReaderLocalPresentationParagraph[] = [];
    for (const paragraph of this.paragraphs) {
      if (paragraph.blankLine || paragraph.rule) {
        const boundary: number | null = projection.boundary(paragraph.start, true);
        if (boundary !== null) {
          mappedParagraphs.push(paragraph.copy({ start: boundary, endExclusive: boundary }));
        }
      } else {
        const ranges: TextRange[] = projection.ranges(paragraph.start, paragraph.endExclusive);
        let key: number | null = paragraph.listItemKey;
        if (key === null && ranges.length > 0) {
          let bullet: boolean = false;
          for (const decoration of paragraph.decorations) {
            if (decoration.kind === ReaderParagraphDecorationKind.BULLET) bullet = true;
          }
          key = bullet ? ranges[0].start : null;
        }
        for (const range of ranges) {
          mappedParagraphs.push(paragraph.copy({
            start: range.start,
            endExclusive: range.endInclusive + 1,
            listItemKey: key,
          }));
        }
      }
    }
    mappedParagraphs.sort((a: ReaderLocalPresentationParagraph, b: ReaderLocalPresentationParagraph): number => a.start - b.start);
    const mappedAnchors: Map<string, number> = new Map<string, number>();
    for (const entry of this.anchors) {
      const id: string = entry[0];
      const anchorPosition: number = entry[1];
      const boundary: number | null = this.chapterStartAnchors.has(id) ? 0 : projection.boundary(anchorPosition, keepDeletedAnchors);
      if (boundary === null) continue;
      if (!ReaderSemanticLocation.isValidOffset(text, boundary)) continue;
      mappedAnchors.set(id, boundary);
    }
    const rules: number[] = [];
    for (const rule of this.rules) {
      const boundary: number | null = projection.boundary(rule, true);
      if (boundary !== null) rules.push(boundary);
    }
    return this.copy({ content: text, spans: merged, paragraphs: mappedParagraphs, rules: rules, anchors: mappedAnchors });
  }

  applyTo(source: ReaderChapterSource): ReaderChapterSource {
    const markers: CastMarkerMatch[] = CastMarkers.findMarkers(source.semanticContent);
    const paintedLists: Set<number> = new Set<number>();
    const geometry: ReaderLocalPresentationParagraph[] = [];
    for (const paragraph of this.paragraphs) {
      if (!(paragraph.blankLine || paragraph.rule)) geometry.push(paragraph);
    }
    let hintCursor: number = 0;
    let spanCursor: number = 0;
    const safeCut = (position: number): boolean => {
      const found: number = binarySearchByStart(markers, position);
      const index: number = found >= 0 ? found : -found - 2;
      return index < 0 || position >= markers[index].end;
    };
    const blocks: ReaderChapterSourceBlock[] = [];
    for (const block of source.blocks) {
      if (block.kind !== "Paragraph") {
        blocks.push(block);
        continue;
      }
      let hasVisibleItem: boolean = false;
      for (const item of block.items) {
        if (item.kind === "Text" || item.kind === "Image") hasVisibleItem = true;
      }
      if (!hasVisibleItem) {
        blocks.push(block);
        continue;
      }
      let end: number = 0;
      let first: boolean = true;
      for (const item of block.items) {
        let length: number;
        if (item.kind === "Text") length = item.value.length;
        else if (item.kind === "Image" || item.kind === "BlankLine") length = 1;
        else length = 0;
        const itemEnd: number = item.chapterPosition + length;
        if (first || itemEnd > end) {
          end = itemEnd;
          first = false;
        }
      }
      while (hintCursor < geometry.length && geometry[hintCursor].endExclusive <= block.chapterPosition) hintCursor++;
      let hintEnd: number = hintCursor;
      while (hintEnd < geometry.length && geometry[hintEnd].start < end) hintEnd++;
      const hints: ReaderLocalPresentationParagraph[] = geometry.slice(hintCursor, hintEnd);
      const boundaryList: number[] = [block.chapterPosition, end];
      for (let i = 1; i < hints.length; i++) {
        const hintStart: number = hints[i].start;
        if (hintStart > block.chapterPosition && hintStart < end) boundaryList.push(hintStart);
      }
      const boundaries: number[] = dedupeSorted(boundaryList);
      for (let boundaryIndex = 0; boundaryIndex + 1 < boundaries.length; boundaryIndex++) {
        const from: number = boundaries[boundaryIndex];
        const until: number = boundaries[boundaryIndex + 1];
        let originalHint: ReaderLocalPresentationParagraph | null = null;
        for (const hint of hints) {
          if (hint.start < until && hint.endExclusive > from) {
            originalHint = hint;
            break;
          }
        }
        let hint: ReaderLocalPresentationParagraph | null = originalHint;
        if (originalHint !== null && originalHint.listItemKey !== null) {
          if (!paintedLists.has(originalHint.listItemKey)) {
            paintedLists.add(originalHint.listItemKey);
          } else {
            hint = originalHint.copy({
              decorations: originalHint.decorations.filter(
                (decoration: ReaderParagraphDecoration): boolean => decoration.kind !== ReaderParagraphDecorationKind.BULLET,
              ),
            });
          }
        }
        const items: ReaderChapterInlineSource[] = [];
        for (const item of block.items) {
          if (item.kind !== "Text") {
            if (item.chapterPosition >= from && item.chapterPosition < until) items.push(item);
            continue;
          }
          const start: number = Math.max(from, item.chapterPosition);
          const stop: number = Math.min(until, item.chapterPosition + item.value.length);
          if (start >= stop) continue;
          while (spanCursor < this.spans.length && this.spans[spanCursor].endExclusive <= start) spanCursor++;
          let spanEnd: number = spanCursor;
          while (spanEnd < this.spans.length && this.spans[spanEnd].start < stop) spanEnd++;
          const relevant: ReaderLocalPresentationSpan[] = this.spans.slice(spanCursor, spanEnd);
          const cutList: number[] = [start, stop];
          for (const span of relevant) {
            if (span.start > start && span.start < stop && safeCut(span.start)) cutList.push(span.start);
            if (span.endExclusive > start && span.endExclusive < stop && safeCut(span.endExclusive)) cutList.push(span.endExclusive);
          }
          const cuts: number[] = dedupeSorted(cutList);
          for (let cutIndex = 0; cutIndex + 1 < cuts.length; cutIndex++) {
            const a: number = cuts[cutIndex];
            const b: number = cuts[cutIndex + 1];
            let appearance: ReaderLocalPresentationSpan | null = null;
            for (const span of relevant) {
              if (a >= span.start && b <= span.endExclusive) {
                appearance = span;
                break;
              }
            }
            items.push(item.copy({
              value: item.value.substring(a - item.chapterPosition, b - item.chapterPosition),
              chapterPosition: a,
              style: appearance === null ? item.style : appearance.style,
            }));
          }
        }
        blocks.push(block.copy({ items: items, chapterPosition: from, presentation: hint }));
      }
    }
    const decorations: ReaderLocalPresentationParagraph[] = [];
    for (const paragraph of this.paragraphs) {
      if (paragraph.blankLine || paragraph.rule) decorations.push(paragraph);
    }
    for (const rule of this.rules) {
      decorations.push(new ReaderLocalPresentationParagraph({
        start: rule,
        endExclusive: rule,
        firstMargin: 0,
        restMargin: 0,
        alignment: null,
        decorations: [],
        preserveBodyIndent: false,
        rule: true,
      }));
    }
    decorations.sort((a: ReaderLocalPresentationParagraph, b: ReaderLocalPresentationParagraph): number => a.start - b.start);
    let nextIndex: number = 0;
    let next: ReaderLocalPresentationParagraph | null = decorations.length > 0 ? decorations[0] : null;
    if (next !== null) nextIndex = 1;
    const result: ReaderChapterSourceBlock[] = [];
    const addDecoration = (): void => {
      if (next === null) {
        // Kotlin: checkNotNull(next)
        throw new IllegalStateException("Required value was null.");
      }
      result.push(new ReaderChapterSourceBlockParagraph({
        items: [],
        chapterPosition: next.start,
        presentation: next,
      }));
      next = nextIndex < decorations.length ? decorations[nextIndex] : null;
      nextIndex++;
    };
    for (const block of blocks) {
      if (!(block.kind === "Text" && block.isTitle)) {
        while (next !== null && next.start <= block.chapterPosition) addDecoration();
      }
      result.push(block);
    }
    while (next !== null) addDecoration();
    return source.copy({ blocks: result, anchorPositions: this.anchors });
  }
}

/** Kotlin List<Int>.distinct().sorted()。 */
function dedupeSorted(values: number[]): number[] {
  const seen: Set<number> = new Set<number>();
  const out: number[] = [];
  for (const value of values) {
    if (!seen.has(value)) {
      seen.add(value);
      out.push(value);
    }
  }
  out.sort((a: number, b: number): number => a - b);
  return out;
}

/** Kotlin List.binarySearchBy(position) { it.start }：命中返回下标，否则 -(插入点) - 1。 */
function binarySearchByStart(markers: CastMarkerMatch[], position: number): number {
  let low: number = 0;
  let high: number = markers.length;
  while (low < high) {
    const middle: number = (low + high) >>> 1;
    if (markers[middle].start < position) low = middle + 1;
    else high = middle;
  }
  if (low < markers.length && markers[low].start === position) return low;
  return -low - 1;
}
