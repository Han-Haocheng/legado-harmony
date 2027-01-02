import { BookType } from '../../constant/BookType';
import { Book } from '../../data/entities/Book';
import { SearchBook } from '../../data/entities/SearchBook';
import { BookRepository } from '../../data/repository/BookRepository';
import { removeType } from './ResolveBookshelfConflictUseCase';
import { BookshelfConflict, ConflictBookSummary } from '../model/BookshelfConflict';
import { VideoBookPreloader } from '../../help/book/VideoBookPreloader';

/**
 * 上游 domain/usecase/AddToBookshelfUseCase.kt（41 行）的 1:1 落地。
 *
 * TODO(接入)：
 *  1. ConflictBookSummary / BookshelfConflict 已归位到 domain/model/BookshelfConflict.ets（本文件 import）；
 *  2. 上游 domain/usecase/FindBookshelfConflictUseCase.kt 未移植（产品 ui/book/info/BookInfoViewModel.ets
 *     只有注释提到它）→ 这里按同名声明端口，只要 execute(book)。
 * 视频书加入书架后调用上游 `help/book/VideoBookPreloader.preload(bookUrl)` 预热详情/目录；
 * 其 deps 由组合根经 `VideoBookPreloader.configure(deps)` 注入（未注入时 preload 静默不预热，见 help/book/VideoBookPreloader.ets）。
 */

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
      // 视频书加入书架后先把详情/目录补齐，播放页打开时就不必再等
      VideoBookPreloader.preload(b.bookUrl);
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
