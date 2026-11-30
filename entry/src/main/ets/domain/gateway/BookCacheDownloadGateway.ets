import { CacheDownloadRequest } from '../usecase/BatchCacheDownloadUseCase';

/**
 * 逐项取自上游 `domain/gateway/BookCacheDownloadGateway.kt`（4 个 start 重载）。
 * 差异：ArkTS 不允许方法重载，按上游重载的参数形态改名（start / startAll / startByIndices / startByRange），
 * 参数与语义不变；CacheDownloadRequest 用产品 domain/usecase/BatchCacheDownloadUseCase.ets 的同名接口。
 */
export interface BookCacheDownloadGateway {
  start(request: CacheDownloadRequest): Promise<void>;

  startAll(requests: CacheDownloadRequest[]): Promise<void>;

  startByIndices(bookUrl: string, chapterIndices: number[]): Promise<void>;

  startByRange(bookUrl: string, startIndex: number, endIndex: number): Promise<void>;
}
