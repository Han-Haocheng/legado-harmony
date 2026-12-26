import { Book } from '../../data/entities/Book';
import { BookChapter } from '../../data/entities/BookChapter';
import { BookSource } from '../../data/entities/BookSource';
import { BookType } from '../../constant/BookType';
import { ChangeSourceMigrationOptions } from '../../domain/model/ChangeSourceMigrationOptions';

/**
 * ResolveBookshelfConflictUseCase —— 上游 domain/usecase/ResolveBookshelfConflictUseCase.kt（140 行）的 1:1 落地。
 *
 * 「加入书架时发现疑似同一作品」的两个方向：共存（coexist）/ 迁移（migrate）。与换源共用
 * ChangeBookSourceUseCase.changeTo，保证同一组迁移选项在换源、批量换源、加入书架冲突三个入口含义一致。
 * 阅读时长的处理是本题最容易写错的地方（照抄上游注释）：
 *   - 共存：两个副本都留在书架，阅读会话各按 bookUrl 记账，互不相干 → 只搬运用户勾选的书籍字段，
 *     **不搬运任何阅读记录**；
 *   - 迁移：等价于换源，旧书被删、阅读会话整体平移（changeTo 负责），是平移不是累加，不会双倍时长。
 *
 * 依赖用端口表达（同 domain/usecase/DeleteBooksUseCase.ets 的既有做法）：上游是构造注入
 * (bookRepository, bookSourceRepository, changeBookSourceUseCase)，WebBook 是进程级单例；
 * 本端把 WebBook 的两个 await 入口也收成端口，装配点在 ui/book/info/ChangeSourceUseCase.ets
 * （changeTo 的产品实现在那里，di 直接反引会形成 AppModule ↔ ui 的循环导入）。
 */

/** 书籍落库端口（上游 data/repository/BookRepository 的最小投影） */
export interface BookshelfConflictBookPort {
  getBook(bookUrl: string): Promise<Book | null>;

  getMinOrder(): Promise<number>;

  insert(book: Book): Promise<void>;

  /** 上游 `insertChapters(vararg chapters)`：产品侧 DAO 按 bookUrl 批量插，语义等价 */
  insertChapters(bookUrl: string, chapters: BookChapter[]): Promise<void>;
}

/** 书源端口（上游 data/repository/BookSourceRepository.getBookSource 的最小投影） */
export interface BookshelfConflictSourcePort {
  getBookSource(bookSourceUrl: string): Promise<BookSource | null>;
}

/** 换源端口（上游 domain/usecase/ChangeBookSourceUseCase.changeTo 的最小投影） */
export interface BookshelfConflictChangeSourcePort {
  changeTo(oldBook: Book, newBook: Book, chapters: BookChapter[],
    options: ChangeSourceMigrationOptions): Promise<void>;
}

/** 在线书端口（上游 model/webBook/WebBook 的两个 await 入口的最小投影） */
export interface BookshelfConflictWebBookPort {
  getBookInfoAwait(source: BookSource, book: Book): Promise<Book>;

  getChapterListAwait(source: BookSource, book: Book): Promise<BookChapter[]>;
}

/** 日志端口（上游 constant/AppLog.put） */
export interface BookshelfConflictLogPort {
  put(message: string, error: Error | null, toast: boolean): void;
}

/**
 * 迁移所需的目录拿不到。
 *
 * 迁移是破坏性操作（删旧书 + 重建目录 + 可能重置进度），因此目录不可用时必须中止而不是降级，
 * 由调用方向用户提示后让用户重试。
 */
export class BookTocUnavailableException extends Error {
  readonly bookName: string;
  readonly causeError: Error | null;

  constructor(bookName: string, cause: Error | null = null) {
    super('获取目录失败：' + bookName);
    this.name = 'BookTocUnavailableException';
    this.bookName = bookName;
    this.causeError = cause;
  }
}

/** 上游 help/book/Book.kt 的 Book.removeType(vararg types)：逐位取反清除。 */
export function removeType(book: Book, type: number): void {
  book.type = book.type & ~type;
}

/**
 * 上游 domain/usecase/BookMigration.kt 的 BookMigration.copyMigratableFieldsTo（共存方向，只从旧书往新书搬）。
 * migrateInto 分支不在本用例内（上游它属于换源用例），产品侧见 ui/book/info/ChangeSourceUseCase.applyMigration。
 */
export function copyMigratableFieldsTo(source: Book, target: Book,
  options: ChangeSourceMigrationOptions): void {
  if (options.migrateGroup) {
    target.group = source.group;
  }
  if (options.migrateCover) {
    target.customCoverUrl = source.customCoverUrl;
  }
  if (options.migrateCategory) {
    target.customTag = source.customTag;
  }
  if (options.migrateRemark) {
    target.customIntro = source.customIntro;
    target.remark = source.remark;
  }
  if (options.migrateAuthor) {
    target.author = source.author;
  }
  if (options.migrateReadConfig) {
    target.readConfig = source.readConfig;
  }
  if (options.migrateReadingProgress) {
    target.durChapterIndex = source.durChapterIndex;
    target.durChapterTitle = source.durChapterTitle;
    target.durChapterPos = source.durChapterPos;
    target.durChapterTime = source.durChapterTime;
  }
  if (target.wordCount === null || target.wordCount.trim().length === 0) {
    target.wordCount = source.wordCount;
  }
}

export class ResolveBookshelfConflictUseCase {
  private readonly bookRepository: BookshelfConflictBookPort;
  private readonly bookSourceRepository: BookshelfConflictSourcePort;
  private readonly changeBookSourceUseCase: BookshelfConflictChangeSourcePort;
  private readonly webBook: BookshelfConflictWebBookPort;
  private readonly appLog: BookshelfConflictLogPort;

  constructor(
    bookRepository: BookshelfConflictBookPort,
    bookSourceRepository: BookshelfConflictSourcePort,
    changeBookSourceUseCase: BookshelfConflictChangeSourcePort,
    webBook: BookshelfConflictWebBookPort,
    appLog: BookshelfConflictLogPort,
  ) {
    this.bookRepository = bookRepository;
    this.bookSourceRepository = bookSourceRepository;
    this.changeBookSourceUseCase = changeBookSourceUseCase;
    this.webBook = webBook;
    this.appLog = appLog;
  }

  /**
   * 共存：新书入架，按 options 从已有作品复制勾选的数据。
   * 共存既不删旧书、也不重置进度，目录只是「新书暂时没有章节」；拉不到就降级继续。
   */
  async coexist(existingBookUrl: string, newBook: Book, options: ChangeSourceMigrationOptions,
    chapters: BookChapter[] | null = null): Promise<Book> {
    const existing: Book | null = await this.bookRepository.getBook(existingBookUrl);
    let resolvedChapters: BookChapter[] = [];
    if (chapters !== null) {
      resolvedChapters = chapters;
    } else {
      try {
        resolvedChapters = await this.loadChapters(newBook);
      } catch (err) {
        const error: Error = err as Error;
        this.appLog.put('共存时获取目录失败，暂不写入目录', error, true);
        resolvedChapters = [];
      }
    }
    this.prepareNewBook(newBook);
    if (existing === null) {
      await this.insertBook(newBook, resolvedChapters);
      return newBook;
    }
    copyMigratableFieldsTo(existing, newBook, options);
    await this.insertBook(newBook, resolvedChapters);
    return newBook;
  }

  /**
   * 迁移：用新书替换书架已有作品，语义等同于换源。
   * 没有目录就替换等于用户丢进度，所以这里宁可与上游一样直接抛错中止。
   */
  async migrate(existingBookUrl: string, newBook: Book, options: ChangeSourceMigrationOptions,
    chapters: BookChapter[] | null = null): Promise<Book> {
    const existing: Book | null = await this.bookRepository.getBook(existingBookUrl);
    const resolvedChapters: BookChapter[] = chapters !== null ? chapters : await this.loadChapters(newBook);
    if (resolvedChapters.length === 0) {
      throw new BookTocUnavailableException(newBook.name);
    }
    this.prepareNewBook(newBook);
    if (existing === null) {
      await this.insertBook(newBook, resolvedChapters);
      return newBook;
    }
    await this.changeBookSourceUseCase.changeTo(existing, newBook, resolvedChapters, options);
    return newBook;
  }

  private prepareNewBook(newBook: Book): void {
    removeType(newBook, BookType.notShelf);
  }

  /**
   * 载入待加入书籍的目录。本地书没有书源 → 返回空目录；在线书失败必须抛
   * BookTocUnavailableException（上游同名语义），不能静默空目录。
   */
  private async loadChapters(newBook: Book): Promise<BookChapter[]> {
    const source: BookSource | null = await this.bookSourceRepository.getBookSource(newBook.origin);
    if (source === null) {
      return [];
    }
    if (newBook.tocUrl.trim().length === 0) {
      try {
        await this.webBook.getBookInfoAwait(source, newBook);
      } catch (err) {
        const error: Error = err as Error;
        this.appLog.put('获取书籍详情出错\n' + error.message, error, true);
      }
    }
    try {
      return await this.webBook.getChapterListAwait(source, newBook);
    } catch (err) {
      const error: Error = err as Error;
      this.appLog.put('获取目录出错\n' + error.message, error, true);
      throw new BookTocUnavailableException(newBook.name, error);
    }
  }

  private async insertBook(newBook: Book, chapters: BookChapter[]): Promise<void> {
    if (newBook.order === 0) {
      newBook.order = (await this.bookRepository.getMinOrder()) - 1;
    }
    await this.bookRepository.insert(newBook);
    if (chapters.length > 0) {
      await this.bookRepository.insertChapters(newBook.bookUrl, chapters);
    }
  }
}
