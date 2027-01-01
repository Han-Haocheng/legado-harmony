import {
  CacheDownloadRequest,
  CacheDownloadSource,
  ChapterSelectionIndices,
  ChapterSelectionRange,
} from '../../model/cache/CacheDownloadModels';

/**
 * 上游 domain/usecase/CacheBookChaptersUseCase.kt（36 行）的 1:1 落地。
 *
 * 形态差异：
 *  - suspend → async；Iterable<Int> → number[]；indices.toSet() → Set<number>（Set 与 Kotlin
 *    LinkedHashSet 一样保留首次出现顺序，distinct 后按原顺序入集合）；
 *  - CacheDownloadRequest / ChapterSelection.* / CacheDownloadSource 直接用 M-1 落地的
 *    model/cache/CacheDownloadModels.ets（仓库唯一 canonical），不再用 BatchCacheDownloadUseCase 里的
 *    旧最小投影。
 *
 * 接线缺口（写域外，见 case README）：
 *  上游字段类型是 BookCacheDownloadGateway（interface 在 domain/gateway/，4 个 start 重载）；
 *  产品 domain/gateway/BookCacheDownloadGateway.ets 目前仍绑定 BatchCacheDownloadUseCase 的旧
 *  CacheDownloadRequest（selection: ChapterRange 接口），其实现 data/repository/CacheBookDownloadRepository.ets
 *  与 MangaReaderDataRepository.ets 也按旧形状构造；本卡写域只到 domain/usecase/**，故按
 *  Batch 4 AddBook 的「缺口走构造注入端口」口径，声明同形端口 CacheBookChaptersDownloadPort
 *  （start(CacheDownloadRequest)），接线时由装配层适配到缓存下载实现；待网关迁移到 canonical
 *  CacheDownloadModels 后可直接换成 BookCacheDownloadGateway。
 */
export interface CacheBookChaptersDownloadPort {
  /** 上游 BookCacheDownloadGateway.start(request: CacheDownloadRequest) */
  start(request: CacheDownloadRequest): Promise<void>;
}

export class CacheBookChaptersUseCase {
  private readonly bookCacheDownloadGateway: CacheBookChaptersDownloadPort;

  constructor(bookCacheDownloadGateway: CacheBookChaptersDownloadPort) {
    this.bookCacheDownloadGateway = bookCacheDownloadGateway;
  }

  async execute(bookUrl: string, chapterIndices: number[]): Promise<number> {
    const indices: number[] = [];
    for (const index of chapterIndices) {
      if (indices.indexOf(index) < 0) {
        indices.push(index);
      }
    }
    if (indices.length === 0) {
      return 0;
    }
    await this.bookCacheDownloadGateway.start(
      new CacheDownloadRequest(bookUrl, new ChapterSelectionIndices(new Set<number>(indices)),
        CacheDownloadSource.Manual));
    return indices.length;
  }

  async executeRange(bookUrl: string, startIndex: number, endIndex: number): Promise<number> {
    if (endIndex < startIndex) {
      return 0;
    }
    await this.bookCacheDownloadGateway.start(
      new CacheDownloadRequest(bookUrl, new ChapterSelectionRange(startIndex, endIndex),
        CacheDownloadSource.Manual));
    return endIndex - startIndex + 1;
  }
}
