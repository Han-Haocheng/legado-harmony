import { Book } from '../../data/entities/Book';
import { BookChapter } from '../../data/entities/BookChapter';
import { BookSource } from '../../data/entities/BookSource';
import { ChangeSourceMigrationOptions } from '../../domain/model/ChangeSourceMigrationOptions';
import { BookMigrationSupportPort, migrateInto } from './BookMigration';

/**
 * 上游 domain/usecase/ChangeBookSourceUseCase.kt（249 行）的 1:1 落地。
 *
 * 四个入口：applyMigration（只搬数据）/ changeTo（事务里换书 + 搬阅读会话）/
 * batchChangeTo（逐本换源，local 与同源跳过、搜索或目录失败计 failed）/
 * prepareBatchChange（逐本 × 逐源预览候选，可并发，结果按原顺序）。
 *
 * TODO(接入)：
 *  1. 上游 `ChangeSourceMigrationOptions` 是 domain 里的 data class；产品只有
 *     domain/model/ChangeSourceMigrationOptions.ets 的定义（字段逐个对齐），本文件直接复用；
 *  2. AppDatabase.withTransaction / BookDao / BookChapterDao / ReadRecordRepository.reassignBookReadSessions /
 *     BookHelp.clearCache|updateCacheFolder / ReadBook.onChapterListUpdated / WebBook 三个 await 入口
 *     全部收成端口；装配见 ui/book/info/ChangeSourcePorts.ets（事务、reassign 已落地；
 *     onChapterListUpdated 返回 false = 没有接收方，降级进 ChangeBookSourceResult.warnings）；
 *  3. 上游 mapAsync(concurrency) 做有序并发；本端先串行（顺序与结果不变、吞吐不同），
 *     并发池落地后再按 concurrency 恢复；
 *  4. 上游 `runCatching{...}.onFailure { AppLog.put(...) }` 的日志收进 ChangeSourceLogPort，抛错语义保持。
 */
export class ChangeBookSourceResult {
  oldBookUrl: string;
  book: Book;
  /** 换源已提交、但上游有、本端做不到的通知（例如章节列表变更通知没有阅读器接收方）。空数组 = 全送达。 */
  warnings: string[];

  constructor(oldBookUrl: string, book: Book, warnings: string[] = []) {
    this.oldBookUrl = oldBookUrl;
    this.book = book;
    this.warnings = warnings;
  }
}

export class BatchChangeBookSourceResult {
  changedCount: number;
  failedCount: number;
  skippedCount: number;
  /** 已成功换源、但通知类能力缺失的降级项（逐本累积，页面必须显示）。 */
  warnings: string[];

  constructor(changedCount: number, failedCount: number, skippedCount: number, warnings: string[] = []) {
    this.changedCount = changedCount;
    this.failedCount = failedCount;
    this.skippedCount = skippedCount;
    this.warnings = warnings;
  }
}

export class BatchChangeSourceCandidate {
  source: BookSource;
  book: Book;
  chapterCount: number;

  constructor(source: BookSource, book: Book, chapterCount: number) {
    this.source = source;
    this.book = book;
    this.chapterCount = chapterCount;
  }
}

/** 上游 `enum class BatchChangeSourcePreviewStatus` */
export class BatchChangeSourcePreviewStatus {
  static readonly MATCHED: string = 'Matched';
  static readonly NOT_FOUND: string = 'NotFound';
  static readonly SKIPPED: string = 'Skipped';
}

export class BatchChangeSourcePreviewItem {
  oldBook: Book;
  candidates: BatchChangeSourceCandidate[];
  selectedCandidateIndex: number;
  status: string;

  constructor(oldBook: Book, candidates: BatchChangeSourceCandidate[] = [], selectedCandidateIndex: number = 0,
    status: string = BatchChangeSourcePreviewStatus.NOT_FOUND) {
    this.oldBook = oldBook;
    this.candidates = candidates;
    this.selectedCandidateIndex = selectedCandidateIndex;
    this.status = status;
  }

  get selectedCandidate(): BatchChangeSourceCandidate | null {
    return this.selectedCandidateIndex >= 0 && this.selectedCandidateIndex < this.candidates.length
      ? this.candidates[this.selectedCandidateIndex] : null;
  }

  get canMigrate(): boolean {
    return this.status === BatchChangeSourcePreviewStatus.MATCHED && this.selectedCandidate !== null;
  }
}

export interface ChangeSourceDatabasePort {
  withTransaction<T>(action: () => Promise<T>): Promise<T>;
}

export interface ChangeSourceBookDaoPort {
  delete(book: Book): Promise<void>;

  insert(book: Book): Promise<void>;
}

export interface ChangeSourceChapterDaoPort {
  delByBook(bookUrl: string): Promise<void>;

  insert(bookUrl: string, chapters: BookChapter[]): Promise<void>;
}

export interface ChangeSourceReadRecordPort {
  reassignBookReadSessions(oldBook: Book, newBook: Book): Promise<void>;
}

export interface ChangeSourceSettingsPort {
  replaceEnableDefault(): boolean;

  chineseConverterType(): number;
}

export interface ChangeSourceHelpPort {
  clearCache(book: Book): Promise<void>;

  updateCacheFolder(oldBook: Book, newBook: Book): Promise<void>;
}

export interface ChangeSourceReadBookPort {
  /** 上游 `ReadBook.onChapterListUpdated(book)`：把新书刷进阅读器内存态。返回 false = 通知未送达（调用方必须感知）。 */
  onChapterListUpdated(book: Book): boolean;
}

export interface ChangeSourceWebBookPort {
  preciseSearchAwait(source: BookSource, name: string, author: string): Promise<Book | null>;

  getBookInfoAwait(source: BookSource, book: Book): Promise<Book>;

  getChapterListAwait(source: BookSource, book: Book): Promise<BookChapter[]>;
}

export interface ChangeSourceLogPort {
  put(message: string, error: Error | null, toast: boolean): void;
}

export class ChangeBookSourceUseCase {
  private readonly database: ChangeSourceDatabasePort;
  private readonly bookDao: ChangeSourceBookDaoPort;
  private readonly bookChapterDao: ChangeSourceChapterDaoPort;
  private readonly otherSettings: ChangeSourceSettingsPort;
  private readonly readSettings: ChangeSourceSettingsPort;
  private readonly readRecordRepository: ChangeSourceReadRecordPort;
  private readonly help: ChangeSourceHelpPort;
  private readonly readBook: ChangeSourceReadBookPort;
  private readonly webBook: ChangeSourceWebBookPort;
  private readonly support: BookMigrationSupportPort;
  private readonly appLog: ChangeSourceLogPort;

  constructor(database: ChangeSourceDatabasePort, bookDao: ChangeSourceBookDaoPort,
    bookChapterDao: ChangeSourceChapterDaoPort, otherSettings: ChangeSourceSettingsPort,
    readSettings: ChangeSourceSettingsPort, readRecordRepository: ChangeSourceReadRecordPort,
    help: ChangeSourceHelpPort, readBook: ChangeSourceReadBookPort, webBook: ChangeSourceWebBookPort,
    support: BookMigrationSupportPort, appLog: ChangeSourceLogPort) {
    this.database = database;
    this.bookDao = bookDao;
    this.bookChapterDao = bookChapterDao;
    this.otherSettings = otherSettings;
    this.readSettings = readSettings;
    this.readRecordRepository = readRecordRepository;
    this.help = help;
    this.readBook = readBook;
    this.webBook = webBook;
    this.support = support;
    this.appLog = appLog;
  }

  async applyMigration(oldBook: Book, newBook: Book, chapters: BookChapter[],
    options: ChangeSourceMigrationOptions): Promise<Book> {
    await migrateInto(oldBook, newBook, chapters, options, this.otherSettings.replaceEnableDefault(),
      this.readSettings.chineseConverterType(), this.support);
    return newBook;
  }

  async changeTo(oldBook: Book, newBook: Book, chapters: BookChapter[],
    options: ChangeSourceMigrationOptions): Promise<ChangeBookSourceResult> {
    const oldBookUrl: string = oldBook.bookUrl;
    const warnings: string[] = [];
    await this.applyMigration(oldBook, newBook, chapters, options);
    if (options.deleteDownloadedChapters) {
      await this.help.clearCache(oldBook);
    } else if (oldBook.bookUrl !== newBook.bookUrl) {
      await this.help.updateCacheFolder(oldBook, newBook);
    }
    await this.database.withTransaction(async (): Promise<void> => {
      await this.bookChapterDao.delByBook(oldBook.bookUrl);
      await this.bookDao.delete(oldBook);
      await this.bookDao.insert(newBook);
      if (options.migrateChapters) {
        await this.bookChapterDao.insert(newBook.bookUrl, chapters);
      }
      // 旧书已从书架删除，它的阅读会话必须跟着改挂到新副本，否则新副本的时长会从零开始。
      await this.readRecordRepository.reassignBookReadSessions(oldBook, newBook);
    });
    if (options.migrateChapters) {
      // 上游 ReadBook.onChapterListUpdated(book)：刷新阅读器内存态。本端口返回 false = 没有接收方，
      // 不许静默成功：记 error 并把降级带回调用方（换源本身已提交，不能因此抛错说换源失败）。
      if (!this.readBook.onChapterListUpdated(newBook)) {
        const warning: string = '章节列表变更通知未送达：本端没有常驻阅读器（阅读页打开时从库重读目录）';
        this.appLog.put(warning, new Error(warning), false);
        warnings.push(warning);
      }
    }
    return new ChangeBookSourceResult(oldBookUrl, newBook, warnings);
  }

  async batchChangeTo(books: Book[], source: BookSource, options: ChangeSourceMigrationOptions,
    onProgress: (current: number, total: number, bookName: string) => void): Promise<BatchChangeBookSourceResult> {
    let changedCount: number = 0;
    let failedCount: number = 0;
    let skippedCount: number = 0;
    const warnings: string[] = [];
    for (let index: number = 0; index < books.length; index++) {
      const book: Book = books[index];
      onProgress(index + 1, books.length, book.name);
      if (Book.isLocal(book) || book.origin === source.bookSourceUrl) {
        skippedCount++;
        continue;
      }
      let newBook: Book | null = null;
      try {
        newBook = await this.webBook.preciseSearchAwait(source, book.name, book.author);
      } catch (err) {
        this.appLog.put('搜索书籍出错\n' + (err as Error).message, err as Error, true);
      }
      if (newBook === null) {
        failedCount++;
        continue;
      }
      const target: Book = newBook;
      let infoLoaded: boolean = true;
      try {
        if (target.tocUrl.length === 0) {
          await this.webBook.getBookInfoAwait(source, target);
        }
      } catch (err) {
        this.appLog.put('获取书籍详情出错\n' + (err as Error).message, err as Error, true);
        infoLoaded = false;
      }
      if (!infoLoaded) {
        failedCount++;
        continue;
      }
      let chapters: BookChapter[] | null = null;
      try {
        chapters = await this.webBook.getChapterListAwait(source, target);
      } catch (err) {
        this.appLog.put('获取目录出错\n' + (err as Error).message, err as Error, true);
      }
      if (chapters === null) {
        failedCount++;
      } else {
        const changed: ChangeBookSourceResult = await this.changeTo(book, target, chapters, options);
        for (const warning of changed.warnings) {
          warnings.push(warning);
        }
        changedCount++;
      }
    }
    return new BatchChangeBookSourceResult(changedCount, failedCount, skippedCount, warnings);
  }

  /** 上游按 concurrency 有序并发；本端串行（见 TODO 3），顺序与结果不变。 */
  async prepareBatchChange(books: Book[], sources: BookSource[], concurrency: number,
    onProgress: (current: number, total: number, bookName: string) => void): Promise<BatchChangeSourcePreviewItem[]> {
    const items: BatchChangeSourcePreviewItem[] = [];
    for (let index: number = 0; index < books.length; index++) {
      const book: Book = books[index];
      onProgress(index + 1, books.length, book.name);
      if (Book.isLocal(book)) {
        items.push(new BatchChangeSourcePreviewItem(book, [], 0, BatchChangeSourcePreviewStatus.SKIPPED));
        continue;
      }
      const candidates: BatchChangeSourceCandidate[] = [];
      for (const source of sources) {
        if (source.bookSourceUrl === book.origin) {
          continue;
        }
        const candidate: BatchChangeSourceCandidate | null = await this.findBookInSource(book, source);
        if (candidate !== null) {
          candidates.push(candidate);
        }
      }
      if (candidates.length === 0) {
        items.push(new BatchChangeSourcePreviewItem(book));
      } else {
        items.push(new BatchChangeSourcePreviewItem(book, candidates, 0,
          BatchChangeSourcePreviewStatus.MATCHED));
      }
    }
    return items;
  }

  private async findBookInSource(oldBook: Book, source: BookSource): Promise<BatchChangeSourceCandidate | null> {
    let newBook: Book | null = null;
    try {
      newBook = await this.webBook.preciseSearchAwait(source, oldBook.name, oldBook.author);
    } catch (err) {
      this.appLog.put('搜索书籍出错\n' + (err as Error).message, err as Error, true);
      return null;
    }
    if (newBook === null) {
      return null;
    }
    const chapters: BookChapter[] | null = await this.loadCandidateChapters(source, newBook);
    if (chapters === null) {
      return null;
    }
    return new BatchChangeSourceCandidate(source, newBook, chapters.length);
  }

  async loadCandidateChapters(source: BookSource, book: Book): Promise<BookChapter[] | null> {
    let infoLoaded: boolean = true;
    try {
      if (book.tocUrl.length === 0) {
        await this.webBook.getBookInfoAwait(source, book);
      }
    } catch (err) {
      this.appLog.put('获取书籍详情出错\n' + (err as Error).message, err as Error, true);
      infoLoaded = false;
    }
    if (!infoLoaded) {
      return null;
    }
    let chapters: BookChapter[] | null = null;
    try {
      chapters = await this.webBook.getChapterListAwait(source, book);
    } catch (err) {
      this.appLog.put('获取目录出错\n' + (err as Error).message, err as Error, true);
    }
    if (chapters === null) {
      return null;
    }
    book.totalChapterNum = chapters.length;
    return chapters;
  }
}
