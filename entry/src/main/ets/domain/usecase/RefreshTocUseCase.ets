import { Book } from '../../data/entities/Book';
import { BookChapter } from '../../data/entities/BookChapter';
import { BookSource } from '../../data/entities/BookSource';
import { BookType } from '../../constant/BookType';
import { addType } from '../../help/book/BookExtensions';
import { removeType } from './ResolveBookshelfConflictUseCase';

/**
 * 上游 \`domain/usecase/RefreshTocUseCase.kt\`（63 行，pin 2e2c63c3a7d2786719919fd0b11a197af9cf29bd）的 1:1 落地。
 *
 * 逐行映射（左 = 上游行号）：
 *   22-25 execute(bookUrl, onSuccess): Result<Unit> -> execute(bookUrl, onSuccess): Promise<RefreshTocResult>
 *   26    bookRepository.getBook(bookUrl) ?: throw Exception("Book not found")
 *   27    bookSourceRepository.getBookSource(book.origin)
 *   28-34 source == null -> isUpError 判定 -> addType(updateError) + update -> throw Exception("Source not found")
 *   36    oldBook = book.copy()
 *   37-41 tocUrl 为空 -> getBookInfoAwait；否则 -> runPreUpdateJs
 *   42    toc = getChapterListAwait(...).getOrThrow()
 *   43    book.sync(oldBook)
 *   44    book.removeType(BookType.updateError)
 *   45    applyTagGroupRulesForBook(book)
 *   46-51 bookUrl 未变 -> update；变了 -> replace + BookHelp.updateCacheFolder
 *   52-53 deleteChaptersByBook(bookUrl) -> insertChapters(...)
 *   54    ReadBook.onChapterListUpdated(book)
 *   55    onSuccess(source, book)
 *   56-62 onFailure：ensureActive() + getBook 重读 -> addType(updateError) + update
 *
 * 形态差异（内部实现，AGENTS.md 允许，非语义差异）：
 *   1. 上游 \`Result<Unit>\` -> \`RefreshTocResult\`（含落库读数），因为上游把失败吞进 onFailure、
 *      调用方拿不到可断言的结果；本端把「成功/失败 + 章数 + 新增章数」显式返回（错误处理细节）。
 *   2. suspend -> Promise；coroutineContext.ensureActive() 无对应物（Promise 无协作取消点），去掉。
 *   3. WebBook / BookHelp / ReadBook / Book.sync / applyTagGroupRulesForBook 五处外部能力收成端口
 *      （上游这些是 object 单例 / 扩展函数）；装配见 ui/main/bookshelf/RefreshTocPorts.ets。
 */

/** 上游 :26 \`throw Exception("Book not found")\`：文案逐字保留（调用方与用例按它断言） */
export const REFRESH_TOC_BOOK_NOT_FOUND: string = 'Book not found';
/** 上游 :33 \`throw Exception("Source not found")\` */
export const REFRESH_TOC_SOURCE_NOT_FOUND: string = 'Source not found';

/** \`ReadBook.onChapterListUpdated\` 未送达时的降级文案（换源用例同款口径：不许静默成功） */
export const REFRESH_TOC_WARN_NO_READER: string =
  '章节列表变更通知未送达：本端没有常驻阅读器（阅读页打开时从库重读目录）';

/** 上游 \`Result<Unit>\` 的可断言替身：成功标志 + 失败原因 + 落库读数 */
export class RefreshTocResult {
  bookUrl: string;
  success: boolean;
  /** 失败原因（成功为空串）；两处上游文案见 REFRESH_TOC_BOOK_NOT_FOUND / REFRESH_TOC_SOURCE_NOT_FOUND */
  errorMessage: string;
  /** 落库后的 totalChapterNum（失败时为 0） */
  totalChapterNum: number;
  /** 落库后的 lastCheckCount（= 本次检测出的新增章数；失败时为 0） */
  newChapterCount: number;
  /** 已提交、但通知类能力缺失的降级项 */
  warnings: string[];

  constructor(bookUrl: string, success: boolean, errorMessage: string, totalChapterNum: number,
    newChapterCount: number, warnings: string[] = []) {
    this.bookUrl = bookUrl;
    this.success = success;
    this.errorMessage = errorMessage;
    this.totalChapterNum = totalChapterNum;
    this.newChapterCount = newChapterCount;
    this.warnings = warnings;
  }
}

/** 上游 data/repository/BookRepository（本用例用到 5 个成员） */
export interface RefreshTocBookRepositoryPort {
  /** 上游 suspend fun getBook(bookUrl): Book?（BookRepository.kt:120） */
  getBook(bookUrl: string): Promise<Book | null>;

  /** 上游 suspend fun update(vararg book)（BookRepository.kt:173） */
  update(book: Book): Promise<void>;

  /** 上游 suspend fun replace(oldBook, newBook)（BookRepository.kt:236 -> BookDao.replace） */
  replace(oldBook: Book, newBook: Book): Promise<void>;

  /** 上游 suspend fun deleteChaptersByBook(bookUrl)（BookRepository.kt:248） */
  deleteChaptersByBook(bookUrl: string): Promise<void>;

  /** 上游 suspend fun insertChapters(vararg chapters)（BookRepository.kt:212）；本端按 bookUrl 批量插（产品 DAO 签名） */
  insertChapters(bookUrl: string, chapters: BookChapter[]): Promise<void>;
}

/** 上游 data/repository/BookSourceRepository.getBookSource(key)（:28 调用点） */
export interface RefreshTocBookSourcePort {
  getBookSource(key: string): Promise<BookSource | null>;
}

/** 上游 model/webBook/WebBook 的三个 await 入口（:38 / :41 / :42） */
export interface RefreshTocWebBookPort {
  /** 上游 suspend fun getBookInfoAwait(bookSource, book, canReName = true): Book */
  getBookInfoAwait(bookSource: BookSource, book: Book): Promise<Book>;

  /** 上游 suspend fun runPreUpdateJs(bookSource, book): Result<Unit>（本端失败即抛） */
  runPreUpdateJs(bookSource: BookSource, book: Book): Promise<void>;

  /** 上游 suspend fun getChapterListAwait(bookSource, book, runPerJs = false): Result<List<BookChapter>> */
  getChapterListAwait(bookSource: BookSource, book: Book): Promise<BookChapter[]>;
}

/** 上游 :43 \`book.sync(oldBook)\`（help/book/BookExtensions.kt:550，要重读当前库行） */
export interface RefreshTocBookSyncPort {
  sync(book: Book, oldBook: Book): Promise<void>;
}

/** 上游 :50 \`BookHelp.updateCacheFolder(oldBook, book)\`（BookHelp.kt:135-157） */
export interface RefreshTocHelpPort {
  updateCacheFolder(oldBook: Book, newBook: Book): Promise<void>;
}

/** 上游 :45 \`applyTagGroupRulesForBook(book)\`（BookExtensions.kt:431-497 的单书入口） */
export interface RefreshTocTagGroupPort {
  applyTagGroupRulesForBook(book: Book): Promise<void>;
}

/** 上游 :54 \`ReadBook.onChapterListUpdated(book)\`；返回 false = 没有接收方（调用方必须感知） */
export interface RefreshTocReadBookPort {
  onChapterListUpdated(book: Book): boolean;
}

/** 上游 :57-61 的失败日志落点（AppLog.put）；本端 utils/AppLog 只有 hilog 门面 */
export interface RefreshTocLogPort {
  put(message: string, error: Error | null, toast: boolean): void;
}

const NOOP_ON_SUCCESS = async (_source: BookSource, _book: Book): Promise<void> => {};

export class RefreshTocUseCase {
  private readonly bookRepository: RefreshTocBookRepositoryPort;
  private readonly bookSourceRepository: RefreshTocBookSourcePort;
  private readonly webBook: RefreshTocWebBookPort;
  private readonly bookSync: RefreshTocBookSyncPort;
  private readonly help: RefreshTocHelpPort;
  private readonly tagGroupRules: RefreshTocTagGroupPort;
  private readonly readBook: RefreshTocReadBookPort;
  private readonly log: RefreshTocLogPort;

  constructor(bookRepository: RefreshTocBookRepositoryPort, bookSourceRepository: RefreshTocBookSourcePort,
    webBook: RefreshTocWebBookPort, bookSync: RefreshTocBookSyncPort, help: RefreshTocHelpPort,
    tagGroupRules: RefreshTocTagGroupPort, readBook: RefreshTocReadBookPort, log: RefreshTocLogPort) {
    this.bookRepository = bookRepository;
    this.bookSourceRepository = bookSourceRepository;
    this.webBook = webBook;
    this.bookSync = bookSync;
    this.help = help;
    this.tagGroupRules = tagGroupRules;
    this.readBook = readBook;
    this.log = log;
  }

  /** 上游 \`suspend fun execute(bookUrl: String, onSuccess: suspend (BookSource, Book) -> Unit = { _, _ -> })\` */
  async execute(bookUrl: string,
    onSuccess: (source: BookSource, book: Book) => Promise<void> = NOOP_ON_SUCCESS): Promise<RefreshTocResult> {
    try {
      const book: Book | null = await this.bookRepository.getBook(bookUrl);
      if (book === null) {
        throw new Error(REFRESH_TOC_BOOK_NOT_FOUND);
      }
      const source: BookSource | null = await this.bookSourceRepository.getBookSource(book.origin);
      if (source === null) {
        if (!Book.isUpError(book)) {
          addType(book, BookType.updateError);
          await this.bookRepository.update(book);
        }
        throw new Error(REFRESH_TOC_SOURCE_NOT_FOUND);
      }

      const oldBook: Book = Book.copyOf(book);
      if (book.tocUrl.length === 0) {
        await this.webBook.getBookInfoAwait(source, book);
      } else {
        await this.webBook.runPreUpdateJs(source, book);
      }
      const toc: BookChapter[] = await this.webBook.getChapterListAwait(source, book);
      await this.bookSync.sync(book, oldBook);
      removeType(book, BookType.updateError);
      await this.tagGroupRules.applyTagGroupRulesForBook(book);
      if (book.bookUrl === bookUrl) {
        await this.bookRepository.update(book);
      } else {
        await this.bookRepository.replace(oldBook, book);
        await this.help.updateCacheFolder(oldBook, book);
      }
      await this.bookRepository.deleteChaptersByBook(bookUrl);
      // 上游 insertChapters(*toc)：每章自带（可能是新的）book.bookUrl，故这里传 book.bookUrl 而不是入参 bookUrl
      await this.bookRepository.insertChapters(book.bookUrl, toc);
      const warnings: string[] = [];
      if (!this.readBook.onChapterListUpdated(book)) {
        this.log.put(REFRESH_TOC_WARN_NO_READER, null, false);
        warnings.push(REFRESH_TOC_WARN_NO_READER);
      }
      await onSuccess(source, book);
      return new RefreshTocResult(bookUrl, true, '', book.totalChapterNum, book.lastCheckCount, warnings);
    } catch (err) {
      // 上游 onFailure：coroutineContext.ensureActive() 无对应物（Promise 无协作取消点）；
      // 其余两步（重读当前行 -> 标 updateError -> 落库）逐字对齐。
      const message: string = (err as Error).message;
      await this.markUpdateError(bookUrl);
      this.log.put('更新目录出错\n' + message, err as Error, true);
      return new RefreshTocResult(bookUrl, false, message, 0, 0, []);
    }
  }

  /** 上游 :58-61 \`bookRepository.getBook(bookUrl)?.let { addType(updateError); update(it) }\` */
  private async markUpdateError(bookUrl: string): Promise<void> {
    const book: Book | null = await this.bookRepository.getBook(bookUrl);
    if (book === null) {
      return;
    }
    addType(book, BookType.updateError);
    await this.bookRepository.update(book);
  }
}
