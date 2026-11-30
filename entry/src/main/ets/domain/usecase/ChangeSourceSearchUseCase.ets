import { Book } from '../../data/entities/Book';
import { BookChapter } from '../../data/entities/BookChapter';
import { BookSource } from '../../data/entities/BookSource';
import { SearchBook } from '../../data/entities/SearchBook';
import { BookSourcePartRef } from './SearchBooksUseCase';

/**
 * 上游 domain/usecase/ChangeSourceSearchUseCase.kt（379 行）的 1:1 落地。
 *
 * 「换源」两条链路：
 *  - search：书源分组 → 逐源按「书名精确 + 作者包含」过滤 → 可选加载书籍信息/目录/字数 →
 *    每出一本发一个 Result，每个源结束发一个 Progress，收尾发 Finished(isEmpty)；
 *  - refresh：已有搜索结果按 origin 回源 → 重新加载书籍信息（createResult 口径同上），
 *    失败的书静默跳过但仍计入 processed。
 *
 * TODO(接入)：
 *  1. 上游 ui.book.search.SearchScope / ui.book.changesource.ObservableSourceConfig / SourceHelp /
 *     appDb.bookSourceDao|searchBookDao 未移植 → SearchScopePort 与 SourceManagementPort（含删除书源、删搜索结果）；
 *  2. WebBook（searchBookAwait/getBookInfoAwait/getChapterListAwait/getContentAwait）、BookHelp.getDurChapter、
 *     ContentProcessor（get/getContent）、utils.internString 未移植 → 各自端口，签名按上游调用面写死；
 *  3. **并发降级**：上游 flatMapMerge(threadCount) 并发搜源/刷源，本端按列表顺序串行；顺序、计数、事件序列不变，
 *     只影响耗时（与 SearchBooksUseCase 同口径）；
 *  4. 上游 withTimeout(60000L) 由端口实现承担（本端只透传），CancellationException 语义随 Flow 丢失；
 *  5. `Flow<ChangeSourceSearchEvent>` → 回调式 onEvent；`sealed interface` → kind 常量类；
 *     getChapterListAwait 上游返回 Result（getOrThrow）→ 本端端口直接 reject。
 */
export class ChangeSourceSettings {
  checkAuthor: boolean;
  loadInfo: boolean;
  loadToc: boolean;
  loadWordCount: boolean;

  constructor(checkAuthor: boolean = true, loadInfo: boolean = false, loadToc: boolean = false,
    loadWordCount: boolean = false) {
    this.checkAuthor = checkAuthor;
    this.loadInfo = loadInfo;
    this.loadToc = loadToc;
    this.loadWordCount = loadWordCount;
  }
}

export class ChangeSourceSearchEvent {
  static readonly STARTED: string = 'started';
  static readonly PROGRESS: string = 'progress';
  static readonly RESULT: string = 'result';
  static readonly FINISHED: string = 'finished';

  readonly kind: string;
  readonly totalSources: number;
  readonly processedSources: number;
  readonly resultCount: number;
  readonly sourceName: string;
  readonly searchBook: SearchBook | null;
  readonly book: Book | null;
  readonly toc: BookChapter[] | null;
  readonly isEmpty: boolean;

  private constructor(kind: string, totalSources: number, processedSources: number, resultCount: number,
    sourceName: string, searchBook: SearchBook | null, book: Book | null, toc: BookChapter[] | null,
    isEmpty: boolean) {
    this.kind = kind;
    this.totalSources = totalSources;
    this.processedSources = processedSources;
    this.resultCount = resultCount;
    this.sourceName = sourceName;
    this.searchBook = searchBook;
    this.book = book;
    this.toc = toc;
    this.isEmpty = isEmpty;
  }

  static started(totalSources: number): ChangeSourceSearchEvent {
    return new ChangeSourceSearchEvent(ChangeSourceSearchEvent.STARTED, totalSources, 0, 0, '', null, null,
      null, false);
  }

  static progress(processedSources: number, totalSources: number, resultCount: number,
    sourceName: string): ChangeSourceSearchEvent {
    return new ChangeSourceSearchEvent(ChangeSourceSearchEvent.PROGRESS, totalSources, processedSources,
      resultCount, sourceName, null, null, null, false);
  }

  static result(searchBook: SearchBook, book: Book, toc: BookChapter[] | null): ChangeSourceSearchEvent {
    return new ChangeSourceSearchEvent(ChangeSourceSearchEvent.RESULT, 0, 0, 0, '', searchBook, book, toc, false);
  }

  static finished(isEmpty: boolean): ChangeSourceSearchEvent {
    return new ChangeSourceSearchEvent(ChangeSourceSearchEvent.FINISHED, 0, 0, 0, '', null, null, null, isEmpty);
  }
}

/** 上游 private data class LoadedSearchBook */
export class LoadedSearchBook {
  searchBook: SearchBook;
  book: Book;
  toc: BookChapter[] | null;

  constructor(searchBook: SearchBook, book: Book, toc: BookChapter[] | null = null) {
    this.searchBook = searchBook;
    this.book = book;
    this.toc = toc;
  }
}

/** 上游 ui.book.search.SearchScope.getBookSourceParts() */
export interface SearchScopePort {
  getBookSourceParts(): Promise<BookSourcePartRef[]>;
}

export interface ChangeSourceSearchGateway {
  getBookSource(bookSourceUrl: string): Promise<BookSource | null>;
}

export interface ChangeSourceSettingsGatewayPort {
  currentSettings(): ChangeSourceSettings;
}

export interface DownloadCacheSettingsGatewayPort {
  /** 上游 currentSettings.threadCount.coerceAtLeast(1) */
  threadCount(): number;
}

export interface ContentProcessorPort {
  /** 上游 ContentProcessor.getContent(oldBook, bookChapter, content, false) */
  getContent(book: Book, chapter: BookChapter, content: string, isHtml: boolean): Promise<string>;
}

export interface ContentProcessorFactoryPort {
  /** 上游 ContentProcessor.get(oldBook) */
  get(book: Book): Promise<ContentProcessorPort>;
}

export interface ChangeSourceWebBookPort {
  searchBookAwait(source: BookSource, name: string,
    filter: (name: string, author: string, kind: string | null) => boolean): Promise<SearchBook[]>;

  getBookInfoAwait(source: BookSource, book: Book): Promise<void>;

  getChapterListAwait(source: BookSource, book: Book): Promise<BookChapter[]>;

  getContentAwait(source: BookSource, book: Book, chapter: BookChapter, nextChapterUrl: string | null,
    needRefresh: boolean): Promise<string>;
}

export interface ChangeSourceBookHelpPort {
  /** 上游 BookHelp.getDurChapter(oldBook, chapters) */
  getDurChapter(oldBook: Book, chapters: BookChapter[]): Promise<number>;
}

/** 上游 SearchBook.toBook() / Book.toSearchBook() / Book.releaseHtmlData() / BookChapter.internString() */
export interface ChangeSourceBookSupportPort {
  toBook(searchBook: SearchBook): Book;

  toSearchBook(book: Book): SearchBook;

  releaseHtmlData(book: Book): void;

  internString(chapter: BookChapter): void;
}

/** 上游 ObservableSourceConfig.setBookScore / SourceHelp.deleteBookSource / bookSourceDao / searchBookDao */
export interface SourceManagementPort {
  setBookScore(searchBook: SearchBook, score: number): Promise<void>;

  disableBookSource(bookSourceUrl: string): Promise<void>;

  deleteBookSource(bookSourceUrl: string): Promise<void>;

  deleteSearchBook(searchBook: SearchBook): Promise<void>;
}

export class ChangeSourceSearchUseCase {
  private readonly gateway: ChangeSourceSearchGateway;
  private readonly changeSourceSettingsGateway: ChangeSourceSettingsGatewayPort;
  private readonly downloadCacheSettingsGateway: DownloadCacheSettingsGatewayPort;
  private readonly webBook: ChangeSourceWebBookPort;
  private readonly bookHelp: ChangeSourceBookHelpPort;
  private readonly contentProcessorFactory: ContentProcessorFactoryPort;
  private readonly support: ChangeSourceBookSupportPort;
  private readonly sourceManagement: SourceManagementPort;

  constructor(gateway: ChangeSourceSearchGateway,
    changeSourceSettingsGateway: ChangeSourceSettingsGatewayPort,
    downloadCacheSettingsGateway: DownloadCacheSettingsGatewayPort, webBook: ChangeSourceWebBookPort,
    bookHelp: ChangeSourceBookHelpPort, contentProcessorFactory: ContentProcessorFactoryPort,
    support: ChangeSourceBookSupportPort, sourceManagement: SourceManagementPort) {
    this.gateway = gateway;
    this.changeSourceSettingsGateway = changeSourceSettingsGateway;
    this.downloadCacheSettingsGateway = downloadCacheSettingsGateway;
    this.webBook = webBook;
    this.bookHelp = bookHelp;
    this.contentProcessorFactory = contentProcessorFactory;
    this.support = support;
    this.sourceManagement = sourceManagement;
  }

  /** 上游 search(...)：Flow<ChangeSourceSearchEvent> → 回调式。 */
  async search(name: string, author: string, scope: SearchScopePort, oldBook: Book,
    fromReadBookActivity: boolean, onEvent: (event: ChangeSourceSearchEvent) => void): Promise<void> {
    const contentProcessor: ContentProcessorPort = await this.contentProcessorFactory.get(oldBook);
    const settings: ChangeSourceSettings = this.changeSourceSettingsGateway.currentSettings();
    const bookSourceParts: BookSourcePartRef[] = await scope.getBookSourceParts();
    if (bookSourceParts.length === 0) {
      throw new Error('启用书源为空');
    }
    const totalSources: number = bookSourceParts.length;
    onEvent(ChangeSourceSearchEvent.started(totalSources));
    let processedSources: number = 0;
    let resultCount: number = 0;

    // TODO(接入): 上游 flatMapMerge(threadCount) 并发，这里串行（见 TODO 3）。
    for (const part of bookSourceParts) {
      const source: BookSource | null = await this.gateway.getBookSource(part.bookSourceUrl);
      if (source === null) {
        continue;
      }
      let books: LoadedSearchBook[] = [];
      try {
        books = await this.searchSource(source, name, author, oldBook, fromReadBookActivity,
          contentProcessor, settings);
      } catch (err) {
        // 上游 catch(Throwable) { ensureActive(); emptyList() }
        books = [];
      }
      for (const loadedBook of books) {
        resultCount++;
        onEvent(ChangeSourceSearchEvent.result(loadedBook.searchBook, loadedBook.book, loadedBook.toc));
      }
      processedSources++;
      onEvent(ChangeSourceSearchEvent.progress(processedSources, totalSources, resultCount,
        source.bookSourceName));
    }
    onEvent(ChangeSourceSearchEvent.finished(resultCount === 0));
  }

  /** 上游 refresh(books, oldBook, fromReadBookActivity)：按 origin 回源重载。 */
  async refresh(books: SearchBook[], oldBook: Book, fromReadBookActivity: boolean,
    onEvent: (event: ChangeSourceSearchEvent) => void): Promise<void> {
    const contentProcessor: ContentProcessorPort = await this.contentProcessorFactory.get(oldBook);
    const settings: ChangeSourceSettings = this.changeSourceSettingsGateway.currentSettings();
    const totalBooks: number = books.length;
    let processedBooks: number = 0;
    let resultCount: number = 0;
    onEvent(ChangeSourceSearchEvent.started(totalBooks));

    for (const searchBook of books) {
      let sourceName: string = searchBook.originName;
      let loadedBook: LoadedSearchBook | null = null;
      try {
        const source: BookSource | null = await this.gateway.getBookSource(searchBook.origin);
        if (source !== null) {
          loadedBook = await this.loadBookInfo(source, this.support.toBook(searchBook), settings.loadToc,
            settings.loadWordCount, oldBook, fromReadBookActivity, contentProcessor);
        }
      } catch (err) {
        loadedBook = null;
      }
      if (loadedBook !== null) {
        resultCount++;
        onEvent(ChangeSourceSearchEvent.result(loadedBook.searchBook, loadedBook.book, loadedBook.toc));
      }
      processedBooks++;
      onEvent(ChangeSourceSearchEvent.progress(processedBooks, totalBooks, resultCount, sourceName));
    }
    onEvent(ChangeSourceSearchEvent.finished(resultCount === 0));
  }

  private async searchSource(source: BookSource, name: string, author: string, oldBook: Book,
    fromReadBookActivity: boolean, contentProcessor: ContentProcessorPort,
    settings: ChangeSourceSettings): Promise<LoadedSearchBook[]> {
    const checkAuthor: boolean = settings.checkAuthor;
    const resultBooks: SearchBook[] = await this.webBook.searchBookAwait(source, name,
      (fName: string, fAuthor: string, kind: string | null): boolean => {
        return fName === name && (!checkAuthor || fAuthor.indexOf(author) >= 0);
      });
    const processedBooks: LoadedSearchBook[] = [];
    for (const searchBook of resultBooks) {
      if (settings.loadInfo || settings.loadToc || settings.loadWordCount) {
        processedBooks.push(await this.loadBookInfo(source, this.support.toBook(searchBook),
          settings.loadToc, settings.loadWordCount, oldBook, fromReadBookActivity, contentProcessor));
      } else {
        processedBooks.push(new LoadedSearchBook(searchBook, this.support.toBook(searchBook)));
      }
    }
    return processedBooks;
  }

  private async loadBookInfo(source: BookSource, book: Book, loadToc: boolean, loadWordCount: boolean,
    oldBook: Book, fromReadBookActivity: boolean,
    contentProcessor: ContentProcessorPort): Promise<LoadedSearchBook> {
    if (book.tocUrl.length === 0) {
      await this.webBook.getBookInfoAwait(source, book);
    }
    if (loadToc || loadWordCount) {
      return this.loadBookToc(source, book, loadWordCount, oldBook, fromReadBookActivity, contentProcessor);
    }
    return new LoadedSearchBook(this.support.toSearchBook(book), book);
  }

  private async loadBookToc(source: BookSource, book: Book, loadWordCount: boolean, oldBook: Book,
    fromReadBookActivity: boolean,
    contentProcessor: ContentProcessorPort): Promise<LoadedSearchBook> {
    const chapters: BookChapter[] = await this.webBook.getChapterListAwait(source, book);
    for (const chapter of chapters) {
      this.support.internString(chapter);
    }
    this.support.releaseHtmlData(book);
    let searchBook: SearchBook;
    if (loadWordCount) {
      searchBook = await this.loadBookWordCount(source, book, chapters, oldBook, fromReadBookActivity,
        contentProcessor);
    } else {
      searchBook = this.support.toSearchBook(book);
    }
    return new LoadedSearchBook(searchBook, book, chapters);
  }

  private async loadBookWordCount(source: BookSource, book: Book, chapters: BookChapter[], oldBook: Book,
    fromReadBookActivity: boolean, contentProcessor: ContentProcessorPort): Promise<SearchBook> {
    if (chapters.length === 0) {
      return this.support.toSearchBook(book);
    }
    const chapterIndex: number = fromReadBookActivity
      ? await this.bookHelp.getDurChapter(oldBook, chapters) : chapters.length - 1;
    if (chapterIndex < 0 || chapterIndex >= chapters.length) {
      return this.support.toSearchBook(book);
    }
    const bookChapter: BookChapter = chapters[chapterIndex];
    let title: string = bookChapter.title.trim();
    if (title.length > 20) {
      title = title.substring(0, 20) + '…';
    }
    const startTime: number = Date.now();
    const nextChapterUrl: string | null = chapterIndex + 1 < chapters.length ? chapters[chapterIndex + 1].url : null;
    try {
      const rawContent: string = await this.webBook.getContentAwait(source, book, bookChapter,
        nextChapterUrl, false);
      const content: string = await contentProcessor.getContent(oldBook, bookChapter, rawContent, false);
      const len: number = content.length;
      const respondTime: number = Date.now() - startTime;
      const searchBook: SearchBook = this.support.toSearchBook(book);
      searchBook.chapterWordCountText = '[' + (chapterIndex + 1) + '] ' + title + '\n字数：' + len;
      searchBook.chapterWordCount = len;
      searchBook.respondTime = respondTime;
      return searchBook;
    } catch (err) {
      const respondTime: number = Date.now() - startTime;
      const searchBook: SearchBook = this.support.toSearchBook(book);
      const reason: string = err instanceof Error ? err.message : String(err);
      searchBook.chapterWordCountText = '[' + (chapterIndex + 1) + '] ' + title + '\n获取字数失败：' + reason;
      searchBook.chapterWordCount = -1;
      searchBook.respondTime = respondTime;
      return searchBook;
    }
  }

  // Source management

  async topSource(searchBook: SearchBook): Promise<void> {
    await this.sourceManagement.setBookScore(searchBook, 1);
  }

  async bottomSource(searchBook: SearchBook): Promise<void> {
    await this.sourceManagement.setBookScore(searchBook, 0);
  }

  async disableSource(searchBook: SearchBook): Promise<void> {
    const source: BookSource | null = await this.gateway.getBookSource(searchBook.origin);
    if (source !== null) {
      await this.sourceManagement.disableBookSource(searchBook.origin);
    }
  }

  async deleteSource(searchBook: SearchBook): Promise<void> {
    await this.sourceManagement.deleteBookSource(searchBook.origin);
    await this.sourceManagement.deleteSearchBook(searchBook);
  }
}
