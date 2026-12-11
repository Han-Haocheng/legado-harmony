import { BookDao } from '../dao/BookDao';
import { Book } from '../entities/Book';
import { BookCacheDownloadGateway } from '../../domain/gateway/BookCacheDownloadGateway';
import { CacheBook } from '../../model/CacheBook';
import { CACHE_SOURCE_BATCH, CacheDownloadRequest } from '../../domain/usecase/BatchCacheDownloadUseCase';

/**
 * 缓存下载入口。上游：`app/src/main/java/io/legado/app/data/repository/CacheBookDownloadRepository.kt`（42 行）。
 *
 * 1:1 口径：4 个 start 的入参归一与「书不存在直接返回」的短路顺序一致。
 * TODO(依赖缺口)：`model/CacheBook.start(appCtx, request...)`（下载调度器）尚未转写，
 *   start/startAll 尾部的调度调用留 TODO；请求对象构造已按上游保留（含本地书标志）。
 * TODO(依赖缺口)：上游 `ChapterSelection.Indices(chapterIndices.toSet())` 在产品无等价物
 *   （产品 CacheDownloadRequest.selection 只有 ChapterRange 起止下标），startByIndices 留 TODO 不造替身。
 * TODO(实现差异)：上游 4 个 start 重载 → 本端改名 start/startAll/startByIndices/startByRange
 *   （ArkTS 不支持重载），参数与语义不变。
 */
export class CacheBookDownloadRepository implements BookCacheDownloadGateway {
  private readonly bookDao: BookDao;

  constructor(bookDao: BookDao) {
    this.bookDao = bookDao;
  }

  /** 上游 override suspend fun start(request: CacheDownloadRequest)：波 3 接 CacheBook 等价物（本地书短路保留） */
  async start(request: CacheDownloadRequest): Promise<void> {
    const book: Book | null = await this.bookDao.getBook(request.bookUrl);
    if (book === null) return;
    if (book.isLocal) return;
    CacheBook.start(book, request.selection.startIndex, request.selection.endIndex);
  }

  /** 上游 override suspend fun start(requests: List<CacheDownloadRequest>)：本地书过滤后批量入队 */
  async startAll(requests: CacheDownloadRequest[]): Promise<void> {
    const entries: { book: Book, startIndex: number, endIndex: number }[] = [];
    for (const request of requests) {
      const book: Book | null = await this.bookDao.getBook(request.bookUrl);
      if (book === null || book.isLocal) continue;
      entries.push({ book: book, startIndex: request.selection.startIndex,
        endIndex: request.selection.endIndex });
    }
    CacheBook.startAll(entries);
  }

  /** 上游 override suspend fun start(bookUrl, chapterIndices: List<Int>) */
  async startByIndices(bookUrl: string, chapterIndices: number[]): Promise<void> {
    // TODO(依赖缺口)：缺 ChapterSelection.Indices（按离散章节集合选择）；产品只有起止区间，
    // 不能用 Range 表达离散集合，故不构造替身请求。
  }

  /** 上游 override suspend fun start(bookUrl, startIndex: Int, endIndex: Int) */
  async startByRange(bookUrl: string, startIndex: number, endIndex: number): Promise<void> {
    const request: CacheDownloadRequest = {
      bookUrl: bookUrl,
      selection: { startIndex: startIndex, endIndex: endIndex },
      source: CACHE_SOURCE_BATCH
    };
    await this.start(request);
  }
}
