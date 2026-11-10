/**
 * Kotlin 源: feature/reader/core/source/ReaderChapterSource.kt（252 行）
 *
 * 这是 <usehtml>…</usehtml>（富文本段）与 [newpage]（分页标记）的解析层：
 * BookContent 处理完的段落在这里变成渲染器拥有的语义块，标记本身不再进正文。
 *
 * 转写约定（同 harmony/feature/reader/core/model/ReaderPage.ets）：
 *   1. Kotlin sealed interface -> 判别联合：每个子类带 readonly kind 字面量，is 判定改 kind 判定。
 *   2. data class -> class + readonly 字段 + copy(patch) + 同文件 Options 接口。
 *   3. Kotlin 嵌套类 ReaderChapterSourceBlock.Text -> 平铺名 ReaderChapterSourceBlockText
 *      （enum/namespace 不是可擦除语法，产物要能直接 node 跑）。
 *   4. Kotlin object ReaderChapterSourceParser -> 静态方法承载。
 *   5. Char 常量（IMAGE_CHAR / PARAGRAPH_BREAK）在 TS 侧是长度为 1 的 string。
 *
 * 逐行对齐要点（改写会静默偏航）：
 *   - 三个 return@forEach（[newpage] / <usehtml> / 普通段）的分支顺序与 inputPosition 的推进量
 *     必须原样：分页记 length+1 却按 0 替换，富文本段记 length 却替换成 semanticLength。
 *   - paragraphIndex 在 trimmed 非空时先 ++ordinal，所以 [newpage] 段**也**占用一个 ordinal
 *     （BgmSceneStore 的历史计数口径），BGM 胶囊不落在这个序号上。
 *   - semanticContent 的追加顺序：段内片段逐个 append，段尾追加 PARAGRAPH_BREAK，position 同步 +1。
 */

import { TextProjection, TextProjectionEdit } from "../../../../domain/model/TextProjection";
import { CastMarkers, CastQuoteTracker } from "../cast/CastMarkers";
import { ReaderSemanticContract } from "../semantic/ReaderSemanticContract";
import { ReaderLocalPresentation } from "./ReaderLocalPresentation";
import type { ReaderLocalPresentationParagraph } from "./ReaderLocalPresentation";
import { ReaderTitleSegmentation } from "./ReaderTitleSegmentation";
import { IllegalArgumentException, IllegalStateException } from "../../../../utils/kt/KtErrors";
import { findAllMatches, replaceAllBy } from "../../../../utils/kt/KtRegex";
import { ktTrim, ktIsBlank } from "../../../../utils/kt/KtText";

// ---------------------------------------------------------------------------
// ReaderInlineSourceStyle
// ---------------------------------------------------------------------------

export interface ReaderInlineSourceStyleOptions {
  colorArgb?: number | null;
  backgroundArgb?: number | null;
  fontWeight?: number | null;
  italic?: boolean | null;
  underline?: boolean;
  strikeThrough?: boolean;
  link?: string | null;
  /** // F32: Kotlin Float */
  fontSizeScale?: number;
  fontFamily?: string | null;
  superscript?: boolean;
  subscript?: boolean;
}

export interface ReaderInlineSourceStylePatch {
  colorArgb?: number | null;
  backgroundArgb?: number | null;
  fontWeight?: number | null;
  italic?: boolean | null;
  underline?: boolean;
  strikeThrough?: boolean;
  link?: string | null;
  /** // F32: Kotlin Float */
  fontSizeScale?: number;
  fontFamily?: string | null;
  superscript?: boolean;
  subscript?: boolean;
}

/** Kotlin data class ReaderInlineSourceStyle。 */
export class ReaderInlineSourceStyle {
  readonly colorArgb: number | null;
  readonly backgroundArgb: number | null;
  readonly fontWeight: number | null;
  readonly italic: boolean | null;
  readonly underline: boolean;
  readonly strikeThrough: boolean;
  readonly link: string | null;
  /** // F32: Kotlin Float */
  readonly fontSizeScale: number;
  readonly fontFamily: string | null;
  readonly superscript: boolean;
  readonly subscript: boolean;

  constructor(options?: ReaderInlineSourceStyleOptions) {
    const value: ReaderInlineSourceStyleOptions = options === undefined ? {} : options;
    this.colorArgb = value.colorArgb !== undefined ? value.colorArgb : null;
    this.backgroundArgb = value.backgroundArgb !== undefined ? value.backgroundArgb : null;
    this.fontWeight = value.fontWeight !== undefined ? value.fontWeight : null;
    this.italic = value.italic !== undefined ? value.italic : null;
    this.underline = value.underline ?? false;
    this.strikeThrough = value.strikeThrough ?? false;
    this.link = value.link !== undefined ? value.link : null;
    this.fontSizeScale = value.fontSizeScale ?? 1;
    this.fontFamily = value.fontFamily !== undefined ? value.fontFamily : null;
    this.superscript = value.superscript ?? false;
    this.subscript = value.subscript ?? false;
  }

  /** Kotlin data class 的结构相等（用于 `span.style == ReaderInlineSourceStyle()` 与相邻 span 合并）。 */
  equals(other: ReaderInlineSourceStyle): boolean {
    return this.colorArgb === other.colorArgb &&
      this.backgroundArgb === other.backgroundArgb &&
      this.fontWeight === other.fontWeight &&
      this.italic === other.italic &&
      this.underline === other.underline &&
      this.strikeThrough === other.strikeThrough &&
      this.link === other.link &&
      this.fontSizeScale === other.fontSizeScale &&
      this.fontFamily === other.fontFamily &&
      this.superscript === other.superscript &&
      this.subscript === other.subscript;
  }

  /** Kotlin: `style == ReaderInlineSourceStyle()`。 */
  isDefault(): boolean {
    return this.colorArgb === null && this.backgroundArgb === null && this.fontWeight === null &&
      this.italic === null && !this.underline && !this.strikeThrough && this.link === null &&
      this.fontSizeScale === 1 && this.fontFamily === null && !this.superscript && !this.subscript;
  }

  copy(patch: ReaderInlineSourceStylePatch): ReaderInlineSourceStyle {
    return new ReaderInlineSourceStyle({
      colorArgb: patch.colorArgb !== undefined ? patch.colorArgb : this.colorArgb,
      backgroundArgb: patch.backgroundArgb !== undefined ? patch.backgroundArgb : this.backgroundArgb,
      fontWeight: patch.fontWeight !== undefined ? patch.fontWeight : this.fontWeight,
      italic: patch.italic !== undefined ? patch.italic : this.italic,
      underline: patch.underline ?? this.underline,
      strikeThrough: patch.strikeThrough ?? this.strikeThrough,
      link: patch.link !== undefined ? patch.link : this.link,
      fontSizeScale: patch.fontSizeScale ?? this.fontSizeScale,
      fontFamily: patch.fontFamily !== undefined ? patch.fontFamily : this.fontFamily,
      superscript: patch.superscript ?? this.superscript,
      subscript: patch.subscript ?? this.subscript,
    });
  }
}

// ---------------------------------------------------------------------------
// ReaderChapterInlineSource
// ---------------------------------------------------------------------------

export type ReaderChapterInlineSource =
  | ReaderChapterInlineSourceText
  | ReaderChapterInlineSourceImage
  | ReaderChapterInlineSourceBlankLine
  | ReaderChapterInlineSourceBgmScene;

export interface ReaderChapterInlineSourceTextOptions {
  value: string;
  chapterPosition: number;
  style?: ReaderInlineSourceStyle;
}

export interface ReaderChapterInlineSourceTextPatch {
  value?: string;
  chapterPosition?: number;
  style?: ReaderInlineSourceStyle;
}

/** Kotlin data class ReaderChapterInlineSource.Text。 */
export class ReaderChapterInlineSourceText {
  readonly kind: "Text";
  readonly value: string;
  readonly chapterPosition: number;
  readonly style: ReaderInlineSourceStyle;

  constructor(options: ReaderChapterInlineSourceTextOptions) {
    this.kind = "Text";
    this.value = options.value;
    this.chapterPosition = options.chapterPosition;
    this.style = options.style === undefined ? new ReaderInlineSourceStyle() : options.style;
  }

  copy(patch: ReaderChapterInlineSourceTextPatch): ReaderChapterInlineSourceText {
    return new ReaderChapterInlineSourceText({
      value: patch.value ?? this.value,
      chapterPosition: patch.chapterPosition ?? this.chapterPosition,
      style: patch.style ?? this.style,
    });
  }
}

export interface ReaderChapterInlineSourceImageOptions {
  source: string;
  chapterPosition: number;
  /** Explicit HTML image action; source-URL options remain at the legacy boundary. */
  action?: string | null;
}

export interface ReaderChapterInlineSourceImagePatch {
  source?: string;
  chapterPosition?: number;
  action?: string | null;
}

/** Kotlin data class ReaderChapterInlineSource.Image。 */
export class ReaderChapterInlineSourceImage {
  readonly kind: "Image";
  readonly source: string;
  readonly chapterPosition: number;
  readonly action: string | null;

  constructor(options: ReaderChapterInlineSourceImageOptions) {
    this.kind = "Image";
    this.source = options.source;
    this.chapterPosition = options.chapterPosition;
    this.action = options.action !== undefined ? options.action : null;
  }

  copy(patch: ReaderChapterInlineSourceImagePatch): ReaderChapterInlineSourceImage {
    return new ReaderChapterInlineSourceImage({
      source: patch.source ?? this.source,
      chapterPosition: patch.chapterPosition ?? this.chapterPosition,
      action: patch.action !== undefined ? patch.action : this.action,
    });
  }
}

export interface ReaderChapterInlineSourceBlankLineOptions {
  chapterPosition: number;
}

export interface ReaderChapterInlineSourceBlankLinePatch {
  chapterPosition?: number;
}

/** Kotlin data class ReaderChapterInlineSource.BlankLine。 */
export class ReaderChapterInlineSourceBlankLine {
  readonly kind: "BlankLine";
  readonly chapterPosition: number;

  constructor(options: ReaderChapterInlineSourceBlankLineOptions) {
    this.kind = "BlankLine";
    this.chapterPosition = options.chapterPosition;
  }

  copy(patch: ReaderChapterInlineSourceBlankLinePatch): ReaderChapterInlineSourceBlankLine {
    return new ReaderChapterInlineSourceBlankLine({
      chapterPosition: patch.chapterPosition ?? this.chapterPosition,
    });
  }
}

export interface ReaderChapterInlineSourceBgmSceneOptions {
  chapterPosition: number;
  paragraphIndex: number;
  poolName: string;
  trackName: string;
}

export interface ReaderChapterInlineSourceBgmScenePatch {
  chapterPosition?: number;
  paragraphIndex?: number;
  poolName?: string;
  trackName?: string;
}

/**
 * 段首背景音乐胶囊：只占行内宽度，不占任何语义字符（semanticContent UTF-16 内容不变），
 * 所以朗读链路读不到它，正文文字也与不开时完全一致。锚点是段落序号，
 * 与 BgmSceneStore.paragraphTexts 同一套计数。
 */
export class ReaderChapterInlineSourceBgmScene {
  readonly kind: "BgmScene";
  readonly chapterPosition: number;
  readonly paragraphIndex: number;
  readonly poolName: string;
  readonly trackName: string;

  constructor(options: ReaderChapterInlineSourceBgmSceneOptions) {
    this.kind = "BgmScene";
    this.chapterPosition = options.chapterPosition;
    this.paragraphIndex = options.paragraphIndex;
    this.poolName = options.poolName;
    this.trackName = options.trackName;
  }

  copy(patch: ReaderChapterInlineSourceBgmScenePatch): ReaderChapterInlineSourceBgmScene {
    return new ReaderChapterInlineSourceBgmScene({
      chapterPosition: patch.chapterPosition ?? this.chapterPosition,
      paragraphIndex: patch.paragraphIndex ?? this.paragraphIndex,
      poolName: patch.poolName ?? this.poolName,
      trackName: patch.trackName ?? this.trackName,
    });
  }
}

// ---------------------------------------------------------------------------
// ReaderChapterSourceBlock
// ---------------------------------------------------------------------------

export type ReaderChapterSourceBlock =
  | ReaderChapterSourceBlockText
  | ReaderChapterSourceBlockImage
  | ReaderChapterSourceBlockParagraph
  | ReaderChapterSourceBlockHtml
  | ReaderChapterSourceBlockPageBreak;

export interface ReaderChapterSourceBlockTextOptions {
  value: string;
  chapterPosition: number;
  isTitle?: boolean;
  /** // F32: Kotlin Float */
  fontSizeScale?: number;
  isSubtitle?: boolean;
}

export interface ReaderChapterSourceBlockTextPatch {
  value?: string;
  chapterPosition?: number;
  isTitle?: boolean;
  /** // F32: Kotlin Float */
  fontSizeScale?: number;
  isSubtitle?: boolean;
}

/** Kotlin data class ReaderChapterSourceBlock.Text。 */
export class ReaderChapterSourceBlockText {
  readonly kind: "Text";
  readonly value: string;
  readonly chapterPosition: number;
  readonly isTitle: boolean;
  /** // F32: Kotlin Float */
  readonly fontSizeScale: number;
  readonly isSubtitle: boolean;

  constructor(options: ReaderChapterSourceBlockTextOptions) {
    this.kind = "Text";
    this.value = options.value;
    this.chapterPosition = options.chapterPosition;
    this.isTitle = options.isTitle ?? false;
    this.fontSizeScale = options.fontSizeScale ?? 1;
    this.isSubtitle = options.isSubtitle ?? false;
  }

  copy(patch: ReaderChapterSourceBlockTextPatch): ReaderChapterSourceBlockText {
    return new ReaderChapterSourceBlockText({
      value: patch.value ?? this.value,
      chapterPosition: patch.chapterPosition ?? this.chapterPosition,
      isTitle: patch.isTitle ?? this.isTitle,
      fontSizeScale: patch.fontSizeScale ?? this.fontSizeScale,
      isSubtitle: patch.isSubtitle ?? this.isSubtitle,
    });
  }
}

export interface ReaderChapterSourceBlockImageOptions {
  source: string;
  chapterPosition: number;
}

export interface ReaderChapterSourceBlockImagePatch {
  source?: string;
  chapterPosition?: number;
}

/** Kotlin data class ReaderChapterSourceBlock.Image。 */
export class ReaderChapterSourceBlockImage {
  readonly kind: "Image";
  readonly source: string;
  readonly chapterPosition: number;

  constructor(options: ReaderChapterSourceBlockImageOptions) {
    this.kind = "Image";
    this.source = options.source;
    this.chapterPosition = options.chapterPosition;
  }

  copy(patch: ReaderChapterSourceBlockImagePatch): ReaderChapterSourceBlockImage {
    return new ReaderChapterSourceBlockImage({
      source: patch.source ?? this.source,
      chapterPosition: patch.chapterPosition ?? this.chapterPosition,
    });
  }
}

export interface ReaderChapterSourceBlockParagraphOptions {
  items: ReaderChapterInlineSource[];
  chapterPosition: number;
  presentation?: ReaderLocalPresentationParagraph | null;
}

export interface ReaderChapterSourceBlockParagraphPatch {
  items?: ReaderChapterInlineSource[];
  chapterPosition?: number;
  presentation?: ReaderLocalPresentationParagraph | null;
}

/** Kotlin data class ReaderChapterSourceBlock.Paragraph。 */
export class ReaderChapterSourceBlockParagraph {
  readonly kind: "Paragraph";
  readonly items: ReaderChapterInlineSource[];
  readonly chapterPosition: number;
  readonly presentation: ReaderLocalPresentationParagraph | null;

  constructor(options: ReaderChapterSourceBlockParagraphOptions) {
    this.kind = "Paragraph";
    this.items = options.items;
    this.chapterPosition = options.chapterPosition;
    this.presentation = options.presentation !== undefined ? options.presentation : null;
  }

  copy(patch: ReaderChapterSourceBlockParagraphPatch): ReaderChapterSourceBlockParagraph {
    return new ReaderChapterSourceBlockParagraph({
      items: patch.items ?? this.items,
      chapterPosition: patch.chapterPosition ?? this.chapterPosition,
      presentation: patch.presentation !== undefined ? patch.presentation : this.presentation,
    });
  }
}

export interface ReaderChapterSourceBlockHtmlOptions {
  value: string;
  chapterPosition: number;
  semanticLength?: number;
}

export interface ReaderChapterSourceBlockHtmlPatch {
  value?: string;
  chapterPosition?: number;
  semanticLength?: number;
}

/** Kotlin data class ReaderChapterSourceBlock.Html。 */
export class ReaderChapterSourceBlockHtml {
  readonly kind: "Html";
  readonly value: string;
  readonly chapterPosition: number;
  readonly semanticLength: number;

  constructor(options: ReaderChapterSourceBlockHtmlOptions) {
    this.kind = "Html";
    this.value = options.value;
    this.chapterPosition = options.chapterPosition;
    this.semanticLength = options.semanticLength === undefined ? options.value.length : options.semanticLength;
  }

  copy(patch: ReaderChapterSourceBlockHtmlPatch): ReaderChapterSourceBlockHtml {
    return new ReaderChapterSourceBlockHtml({
      value: patch.value ?? this.value,
      chapterPosition: patch.chapterPosition ?? this.chapterPosition,
      semanticLength: patch.semanticLength ?? this.semanticLength,
    });
  }
}

export interface ReaderChapterSourceBlockPageBreakOptions {
  chapterPosition: number;
}

export interface ReaderChapterSourceBlockPageBreakPatch {
  chapterPosition?: number;
}

/** Kotlin data class ReaderChapterSourceBlock.PageBreak。 */
export class ReaderChapterSourceBlockPageBreak {
  readonly kind: "PageBreak";
  readonly chapterPosition: number;

  constructor(options: ReaderChapterSourceBlockPageBreakOptions) {
    this.kind = "PageBreak";
    this.chapterPosition = options.chapterPosition;
  }

  copy(patch: ReaderChapterSourceBlockPageBreakPatch): ReaderChapterSourceBlockPageBreak {
    return new ReaderChapterSourceBlockPageBreak({ chapterPosition: patch.chapterPosition ?? this.chapterPosition });
  }
}

// ---------------------------------------------------------------------------
// ReaderSourceParagraph / ReaderChapterSource
// ---------------------------------------------------------------------------

export interface ReaderSourceParagraphOptions {
  ordinal: number;
  start: number;
  endExclusive: number;
}

/** Kotlin data class ReaderSourceParagraph。 */
export class ReaderSourceParagraph {
  readonly ordinal: number;
  readonly start: number;
  readonly endExclusive: number;

  constructor(options: ReaderSourceParagraphOptions) {
    this.ordinal = options.ordinal;
    this.start = options.start;
    this.endExclusive = options.endExclusive;
  }
}

export interface ReaderChapterSourceOptions {
  chapterIndex: number;
  title: string;
  blocks: ReaderChapterSourceBlock[];
  characterCount: number;
  semanticContent?: string;
  paragraphs?: ReaderSourceParagraph[];
  anchorPositions?: Map<string, number>;
}

export interface ReaderChapterSourcePatch {
  chapterIndex?: number;
  title?: string;
  blocks?: ReaderChapterSourceBlock[];
  characterCount?: number;
  semanticContent?: string;
  paragraphs?: ReaderSourceParagraph[];
  anchorPositions?: Map<string, number>;
}

/** Kotlin data class ReaderChapterSource。 */
export class ReaderChapterSource {
  readonly chapterIndex: number;
  readonly title: string;
  readonly blocks: ReaderChapterSourceBlock[];
  readonly characterCount: number;
  /** Body text in UTF-16 code units; titles and visual capsules are outside this space. */
  readonly semanticContent: string;
  /** Stored BGM ordinals identify input paragraphs, including a whole rich-text block. */
  readonly paragraphs: ReaderSourceParagraph[];
  readonly anchorPositions: Map<string, number>;

  constructor(options: ReaderChapterSourceOptions) {
    this.chapterIndex = options.chapterIndex;
    this.title = options.title;
    this.blocks = options.blocks;
    this.characterCount = options.characterCount;
    this.semanticContent = options.semanticContent ?? "";
    this.paragraphs = options.paragraphs === undefined ? [] : options.paragraphs;
    this.anchorPositions = options.anchorPositions === undefined ? new Map<string, number>() : options.anchorPositions;
  }

  copy(patch: ReaderChapterSourcePatch): ReaderChapterSource {
    return new ReaderChapterSource({
      chapterIndex: patch.chapterIndex ?? this.chapterIndex,
      title: patch.title ?? this.title,
      blocks: patch.blocks ?? this.blocks,
      characterCount: patch.characterCount ?? this.characterCount,
      semanticContent: patch.semanticContent ?? this.semanticContent,
      paragraphs: patch.paragraphs ?? this.paragraphs,
      anchorPositions: patch.anchorPositions ?? this.anchorPositions,
    });
  }

  /** Rebuild presentation-only titles without changing body anchors or reloading content. */
  withTitleVisibility(
    visible: boolean,
    segmentation: ReaderTitleSegmentation = new ReaderTitleSegmentation(),
  ): ReaderChapterSource {
    const body: ReaderChapterSourceBlock[] = [];
    for (const block of this.blocks) {
      if (!(block.kind === "Text" && block.isTitle)) body.push(block);
    }
    const titles: ReaderChapterSourceBlock[] = visible ? segmentation.blocks(this.title) : [];
    return this.copy({ blocks: titles.concat(body) });
  }

  /** Highlight rules use the displayed segments, including inserted paragraph separators. */
  get semanticTitle(): string {
    let out: string = "";
    for (const block of this.blocks) {
      if (block.kind === "Text" && block.isTitle) out += block.value + "\n";
    }
    return out;
  }
}

// ---------------------------------------------------------------------------
// ReaderHtmlSemanticTextResolver
// ---------------------------------------------------------------------------

/** Kotlin fun interface ReaderHtmlSemanticTextResolver。 */
export type ReaderHtmlSemanticTextResolver = (html: string) => string;

/** Kotlin data class（BGM 分配）：段首挂哪个胶囊。 */
export interface ReaderBgmSceneAssignment {
  poolName: string;
  trackName: string;
}

// ---------------------------------------------------------------------------
// ReaderChapterSourceParser
// ---------------------------------------------------------------------------

/** Kotlin: private val imagePattern = Regex(...)（与 AppPattern.imgPattern 逐字一致）。 */
const imagePattern: RegExp = new RegExp("<img[^>]*src=\"([^\"]*(?:\"[^>]+\\})?)\"[^>]*>");

/** Converts processed BookContent paragraphs into renderer-owned semantic blocks. */
export class ReaderChapterSourceParser {
  static parse(
    chapterIndex: number,
    title: string,
    paragraphs: string[],
    includeTitle: boolean,
    adaptSpecialStyle: boolean,
    htmlSemanticTextResolver: ReaderHtmlSemanticTextResolver | null = null,
    castLabels: Map<number, string> | null = null,
    bgmScenes: Map<number, ReaderBgmSceneAssignment> = new Map<number, ReaderBgmSceneAssignment>(),
    localPresentation: ReaderLocalPresentation | null = null,
  ): ReaderChapterSource {
    const appearance: ReaderLocalPresentation | null = localPresentation === null ? null :
      localPresentation.bind(paragraphs.length === 0 ? "" : paragraphs.join("\n") + "\n");
    const projection: TextProjection | null = appearance === null ? null : new TextProjection(appearance.content.length);
    const edits: TextProjectionEdit[] = [];
    let inputPosition: number = 0;
    const result: ReaderChapterSourceBlock[] = [];
    let semanticContent: string = "";
    const sourceParagraphs: ReaderSourceParagraph[] = [];
    let position: number = 0;
    let ordinal: number = -1;
    // 多角色分配锚点跟踪器：与测量侧 CastQuoteTracker 同规则，保证 ordinal 一致
    const castTracker: CastQuoteTracker = new CastQuoteTracker();
    if (includeTitle && !ktIsBlank(title)) {
      for (const titleBlock of new ReaderTitleSegmentation().blocks(title)) result.push(titleBlock);
    }
    for (const rawParagraph of paragraphs) {
      const trimmed: string = ktTrim(rawParagraph);
      const paragraphIndex: number = trimmed.length > 0 ? ++ordinal : -1;
      const start: number = position;
      const recordParagraph = (): void => {
        if (paragraphIndex >= 0) {
          sourceParagraphs.push(new ReaderSourceParagraph({
            ordinal: paragraphIndex, start: start, endExclusive: position,
          }));
        }
      };
      const addBgmScene = (): void => {
        const assignment: ReaderBgmSceneAssignment | undefined = bgmScenes.get(paragraphIndex);
        if (assignment !== undefined) {
          result.push(new ReaderChapterSourceBlockParagraph({
            items: [new ReaderChapterInlineSourceBgmScene({
              chapterPosition: start,
              paragraphIndex: paragraphIndex,
              poolName: assignment.poolName,
              trackName: assignment.trackName,
            })],
            chapterPosition: start,
          }));
        }
      };
      if (adaptSpecialStyle && trimmed === "[newpage]") {
        if (projection !== null) {
          edits.push(new TextProjectionEdit(inputPosition, inputPosition + rawParagraph.length + 1, 0));
        }
        inputPosition += rawParagraph.length + 1;
        result.push(new ReaderChapterSourceBlockPageBreak({ chapterPosition: position }));
        recordParagraph();
        continue;
      }
      if (adaptSpecialStyle && trimmed.startsWith("<usehtml>") && trimmed.endsWith("</usehtml>")) {
        const html: string = trimmed.substring("<usehtml>".length, trimmed.length - "</usehtml>".length);
        if (htmlSemanticTextResolver === null) {
          // Kotlin: requireNotNull(htmlSemanticTextResolver) { "Explicit HTML requires the platform resolver" }
          throw new IllegalArgumentException("Explicit HTML requires the platform resolver");
        }
        const semanticText: string = htmlSemanticTextResolver(html);
        const semanticLength: number = semanticText.length;
        if (projection !== null) {
          edits.push(new TextProjectionEdit(inputPosition, inputPosition + rawParagraph.length, semanticLength));
        }
        inputPosition += rawParagraph.length + 1;
        addBgmScene();
        result.push(new ReaderChapterSourceBlockHtml({
          value: html, chapterPosition: position, semanticLength: semanticLength,
        }));
        semanticContent += semanticText + ReaderSemanticContract.PARAGRAPH_BREAK;
        position += semanticLength + 1;
        recordParagraph();
        continue;
      }
      const inlineItems: ReaderChapterInlineSource[] = [];
      const paragraphPosition: number = position;
      let cursor: number = 0;
      // 多角色分配：在 Text 片段内把标记插到对应开引号后，并推进全局引号计数
      const injectCast = (text: string, startOffset: number): string => {
        if (castLabels === null) return text;
        return CastMarkers.injectParagraph(text, castTracker, castLabels, (offset: number, count: number): void => {
          if (projection === null) return;
          edits.push(new TextProjectionEdit(
            inputPosition + startOffset + offset,
            inputPosition + startOffset + offset,
            count,
            true,
            true,
          ));
        });
      };
      for (const match of findAllMatches(imagePattern, rawParagraph)) {
        const matchStart: number = match.index;
        const matchEnd: number = match.index + match[0].length;
        if (cursor < matchStart) {
          const text: string = rawParagraph.substring(cursor, matchStart);
          if (text.length > 0) {
            const castText: string = injectCast(text, cursor);
            inlineItems.push(new ReaderChapterInlineSourceText({ value: castText, chapterPosition: position }));
            semanticContent += castText;
            position += castText.length;
          }
        }
        if (projection !== null) {
          edits.push(new TextProjectionEdit(inputPosition + matchStart, inputPosition + matchEnd, 1));
        }
        const group: string | undefined = match[1];
        inlineItems.push(new ReaderChapterInlineSourceImage({
          source: group === undefined ? "" : group,
          chapterPosition: position,
        }));
        semanticContent += ReaderSemanticContract.IMAGE_CHAR;
        position += 1;
        cursor = matchEnd;
      }
      if (cursor < rawParagraph.length) {
        const text: string = rawParagraph.substring(cursor);
        if (text.length > 0) {
          const castText: string = injectCast(text, cursor);
          inlineItems.push(new ReaderChapterInlineSourceText({ value: castText, chapterPosition: position }));
          semanticContent += castText;
          position += castText.length;
        }
      }
      if (inlineItems.length > 0) addBgmScene();
      if (inlineItems.length > 0) {
        result.push(new ReaderChapterSourceBlockParagraph({
          items: inlineItems, chapterPosition: paragraphPosition,
        }));
      }
      semanticContent += ReaderSemanticContract.PARAGRAPH_BREAK;
      position += 1; // Paragraph separator uses the same chapter-position unit as legacy layout.
      recordParagraph();
      inputPosition += rawParagraph.length + 1;
    }
    const source: ReaderChapterSource = new ReaderChapterSource({
      chapterIndex: chapterIndex,
      title: title,
      blocks: result,
      characterCount: position,
      semanticContent: semanticContent,
      paragraphs: sourceParagraphs,
    });
    if (projection === null) return source;
    projection.replaceEdits(edits);
    if (appearance === null) {
      throw new IllegalStateException("Required value was null.");
    }
    const remapped: ReaderLocalPresentation | null = appearance.remapOrNull(projection, source.semanticContent);
    if (remapped === null) return source;
    return remapped.applyTo(source);
  }

  /**
   * Existing assignment eligibility: images and explicit legacy HTML are not quote anchors.
   * Local books now use ordinary paragraphs, so all their visible dialogue follows this path.
   */
  static castAnchorText(paragraphs: string[], adaptSpecialStyle: boolean): string[] {
    const result: string[] = [];
    for (const raw of paragraphs) {
      const trimmed: string = ktTrim(raw);
      if (adaptSpecialStyle && trimmed === "[newpage]") {
        result.push("");
      } else if (adaptSpecialStyle && trimmed.startsWith("<usehtml>") && trimmed.endsWith("</usehtml>")) {
        result.push("");
      } else {
        result.push(replaceAllBy(imagePattern, raw, () => ReaderSemanticContract.IMAGE_CHAR));
      }
    }
    return result;
  }
}
