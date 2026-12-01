import { BookType } from '../../constant/BookType';
import { Book } from '../../data/entities/Book';
import { SearchBook } from '../../data/entities/SearchBook';
import { BookRepository } from '../../data/repository/BookRepository';
import { removeType } from './ResolveBookshelfConflictUseCase';

/**
 * 上游 domain/usecase/AddToBookshelfUseCase.kt（41 行）的 1:1 落地。
 *
 * TODO(接入) 两处：
 *  1. 上游 domain/model/BookshelfConflict.kt 未移植 → 本文件内联 ConflictBookSummary / BookshelfConflict
 *     两个投影类（字段逐个对齐）；
 *  2. 上游 domain/usecase/FindBookshelfConflictUseCase.kt 未移植（产品 ui/book/info/BookInfoViewModel.ets
 *     只有注释提到它）→ 这里按同名声明端口，只要 execute(book)。
 * 另：上游 `VideoBookPreloader.preload(bookUrl)` 未移植，execute 里的视频书预热被跳过（见方法内注释）。
 */

/** 上游 `data class ConflictBookSummary` */
export class ConflictBookSummary {
  bookUrl: string;
  name: string;
  author: string;
  coverUrl: string | null;
  customCoverUrl: string | null;
  origin: string;
  sourceName: string;
  totalChapterNum: number;
  latestChapterTitle: string | null;

  constructor(bookUrl: string, name: string, author: string, coverUrl: string | null,
    customCoverUrl: string | null, origin: string, sourceName: string,
    totalChapterNum: number = 0, latestChapterTitle: string | null = null) {
    this.bookUrl = bookUrl;
    this.name = name;
    this.author = author;
    this.coverUrl = coverUrl;
    this.customCoverUrl = customCoverUrl;
    this.origin = origin;
    this.sourceName = sourceName;
    this.totalChapterNum = totalChapterNum;
    this.latestChapterTitle = latestChapterTitle;
  }

  /** 上游 `val displayCover: String? get() = customCoverUrl?.takeIf { it.isNotBlank() } ?: coverUrl?.takeIf { it.isNotBlank() }` */
  get displayCover(): string | null {
    const custom: string | null = ConflictBookSummary.nonBlankOrNull(this.customCoverUrl);
    return custom !== null ? custom : ConflictBookSummary.nonBlankOrNull(this.coverUrl);
  }

  private static nonBlankOrNull(value: string | null): string | null {
    return (value !== null && value.trim().length > 0) ? value : null;
  }
}

/** 上游 `data class BookshelfConflict`（candidates 上游是不可变列表，本端用数组） */
export class BookshelfConflict {
  incoming: ConflictBookSummary;
  candidates: ConflictBookSummary[];

  constructor(incoming: ConflictBookSummary, candidates: ConflictBookSummary[]) {
    this.incoming = incoming;
    this.candidates = candidates;
  }
}

/**
 * 上游 `interface FindBookshelfConflictUseCase` 的端口投影（同名，待真身落地后换成 import）。
 */
export interface FindBookshelfConflictUseCase {
  execute(book: Book): Promise<BookshelfConflict | null>;
}

/**
 * 上游 `sealed interface AddToBookshelfResult`：ArkTS 没有 sealed，
 * 按 BookInfoContract 的既有做法改成「kind 常量 + 载荷字段 + 静态构造」。
 */
export class AddToBookshelfResult {
  static readonly ADDED: number = 0;
  static readonly CONFLICT: number = 1;

  readonly kind: number;
  readonly conflict: BookshelfConflict | null;

  private constructor(kind: number, conflict: BookshelfConflict | null) {
    this.kind = kind;
    this.conflict = conflict;
  }

  /** 已直接加入书架。 */
  static added(): AddToBookshelfResult {
    return new AddToBookshelfResult(AddToBookshelfResult.ADDED, null);
  }

  /** 发现疑似同一作品，需要用户先选择共存还是迁移。 */
  static ofConflict(conflict: BookshelfConflict): AddToBookshelfResult {
    return new AddToBookshelfResult(AddToBookshelfResult.CONFLICT, conflict);
  }
}

export class AddToBookshelfUseCase {
  private readonly bookRepository: BookRepository;
  private readonly findBookshelfConflictUseCase: FindBookshelfConflictUseCase;

  constructor(bookRepository: BookRepository, findBookshelfConflictUseCase: FindBookshelfConflictUseCase) {
    this.bookRepository = bookRepository;
    this.findBookshelfConflictUseCase = findBookshelfConflictUseCase;
  }

  async execute(book: SearchBook): Promise<AddToBookshelfResult> {
    const b: Book = book.toBook();
    removeType(b, BookType.notShelf);
    const conflict: BookshelfConflict | null = await this.findBookshelfConflictUseCase.execute(b);
    if (conflict !== null) {
      return AddToBookshelfResult.ofConflict(conflict);
    }
    if (b.order === 0) {
      b.order = (await AddToBookshelfUseCase.minOrder(this.bookRepository)) - 1;
    }
    await this.bookRepository.insert(b);
    if (Book.isVideo(b)) {
      // TODO(接入): 上游 help/book/VideoBookPreloader.preload(bookUrl) 未移植（产品树无视频书预加载器），
      // 视频书加入书架后不会预热详情/目录，播放页打开时仍要现拉。
    }
    return AddToBookshelfResult.added();
  }

  /**
   * 上游 BookRepository.getMinOrder()（`select min(order) from books`）。
   * 产品 data/repository/BookRepository.ets 没有暴露这个查询，也不在本批写域内，故用 getAll 现算；
   * 空书架返回 0，与 Room Cursor.getInt(NULL)=0 的口径一致。
   */
  private static async minOrder(bookRepository: BookRepository): Promise<number> {
    const books: Book[] = await bookRepository.getAll();
    let min: number = 0;
    let seen: boolean = false;
    for (const book of books) {
      if (!seen || book.order < min) {
        min = book.order;
        seen = true;
      }
    }
    return min;
  }
}
