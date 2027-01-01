/**
 * 上游 model/reader/ReaderChapterInput.kt（51 行）的 ArkTS 1:1 转写。
 *
 * 对齐口径（model 层 1:1）：类名 / 字段名 / 字段顺序 / 默认值（castRenderHash = 0）/
 * isPayable 判定顺序 / ReaderChapterInputWindow 字段逐字对齐。形态差异与依赖：
 *   - data class → readonly 字段类；`val ReaderChapterInput.isPayable` 扩展属性 → 导出函数 isPayable(input)。
 *   - `book.isLocal`（help/book/BookExtensions.kt 扩展属性）→ 本端 canonical help/book/BookExtensions.ets#isLocal(book)。
 *   - 上游 `help/book/BookContent`（data class：textList/effectiveContentProcesses/presentation）尚未单独移植；
 *     本端用既有 canonical help/book/ContentProcessor.ets#BookContent 接口承载 content 字段类型
 *     （字段名 contents；差异登记在 cases/reader-chapter-input/README.md，待 BookContent.kt 收口时统一）。
 *   - Book / BookChapter / BookSource / ReaderChapterSource 均为本端既有实体/模型类型，形状与上游一致。
 */
import { Book } from '../../data/entities/Book';
import { BookChapter } from '../../data/entities/BookChapter';
import { BookSource } from '../../data/entities/BookSource';
import { ReaderChapterSource } from '../../feature/reader/core/source/ReaderChapterSource';
import { BookContent } from '../../help/book/ContentProcessor';
import { isLocal } from '../../help/book/BookExtensions';

/** 上游 data class ReaderChapterInput */
export class ReaderChapterInput {
  readonly book: Book;
  readonly bookSource: BookSource | null;
  readonly chapter: BookChapter;
  readonly displayTitle: string;
  readonly content: BookContent;
  readonly source: ReaderChapterSource;
  readonly contentHash: number;
  readonly contentProcessesHash: number;
  readonly sourceHash: number;
  readonly bookSourceHash: number;
  readonly pageEstimateGeneration: number;
  readonly castRenderHash: number;

  constructor(book: Book, bookSource: BookSource | null, chapter: BookChapter, displayTitle: string,
    content: BookContent, source: ReaderChapterSource, contentHash: number, contentProcessesHash: number,
    sourceHash: number, bookSourceHash: number, pageEstimateGeneration: number, castRenderHash: number = 0) {
    this.book = book;
    this.bookSource = bookSource;
    this.chapter = chapter;
    this.displayTitle = displayTitle;
    this.content = content;
    this.source = source;
    this.contentHash = contentHash;
    this.contentProcessesHash = contentProcessesHash;
    this.sourceHash = sourceHash;
    this.bookSourceHash = bookSourceHash;
    this.pageEstimateGeneration = pageEstimateGeneration;
    this.castRenderHash = castRenderHash;
  }
}

/**
 * 上游 `val ReaderChapterInput.isPayable: Boolean`：
 * 非本地书 && 书源 getContentRule().payAction 非空非空白 && 本章 VIP && 未购买。
 */
export function isPayable(input: ReaderChapterInput): boolean {
  if (isLocal(input.book)) {
    return false;
  }
  const bookSource: BookSource | null = input.bookSource;
  if (bookSource === null) {
    return false;
  }
  const payAction: string | null = bookSource.getContentRule().payAction;
  if (payAction === null || payAction.trim().length === 0) {
    return false;
  }
  return input.chapter.isVip && !input.chapter.isPay;
}

/** 上游 data class ReaderChapterInputWindow */
export class ReaderChapterInputWindow {
  readonly previous: ReaderChapterInput | null;
  readonly current: ReaderChapterInput | null;
  readonly next: ReaderChapterInput | null;
  readonly nextPlus: ReaderChapterInput | null;

  constructor(previous: ReaderChapterInput | null = null, current: ReaderChapterInput | null = null,
    next: ReaderChapterInput | null = null, nextPlus: ReaderChapterInput | null = null) {
    this.previous = previous;
    this.current = current;
    this.next = next;
    this.nextPlus = nextPlus;
  }
}
