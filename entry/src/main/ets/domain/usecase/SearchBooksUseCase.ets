import { BookSource } from '../../data/entities/BookSource';
import { SearchBook } from '../../data/entities/SearchBook';

/**
 * 上游 domain/usecase/SearchBooksUseCase.kt（398 行）的 1:1 落地。
 *
 * 流程：取书源分组 → 并发解析「可搜索」书源（有 searchUrl、命中 types 过滤）→ 每源搜索 →
 * SearchResultMerger 分四桶（完全相等/分类标签含/包含/其他）去重、按命中源数排序、超 1000 条裁剪 →
 * 边搜边 emit Progress，结束 emit Finished；全部源失败且 0 结果时抛错。
 *
 * TODO(接入)：
 *  1. 上游 domain/gateway/BookSearchGateway、domain/model/BookSearchScope|MatchMode、
 *     data/entities/BookSourcePart、WebBook.searchBookAwait、SearchBook 的 origins/addOrigin/releaseHtmlData
 *     在产品树都没有 → 收成端口/内联投影（本文件 SearchBookSupportPort 承接 SearchBook 的那三个扩展）；
 *  2. **并发降级**：上游 `flatMapMerge(concurrency)` 并发搜源，本端按 sourceParts 顺序串行；
 *     顺序、去重、排序、失败计数都不变，只影响耗时；
 *  3. 上游 `Flow<SearchRunEvent>` → 回调式 `execute(request, control, onEvent)`（Flow→Promise 口径）；
 *  4. 上游 withTimeout(60000) 的单源超时：商品侧没有协程超时原语 → 端口方法自带上限，本端只透传（TODO）；
 *  5. `supportsSearchPage` 是文件级扩展函数，按上游三条正则逐字复刻（{{...}} / <js> / @js: 有 page 变量即支持翻页，
 *     否则静态 URL 里出现 <...> 分组也算支持）。
 */
export class BookSearchScope {
  static readonly ALL: string = 'all';
  static readonly GROUP: string = 'group';
  static readonly SOURCE: string = 'source';
}

export class MatchMode {
  static readonly DEFAULT: string = 'default';
  static readonly EXACT: string = 'exact';
}

export class BookSearchRequest {
  keyword: string;
  page: number;
  scope: string;
  matchMode: string;
  concurrency: number;
  types: Set<number> | null;

  constructor(keyword: string, page: number, scope: string, matchMode: string, concurrency: number,
    types: Set<number> | null = null) {
    this.keyword = keyword;
    this.page = page;
    this.scope = scope;
    this.matchMode = matchMode;
    this.concurrency = concurrency;
    this.types = types;
  }
}

export class SearchRunEvent {
  static readonly STARTED: string = 'started';
  static readonly PROGRESS: string = 'progress';
  static readonly FINISHED: string = 'finished';

  readonly kind: string;
  readonly upsertBooks: SearchBook[];
  readonly removedBookUrls: string[];
  readonly resultCount: number;
  readonly processedSources: number;
  readonly totalSources: number;
  readonly isEmpty: boolean;
  readonly hasMore: boolean;

  private constructor(kind: string, upsertBooks: SearchBook[], removedBookUrls: string[], resultCount: number,
    processedSources: number, totalSources: number, isEmpty: boolean, hasMore: boolean) {
    this.kind = kind;
    this.upsertBooks = upsertBooks;
    this.removedBookUrls = removedBookUrls;
    this.resultCount = resultCount;
    this.processedSources = processedSources;
    this.totalSources = totalSources;
    this.isEmpty = isEmpty;
    this.hasMore = hasMore;
  }

  static started(): SearchRunEvent {
    return new SearchRunEvent(SearchRunEvent.STARTED, [], [], 0, 0, 0, false, false);
  }

  static progress(upsertBooks: SearchBook[], removedBookUrls: string[], resultCount: number,
    processedSources: number, totalSources: number): SearchRunEvent {
    return new SearchRunEvent(SearchRunEvent.PROGRESS, upsertBooks, removedBookUrls, resultCount,
      processedSources, totalSources, false, false);
  }

  static finished(isEmpty: boolean, hasMore: boolean): SearchRunEvent {
    return new SearchRunEvent(SearchRunEvent.FINISHED, [], [], 0, 0, 0, isEmpty, hasMore);
  }
}

/** 上游 BookSearchControl：暂停/恢复闸门（MutableStateFlow<Boolean> → Promise 轮询等待） */
export class BookSearchControl {
  private resumed: boolean = true;
  private waiters: (() => void)[] = [];

  pause(): void {
    this.resumed = false;
  }

  resume(): void {
    this.resumed = true;
    const waiters: (() => void)[] = this.waiters;
    this.waiters = [];
    for (const waiter of waiters) {
      waiter();
    }
  }

  async awaitResumed(): Promise<void> {
    while (!this.resumed) {
      await new Promise<void>((resolve: () => void) => {
        this.waiters.push(resolve);
      });
    }
  }
}

export class SearchableSource {
  part: BookSourcePartRef;
  source: BookSource;

  constructor(part: BookSourcePartRef, source: BookSource) {
    this.part = part;
    this.source = source;
  }
}

export interface BookSourcePartRef {
  bookSourceUrl: string;
}

export class SourceSearchResult {
  readonly found: boolean;
  readonly books: SearchBook[];
  readonly supportsNextPage: boolean;
  readonly error: Error | null;

  private constructor(found: boolean, books: SearchBook[], supportsNextPage: boolean, error: Error | null) {
    this.found = found;
    this.books = books;
    this.supportsNextPage = supportsNextPage;
    this.error = error;
  }

  static found(books: SearchBook[], supportsNextPage: boolean = false): SourceSearchResult {
    return new SourceSearchResult(true, books, supportsNextPage, null);
  }

  static failed(error: Error): SourceSearchResult {
    return new SourceSearchResult(false, [], false, error);
  }
}

export interface BookSearchGateway {
  getBookSourceParts(scope: string): Promise<BookSourcePartRef[]>;

  getBookSource(bookSourceUrl: string): Promise<BookSource | null>;

  saveSearchBooks(books: SearchBook[]): Promise<void>;
}

export interface BookSearchWebBookPort {
  /** 上游 withTimeout(60000) { WebBook.searchBookAwait(source, keyword, page, filter) } */
  searchBookAwait(source: BookSource, keyword: string, page: number,
    filter: (name: string, author: string, kind: string | null) => boolean): Promise<SearchBook[]>;
}

/** 上游 SearchBook 的 origins / addOrigin / releaseHtmlData 三个扩展 */
export interface SearchBookSupportPort {
  addOrigin(book: SearchBook, origin: string): void;

  originsCount(book: SearchBook): number;

  releaseHtmlData(book: SearchBook): void;
}

export interface BookSearchLogPort {
  put(message: string, error: Error | null): void;
}

/** 上游 data class SearchBookKey */
class SearchBookKey {
  name: string;
  author: string;

  constructor(name: string, author: string) {
    this.name = name;
    this.author = author;
  }
}

class SearchBookChange {
  upsertBooks: SearchBook[];
  removedBookUrls: string[];

  constructor(upsertBooks: SearchBook[] = [], removedBookUrls: string[] = []) {
    this.upsertBooks = upsertBooks;
    this.removedBookUrls = removedBookUrls;
  }
}

/** 上游 SearchResultMerger：四桶 + 保留上限 1000 */
export class SearchResultMerger {
  static readonly MAX_RETAINED_SEARCH_RESULTS: number = 1000;

  private readonly keyword: string;
  private readonly matchMode: string;
  private readonly support: SearchBookSupportPort;
  private equalBooks: Map<string, SearchBook> = new Map<string, SearchBook>();
  private tagsBooks: Map<string, SearchBook> = new Map<string, SearchBook>();
  private containsBooks: Map<string, SearchBook> = new Map<string, SearchBook>();
  private otherBooks: Map<string, SearchBook> = new Map<string, SearchBook>();
  private bookUrlIndex: Map<string, SearchBookKey> = new Map<string, SearchBookKey>();
  resultLimitReached: boolean = false;

  constructor(keyword: string, matchMode: string, support: SearchBookSupportPort) {
    this.keyword = keyword;
    this.matchMode = matchMode;
    this.support = support;
  }

  get count(): number {
    return this.equalBooks.size + this.tagsBooks.size + this.containsBooks.size + this.otherBooks.size;
  }

  merge(newBooks: SearchBook[]): SearchBookChange {
    if (newBooks.length === 0) {
      return new SearchBookChange();
    }
    const upsertBooks: SearchBook[] = [];
    const removedBookUrls: Set<string> = new Set<string>();
    const touched: Set<Map<string, SearchBook>> = new Set<Map<string, SearchBook>>();
    for (const newBook of newBooks) {
      const existingKey: SearchBookKey | undefined = this.bookUrlIndex.get(newBook.bookUrl);
      if (existingKey !== undefined) {
        const existingBook: SearchBook | null = this.findBook(existingKey);
        if (existingBook !== null) {
          this.support.addOrigin(existingBook, newBook.origin);
          upsertBooks.push(existingBook);
          const bucket: Map<string, SearchBook> | null = this.findBucket(existingKey);
          if (bucket !== null) {
            touched.add(bucket);
          }
          continue;
        }
      }
      const bucket: Map<string, SearchBook> | null = this.classifyBucket(newBook);
      if (bucket === null) {
        continue;
      }
      bucket.set(newBook.bookUrl, newBook);
      this.bookUrlIndex.set(newBook.bookUrl, new SearchBookKey(newBook.name, newBook.author));
      touched.add(bucket);
      const removed: SearchBook | null = this.trimSearchBooks();
      if (removed !== null) {
        removedBookUrls.add(removed.bookUrl);
        this.bookUrlIndex.delete(removed.bookUrl);
        for (let i = upsertBooks.length - 1; i >= 0; i--) {
          if (upsertBooks[i].bookUrl === removed.bookUrl) {
            upsertBooks.splice(i, 1);
          }
        }
      }
    }
    for (const bucket of touched) {
      this.sortBucket(bucket);
    }
    return new SearchBookChange(upsertBooks, Array.from(removedBookUrls.values()));
  }

  /** 桶间优先级：完全相等 > 分类标签 > 包含 > 其他；桶内按命中源数降序。 */
  getSortedList(): SearchBook[] {
    const sorted: SearchBook[] = [];
    for (const book of this.sortedByOrigins(this.equalBooks)) {
      sorted.push(book);
    }
    for (const book of this.sortedByOrigins(this.tagsBooks)) {
      sorted.push(book);
    }
    for (const book of this.sortedByOrigins(this.containsBooks)) {
      sorted.push(book);
    }
    for (const book of this.otherBooks.values()) {
      sorted.push(book);
    }
    return sorted;
  }

  private classifyBucket(book: SearchBook): Map<string, SearchBook> | null {
    const keyword: string = this.keyword.toLowerCase();
    const name: string = book.name.toLowerCase();
    const author: string = book.author.toLowerCase();
    const kind: string = book.kind === null ? '' : book.kind.toLowerCase();
    if (name === keyword || author === keyword) {
      return this.equalBooks;
    }
    if (kind.indexOf(keyword) >= 0) {
      return this.matchMode !== MatchMode.DEFAULT ? null : this.tagsBooks;
    }
    if (name.indexOf(keyword) >= 0 || author.indexOf(keyword) >= 0) {
      return this.matchMode === MatchMode.EXACT ? null : this.containsBooks;
    }
    return this.matchMode !== MatchMode.DEFAULT ? null : this.otherBooks;
  }

  private findBucket(key: SearchBookKey): Map<string, SearchBook> | null {
    for (const pair of this.buckets()) {
      if (pair.key.name === key.name && pair.key.author === key.author) {
        return pair.bucket;
      }
    }
    return null;
  }

  private findBook(key: SearchBookKey): SearchBook | null {
    const bucket: Map<string, SearchBook> | null = this.findBucket(key);
    if (bucket === null) {
      return null;
    }
    for (const pair of bucket) {
      if (pair[1].name === key.name && pair[1].author === key.author) {
        return pair[1];
      }
    }
    return null;
  }

  private buckets(): MapEntry[] {
    const entries: MapEntry[] = [];
    for (const key of this.bookUrlIndex.values()) {
      entries.push(new MapEntry(key, this.bucketOf(key)));
    }
    return entries;
  }

  private bucketOf(key: SearchBookKey): Map<string, SearchBook> {
    for (const bucket of [this.equalBooks, this.tagsBooks, this.containsBooks, this.otherBooks]) {
      for (const pair of bucket) {
        if (pair[1].name === key.name && pair[1].author === key.author) {
          return bucket;
        }
      }
    }
    return this.otherBooks;
  }

  private sortBucket(bucket: Map<string, SearchBook>): void {
    if (bucket.size <= 1) {
      return;
    }
    const entries: [string, SearchBook][] = [];
    for (const pair of bucket) {
      entries.push([pair[0], pair[1]]);
    }
    entries.sort((left: [string, SearchBook], right: [string, SearchBook]): number => {
      return this.support.originsCount(right[1]) - this.support.originsCount(left[1]);
    });
    bucket.clear();
    for (const pair of entries) {
      bucket.set(pair[0], pair[1]);
    }
  }

  private sortedByOrigins(bucket: Map<string, SearchBook>): SearchBook[] {
    const books: SearchBook[] = [];
    for (const book of bucket.values()) {
      books.push(book);
    }
    books.sort((left: SearchBook, right: SearchBook): number => {
      return this.support.originsCount(right) - this.support.originsCount(left);
    });
    return books;
  }

  private trimSearchBooks(): SearchBook | null {
    if (this.count <= SearchResultMerger.MAX_RETAINED_SEARCH_RESULTS) {
      return null;
    }
    this.resultLimitReached = true;
    return this.removeLast(this.otherBooks) ?? this.removeLast(this.tagsBooks)
      ?? this.removeLowestOrigin(this.containsBooks) ?? this.removeLowestOrigin(this.equalBooks);
  }

  private removeLast(bucket: Map<string, SearchBook>): SearchBook | null {
    let lastKey: string | null = null;
    for (const key of bucket.keys()) {
      lastKey = key;
    }
    if (lastKey === null) {
      return null;
    }
    const removed: SearchBook | undefined = bucket.get(lastKey);
    bucket.delete(lastKey);
    return removed === undefined ? null : removed;
  }

  private removeLowestOrigin(bucket: Map<string, SearchBook>): SearchBook | null {
    let lowestKey: string | null = null;
    let lowest: number = 0;
    for (const pair of bucket) {
      const originCount: number = this.support.originsCount(pair[1]);
      if (lowestKey === null || originCount < lowest) {
        lowestKey = pair[0];
        lowest = originCount;
      }
    }
    if (lowestKey === null) {
      return null;
    }
    const removed: SearchBook | undefined = bucket.get(lowestKey);
    bucket.delete(lowestKey);
    return removed === undefined ? null : removed;
  }
}

class MapEntry {
  key: SearchBookKey;
  bucket: Map<string, SearchBook>;

  constructor(key: SearchBookKey, bucket: Map<string, SearchBook>) {
    this.key = key;
    this.bucket = bucket;
  }
}

export class SearchBooksUseCase {
  private readonly gateway: BookSearchGateway;
  private readonly webBook: BookSearchWebBookPort;
  private readonly support: SearchBookSupportPort;
  private readonly appLog: BookSearchLogPort;

  constructor(gateway: BookSearchGateway, webBook: BookSearchWebBookPort, support: SearchBookSupportPort,
    appLog: BookSearchLogPort) {
    this.gateway = gateway;
    this.webBook = webBook;
    this.support = support;
    this.appLog = appLog;
  }

  /** 上游 `execute(...): Flow<SearchRunEvent>` → 回调式（见 TODO 3）。 */
  async execute(request: BookSearchRequest, control: BookSearchControl,
    onEvent: (event: SearchRunEvent) => void): Promise<void> {
    const keyword: string = request.keyword.trim();
    if (keyword.length === 0) {
      return;
    }
    const sourceParts: BookSourcePartRef[] = await this.gateway.getBookSourceParts(request.scope);
    if (sourceParts.length === 0) {
      throw new Error('启用书源为空');
    }
    const searchableSources: SearchableSource[] = [];
    for (const part of sourceParts) {
      const source: BookSource | null = await this.gateway.getBookSource(part.bookSourceUrl);
      if (source === null) {
        continue;
      }
      const searchUrl: string | null = source.searchUrl;
      if (searchUrl === null || searchUrl.trim().length === 0) {
        continue;
      }
      if (request.types !== null && !request.types.has(source.bookSourceType)) {
        continue;
      }
      searchableSources.push(new SearchableSource(part, source));
    }
    if (searchableSources.length === 0) {
      throw new Error('可搜索书源为空');
    }

    const merger: SearchResultMerger = new SearchResultMerger(keyword, request.matchMode, this.support);
    let hasMore: boolean = false;
    let processedSources: number = 0;
    let failedSources: number = 0;
    let firstFailureMessage: string | null = null;
    onEvent(SearchRunEvent.started());

    // TODO(接入): 上游 flatMapMerge(concurrency) 并发，这里串行（见 TODO 2）。
    for (const searchableSource of searchableSources) {
      await control.awaitResumed();
      const result: SourceSearchResult = await this.searchSource(searchableSource, keyword, request.page,
        request.matchMode);
      processedSources++;
      if (result.found) {
        for (const book of result.books) {
          this.support.releaseHtmlData(book);
        }
        hasMore = hasMore || (result.supportsNextPage && result.books.length > 0);
        if (result.books.length > 0) {
          await this.gateway.saveSearchBooks(result.books);
        }
        const change: SearchBookChange = merger.merge(result.books);
        onEvent(SearchRunEvent.progress(change.upsertBooks, change.removedBookUrls, merger.count,
          processedSources, searchableSources.length));
      } else {
        failedSources++;
        const error: Error = result.error === null ? new Error('unknown') : result.error;
        if (firstFailureMessage === null || firstFailureMessage.trim().length === 0) {
          firstFailureMessage = error.message;
        }
        this.appLog.put('书源搜索出错\n' + error.message, error);
        onEvent(SearchRunEvent.progress([], [], merger.count, processedSources, searchableSources.length));
      }
    }

    if (merger.count === 0 && failedSources === searchableSources.length) {
      throw new Error((firstFailureMessage !== null && firstFailureMessage.trim().length > 0)
        ? firstFailureMessage : '全部书源搜索失败');
    }
    onEvent(SearchRunEvent.finished(merger.count === 0, hasMore && !merger.resultLimitReached));
  }

  private async searchSource(searchableSource: SearchableSource, keyword: string, page: number,
    matchMode: string): Promise<SourceSearchResult> {
    try {
      const source: BookSource = searchableSource.source;
      const supportsSearchPage: boolean = SearchBooksUseCase.supportsSearchPage(source);
      if (page > 1 && !supportsSearchPage) {
        return SourceSearchResult.found([]);
      }
      const books: SearchBook[] = await this.webBook.searchBookAwait(source, keyword, page,
        (name: string, author: string, kind: string | null): boolean => {
          if (matchMode === MatchMode.DEFAULT) {
            return true;
          }
          const lower: string = keyword.toLowerCase();
          return name.toLowerCase().indexOf(lower) >= 0 || author.toLowerCase().indexOf(lower) >= 0
            || (kind !== null && kind.toLowerCase().indexOf(lower) >= 0);
        });
      return SourceSearchResult.found(books, supportsSearchPage);
    } catch (err) {
      return SourceSearchResult.failed(err as Error);
    }
  }

  /** 上游 BookSource.supportsSearchPage()：JS 段里有独立 page 变量，或静态 URL 里带 <...> 分组。 */
  static supportsSearchPage(source: BookSource): boolean {
    const url: string = source.searchUrl === null ? '' : source.searchUrl;
    if (url.trim().length === 0) {
      return false;
    }
    // 上游三条正则：{{...}} / <js>...</js> / @js:...。这里用 [^]（任意字符，含换行）与 [/]
    // 表达同样的字符集，避免 ArkTS 正则字面量里的反斜杠转义在转写中被吞掉。
    const scriptPattern: RegExp = /{{[^]*?}}|<js>[^]*?<[/]js>|@js:[^]*/gi;
    const matches: RegExpMatchArray | null = url.match(scriptPattern);
    if (matches !== null) {
      for (const match of matches) {
        if (SearchBooksUseCase.hasPageToken(match)) {
          return true;
        }
      }
    }
    const staticUrl: string = url.replace(scriptPattern, '');
    return /<[^<>]+>/.test(staticUrl);
  }

  /** 上游 (?<![A-Za-z0-9_])page(?![A-Za-z0-9_])：Unicode lookbehind 在 ArkTS 不可靠 → 手写边界判定 */
  static hasPageToken(text: string): boolean {
    let from: number = 0;
    while (true) {
      const index: number = text.indexOf('page', from);
      if (index < 0) {
        return false;
      }
      const beforeOk: boolean = index === 0 || !SearchBooksUseCase.isWordChar(text.charAt(index - 1));
      const afterIndex: number = index + 4;
      const afterOk: boolean = afterIndex >= text.length
        || !SearchBooksUseCase.isWordChar(text.charAt(afterIndex));
      if (beforeOk && afterOk) {
        return true;
      }
      from = index + 1;
    }
  }

  private static isWordChar(ch: string): boolean {
    return (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z') || (ch >= '0' && ch <= '9') || ch === '_';
  }
}
