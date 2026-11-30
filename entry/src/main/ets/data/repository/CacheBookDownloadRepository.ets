import { BookDao } from '../dao/BookDao';
import { Book } from '../entities/Book';
import { BookCacheDownloadGateway } from '../../domain/gateway/BookCacheDownloadGateway';
import { CacheDownloadRequest, ChapterSelectionRange } from '../../domain/usecase/BatchCacheDownloadUseCase';

/**
 * 缓存下载入口。上游：`app/src/main/java/io/legado/app/data/repository/CacheBookDownloadRepository.kt`（42 行）。
 *
 * 1:1 口径：4 个 start 的入参归一与「书不存在直接返回」的短路顺序一致。
 * TODO(依赖缺口)：`model/CacheBook.start(appCtx, request...)`（下载调度器）尚未转写，
 *   4 个方法体尾部的调度调用先留 TODO；请求对象的构造（含本地书标志 isLocal）已按上游保留。
 * TODO(实现差异)：上游 4 个 start 重载 → 本端按形态改名为 start/startAll/startByIndices/startByRange
 *   （ArkTS 不支持重载），语义与参数不变。
 */
export class CacheBookDownloadRepository implements BookCacheDownloadGateway {
  private readonly bookDao: BookDao;

  constructor(bookDao: BookDao) {
    this.bookDao = bookDao;
  }

  /** 上游 override suspend fun start(request: CacheDownloadRequest) */
  async start(request: CacheDownloadRequest): Promise<void> {
    const book: Book | null = await this.bookDao.getBook(request.bookUrl);
    if (book === null) return;
    // TODO(依赖缺口)：CacheBook.start(appCtx, request, isLocal = book.isLocal())
  }

  /** 上游 override suspend fun start(requests: List<CacheDownloadRequest>) */
  async startAll(requests: CacheDownloadRequest[]): Promise<void> {
    if (requests.length === 0) return;
    // TODO(依赖缺口)：CacheBook.start(appCtx, requests)
  }

  /** 上游 override suspend fun start(bookUrl, chapterIndices: List<Int>) */
  async startByIndices(bookUrl: string, chapterIndices: number[]): Promise<void> {
    const request: CacheDownloadRequest = {
      bookUrl: bookUrl,
      selection: new ChapterSelectionRange(0, 0, chapterIndices) as Object
    } as CacheDownloadRequest;
    await this.start(request);
  }

  /** 上游 override suspend fun start(bookUrl, startIndex: Int, endIndex: Int) */
  async startByRange(bookUrl: string, startIndex: number, endIndex: number): Promise<void> {
    const request: CacheDownloadRequest = {
      bookUrl: bookUrl,
      selection: new ChapterSelectionRange(startIndex, endIndex, []) as Object
    } as CacheDownloadRequest;
    await this.start(request);
  }
}
