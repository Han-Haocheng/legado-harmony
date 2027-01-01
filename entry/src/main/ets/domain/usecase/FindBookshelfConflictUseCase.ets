import { Book } from '../../data/entities/Book';
import { ShelfBookSummary } from '../../data/entities/ShelfBookSummary';
import { BookMatchKey } from '../model/BookMatchKey';
import { BookshelfConflict, ConflictBookSummary } from '../model/BookshelfConflict';

/**
 * 上游 domain/usecase/FindBookshelfConflictUseCase.kt（70 行）的 1:1 落地。
 *
 * 判定规则（照抄上游）：书名规范化后相同；作者规范化后相同，任一方为空时视为疑似；
 * 已下架（带 notShelf 标记）的作品不算冲突。
 *
 * TODO(接入) 两处：
 *  1. 上游 BookRepository.getShelfBookSummaries() 未移植 → 声明 ShelfSummaryPort；
 *  2. 上游 BookMatchKey.authorCompatible() 在产品 domain/model/BookMatchKey.ets 里没有，
 *     这里按上游实现内联（任一方为空或相等即兼容），模型补齐后改为调用。
 */
export interface ShelfSummaryPort {
  getShelfBookSummaries(): Promise<ShelfBookSummary[]>;
}

export class FindBookshelfConflictUseCase {
  private readonly bookRepository: ShelfSummaryPort;

  constructor(bookRepository: ShelfSummaryPort) {
    this.bookRepository = bookRepository;
  }

  async execute(incoming: Book): Promise<BookshelfConflict | null> {
    const name: string = this.bookKey(incoming.name);
    const author: string = this.bookKey(incoming.author);
    if (name.trim().length === 0) {
      return null;
    }
    const summaries: ShelfBookSummary[] = await this.bookRepository.getShelfBookSummaries();
    const candidates: ConflictBookSummary[] = [];
    for (const summary of summaries) {
      if (summary.bookUrl === incoming.bookUrl) {
        continue;
      }
      if (this.bookKey(summary.name) !== name) {
        continue;
      }
      if (!this.authorCompatible(author, this.bookKey(summary.author))) {
        continue;
      }
      candidates.push(this.summaryToConflict(summary));
    }
    if (candidates.length === 0) {
      return null;
    }
    candidates.sort((left: ConflictBookSummary, right: ConflictBookSummary): number => {
      return FindBookshelfConflictUseCase.durChapterTimeOf(summaries, right)
        - FindBookshelfConflictUseCase.durChapterTimeOf(summaries, left);
    });
    return new BookshelfConflict(this.bookToConflict(incoming), candidates);
  }

  private bookKey(value: string): string {
    return BookMatchKey.of(value);
  }

  /** 上游 BookMatchKey.authorCompatible */
  private authorCompatible(incoming: string, existing: string): boolean {
    return incoming.trim().length === 0 || existing.trim().length === 0 || incoming === existing;
  }

  private bookToConflict(book: Book): ConflictBookSummary {
    return new ConflictBookSummary(book.bookUrl, book.name, book.author, book.coverUrl,
      book.customCoverUrl, book.origin, book.originName.trim().length > 0 ? book.originName : book.origin,
      book.totalChapterNum, book.latestChapterTitle);
  }

  private summaryToConflict(summary: ShelfBookSummary): ConflictBookSummary {
    return new ConflictBookSummary(summary.bookUrl, summary.name, summary.author, summary.coverUrl,
      summary.customCoverUrl, summary.origin,
      summary.originName.trim().length > 0 ? summary.originName : summary.origin,
      summary.totalChapterNum, summary.latestChapterTitle);
  }

  /** 排序键在 ShelfBookSummary 上；ConflictBookSummary 不带该字段（上游同样只透传展示字段）。 */
  private static durChapterTimeOf(summaries: ShelfBookSummary[], summary: ConflictBookSummary): number {
    for (const item of summaries) {
      if (item.bookUrl === summary.bookUrl) {
        return item.durChapterTime;
      }
    }
    return 0;
  }
}
