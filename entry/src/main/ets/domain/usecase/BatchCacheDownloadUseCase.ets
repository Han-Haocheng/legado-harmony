/** 可缓存书籍（上游 domain/model/CacheableBook 的最小投影） */
export interface CacheableBook {
  bookUrl: string;
  isLocal: boolean;
  isVideo: boolean;
  isAudio: boolean;
  /** 当前阅读到的章节下标；downloadAllChapters 为 false 时作为起点 */
  durChapterIndex: number;
  /** 目录最后一章下标 */
  lastChapterIndex: number;
}

/** 下载区间（上游 model/cache/ChapterSelection.Range） */
export interface ChapterRange {
  startIndex: number;
  endIndex: number;
}

/** 下载来源（上游 model/cache/CacheDownloadSource，本用例只会产生 Batch） */
export const CACHE_SOURCE_BATCH: string = 'Batch';

/** 一次缓存下载请求（上游 model/cache/CacheDownloadRequest 的最小投影） */
export interface CacheDownloadRequest {
  bookUrl: string;
  selection: ChapterRange;
  source: string;
}

/** 取可缓存书（上游 domain/repository/BookDomainRepository 的最小投影） */
export interface CacheableBookPort {
  getCacheableBooks(bookUrls: Set<string>): Promise<CacheableBook[]>;
}

/** 唤起批量下载（上游 domain/gateway/BookCacheDownloadGateway 的最小投影） */
export interface BookCacheDownloadPort {
  start(requests: CacheDownloadRequest[]): Promise<void>;
}

/**
 * 上游 domain/usecase/BatchCacheDownloadUseCase.kt（45 行）逐行复刻。
 *
 * 三处照抄上游的判定，别「优化」：
 *  1. 本地书 / 视频书永不缓存；skipAudioBooks 为 true 时跳过音频书；
 *  2. downloadAllChapters 为 true 时从 0 开始，否则从 durChapterIndex 开始；
 *  3. endIndex < startIndex 直接丢弃（目录还没解析出来的书）。
 * 返回的是「真正下发了多少本」，不是请求总数。
 */
export class BatchCacheDownloadUseCase {
  private readonly bookRepository: CacheableBookPort;
  private readonly bookCacheDownloadGateway: BookCacheDownloadPort;

  constructor(bookRepository: CacheableBookPort, bookCacheDownloadGateway: BookCacheDownloadPort) {
    this.bookRepository = bookRepository;
    this.bookCacheDownloadGateway = bookCacheDownloadGateway;
  }

  async execute(bookUrls: Set<string>, downloadAllChapters: boolean, skipAudioBooks: boolean = false): Promise<number> {
    if (bookUrls.size === 0) {
      return 0;
    }
    const books: CacheableBook[] = await this.bookRepository.getCacheableBooks(bookUrls);
    const requests: CacheDownloadRequest[] = [];
    for (const book of books) {
      const request: CacheDownloadRequest | null =
        BatchCacheDownloadUseCase.createRequestIfNeeded(book, downloadAllChapters, skipAudioBooks);
      if (request !== null) {
        requests.push(request);
      }
    }
    await this.bookCacheDownloadGateway.start(requests);
    return requests.length;
  }

  private static createRequestIfNeeded(book: CacheableBook, downloadAllChapters: boolean,
    skipAudioBooks: boolean): CacheDownloadRequest | null {
    if (book.isLocal) {
      return null;
    }
    if (book.isVideo) {
      return null;
    }
    if (skipAudioBooks && book.isAudio) {
      return null;
    }
    const startIndex: number = downloadAllChapters ? 0 : book.durChapterIndex;
    const endIndex: number = book.lastChapterIndex;
    if (endIndex < startIndex) {
      return null;
    }
    const selection: ChapterRange = { startIndex: startIndex, endIndex: endIndex };
    const request: CacheDownloadRequest = {
      bookUrl: book.bookUrl,
      selection: selection,
      source: CACHE_SOURCE_BATCH
    };
    return request;
  }
}
