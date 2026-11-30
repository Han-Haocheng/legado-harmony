/**
 * DownloadCacheSettings —— 上游 domain/model/settings/DownloadCacheSettings.kt（12 行）逐项复刻。
 *
 * data class -> 带只读字段与默认值构造参数的类；8 个字段的默认值逐个照抄。
 */
export class DownloadCacheSettings {
  readonly bitmapCacheSize: number;
  readonly imageRetainNum: number;
  readonly preDownloadNum: number;
  readonly preDownloadNumPrev: number;
  readonly threadCount: number;
  readonly cacheBookThreadCount: number;
  readonly userAgent: string;
  readonly cronetEnabled: boolean;

  constructor(bitmapCacheSize: number = 50, imageRetainNum: number = 0, preDownloadNum: number = 10,
    preDownloadNumPrev: number = 0, threadCount: number = 16, cacheBookThreadCount: number = 16,
    userAgent: string = '', cronetEnabled: boolean = false) {
    this.bitmapCacheSize = bitmapCacheSize;
    this.imageRetainNum = imageRetainNum;
    this.preDownloadNum = preDownloadNum;
    this.preDownloadNumPrev = preDownloadNumPrev;
    this.threadCount = threadCount;
    this.cacheBookThreadCount = cacheBookThreadCount;
    this.userAgent = userAgent;
    this.cronetEnabled = cronetEnabled;
  }
}
