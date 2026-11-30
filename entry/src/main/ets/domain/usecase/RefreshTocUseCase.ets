import { Book } from '../../data/entities/Book';
import { BookChapter } from '../../data/entities/BookChapter';
import { BookSource } from '../../data/entities/BookSource';
import { BookType } from '../../constant/BookType';
import { removeType } from './ResolveBookshelfConflictUseCase';

/**
 * 上游 domain/usecase/RefreshTocUseCase.kt（63 行）的 1:1 落地。
 *
 * 流程照抄：取书 → 缺书源时标 updateError 后抛错 → 拉详情/跑前置 JS → 拉目录 →
 * 同步旧书状态、清 updateError、打标签分组规则 → 书未换 url 就 update，换过就 replace + 搬缓存目录 →
 * 删旧目录、插新目录 → 通知阅读器章节列表已更新 → 回调 onSuccess。
 * 失败分支必须「先把书标成 updateError 再返回失败」（上游 onFailure 里重读一次书，避免用脏对象）。
 *
 * TODO(接入)：上游这些依赖在产品树都没有对应实现，全部收成端口：
 *  WebBook（getBookInfoAwait / runPreUpdateJs / getChapterListAwait）、
 *  BookRepository 的 replace / deleteChaptersByBook / insertChapters、
 *  Book 扩展 sync / addType / isUpError、BookHelp.updateCacheFolder、applyTagGroupRulesForBook、
 *  ReadBook.onChapterListUpdated。端口落地前本用例不可调用。
 */
export interface RefreshTocRepositoryPort {
  getBook(bookUrl: string): Promise<Book | null>;

  update(book: Book): Promise<void>;

  /** 书 url 变了（换源）时的整行替换 */
  replace(oldBook: Book, newBook: Book): Promise<void>;

  deleteChaptersByBook(bookUrl: string): Promise<void>;

  insertChapters(bookUrl: string, chapters: BookChapter[]): Promise<void>;
}

export interface RefreshTocSourcePort {
  getBookSource(bookSourceUrl: string): Promise<BookSource | null>;
}

export interface RefreshTocWebBookPort {
  getBookInfoAwait(source: BookSource, book: Book): Promise<Book>;

  runPreUpdateJs(source: BookSource, book: Book): Promise<void>;

  /** 上游返回 Result：失败时抛错 */
  getChapterListAwait(source: BookSource, book: Book): Promise<BookChapter[]>;
}

export interface RefreshTocBookSupportPort {
  sync(book: Book, oldBook: Book): void;

  isUpError(book: Book): boolean;

  addType(book: Book, type: number): void;

  applyTagGroupRulesForBook(book: Book): void;

  updateCacheFolder(oldBook: Book, newBook: Book): Promise<void>;

  onChapterListUpdated(book: Book): void;
}

/** 上游 `Result<Unit>`：ArkTS 没有 Result，改用显式成败对象，失败带 message。 */
export class RefreshTocResult {
  success: boolean;
  message: string;

  constructor(success: boolean, message: string) {
    this.success = success;
    this.message = message;
  }
}

export class RefreshTocUseCase {
  private readonly bookRepository: RefreshTocRepositoryPort;
  private readonly bookSourceRepository: RefreshTocSourcePort;
  private readonly webBook: RefreshTocWebBookPort;
  private readonly bookSupport: RefreshTocBookSupportPort;

  constructor(bookRepository: RefreshTocRepositoryPort, bookSourceRepository: RefreshTocSourcePort,
    webBook: RefreshTocWebBookPort, bookSupport: RefreshTocBookSupportPort) {
    this.bookRepository = bookRepository;
    this.bookSourceRepository = bookSourceRepository;
    this.webBook = webBook;
    this.bookSupport = bookSupport;
  }

  async execute(bookUrl: string,
    onSuccess: (source: BookSource, book: Book) => Promise<void> = async (source: BookSource, book: Book): Promise<void> => {}): Promise<RefreshTocResult> {
    try {
      const book: Book | null = await this.bookRepository.getBook(bookUrl);
      if (book === null) {
        throw new Error('Book not found');
      }
      const source: BookSource | null = await this.bookSourceRepository.getBookSource(book.origin);
      if (source === null) {
        if (!this.bookSupport.isUpError(book)) {
          this.bookSupport.addType(book, BookType.updateError);
          await this.bookRepository.update(book);
        }
        throw new Error('Source not found');
      }

      const oldBook: Book = RefreshTocUseCase.copyBook(book);
      if (book.tocUrl.trim().length === 0) {
        await this.webBook.getBookInfoAwait(source, book);
      } else {
        await this.webBook.runPreUpdateJs(source, book);
      }
      const toc: BookChapter[] = await this.webBook.getChapterListAwait(source, book);
      this.bookSupport.sync(book, oldBook);
      removeType(book, BookType.updateError);
      this.bookSupport.applyTagGroupRulesForBook(book);
      if (book.bookUrl === bookUrl) {
        await this.bookRepository.update(book);
      } else {
        await this.bookRepository.replace(oldBook, book);
        await this.bookSupport.updateCacheFolder(oldBook, book);
      }
      await this.bookRepository.deleteChaptersByBook(bookUrl);
      await this.bookRepository.insertChapters(book.bookUrl, toc);
      this.bookSupport.onChapterListUpdated(book);
      await onSuccess(source, book);
      return new RefreshTocResult(true, '');
    } catch (err) {
      const error: Error = err as Error;
      // 上游 onFailure：重读一次书再标 updateError（不看前面被改到一半的对象）
      const book: Book | null = await this.bookRepository.getBook(bookUrl);
      if (book !== null) {
        this.bookSupport.addType(book, BookType.updateError);
        await this.bookRepository.update(book);
      }
      return new RefreshTocResult(false, error.message);
    }
  }

  /** 上游 `book.copy()`：data class 浅拷贝，这里逐字段复制实体。 */
  private static copyBook(book: Book): Book {
    const copy: Book = new Book();
    copy.bookUrl = book.bookUrl;
    copy.tocUrl = book.tocUrl;
    copy.name = book.name;
    copy.author = book.author;
    copy.origin = book.origin;
    copy.originName = book.originName;
    copy.type = book.type;
    copy.group = book.group;
    copy.order = book.order;
    copy.totalChapterNum = book.totalChapterNum;
    copy.latestChapterTitle = book.latestChapterTitle;
    copy.durChapterIndex = book.durChapterIndex;
    copy.durChapterTitle = book.durChapterTitle;
    copy.durChapterPos = book.durChapterPos;
    copy.durChapterTime = book.durChapterTime;
    copy.wordCount = book.wordCount;
    copy.canUpdate = book.canUpdate;
    copy.customCoverUrl = book.customCoverUrl;
    copy.customTag = book.customTag;
    copy.customIntro = book.customIntro;
    copy.remark = book.remark;
    copy.readConfig = book.readConfig;
    return copy;
  }
}
