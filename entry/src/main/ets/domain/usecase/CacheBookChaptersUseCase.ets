/**
 * 上游 domain/usecase/CacheBookChaptersUseCase.kt（36 行）的 1:1 落地。
 *
 * TODO(接入): 上游 model/cache/CacheDownloadModels.kt 与 domain/gateway/BookCacheDownloadGateway.kt 都未移植。
 * 本文件按 1:1 内联声明本用例用到的三个模型与网关端口；注意 domain/usecase/BatchCacheDownloadUseCase.ets
 * 里另有一份更窄的同类投影（selection 用 ChapterRange、source 用字符串常量），两份待 model/cache 落地后合并
 * 成一条 import —— 合并前不要把其中一份的行为当成另一份的语义。
 */

/** 上游 `sealed interface ChapterSelection`（Range / Indices / Single 三个变体） */
export class ChapterSelection {
  static readonly KIND_RANGE: string = 'Range';
  static readonly KIND_INDICES: string = 'Indices';
  static readonly KIND_SINGLE: string = 'Single';

  readonly kind: string;
  readonly startIndex: number;
  readonly endIndex: number;
  readonly values: Set<number>;

  private constructor(kind: string, startIndex: number, endIndex: number, values: Set<number>) {
    this.kind = kind;
    this.startIndex = startIndex;
    this.endIndex = endIndex;
    this.values = values;
  }

  static range(start: number, end: number): ChapterSelection {
    return new ChapterSelection(ChapterSelection.KIND_RANGE, start, end, new Set<number>());
  }

  static indices(values: Set<number>): ChapterSelection {
    return new ChapterSelection(ChapterSelection.KIND_INDICES, 0, 0, values);
  }

  static single(index: number): ChapterSelection {
    const values: Set<number> = new Set<number>();
    values.add(index);
    return new ChapterSelection(ChapterSelection.KIND_SINGLE, index, index, values);
  }
}

/** 上游 `enum class CacheDownloadSource`（Manual / Batch / ReadPreload） */
export class CacheDownloadSource {
  static readonly MANUAL: string = 'Manual';
  static readonly BATCH: string = 'Batch';
  static readonly READ_PRELOAD: string = 'ReadPreload';
}

/** 上游 `data class CacheDownloadRequest` */
export class CacheDownloadRequest {
  bookUrl: string;
  selection: ChapterSelection;
  source: string;

  constructor(bookUrl: string, selection: ChapterSelection, source: string = CacheDownloadSource.MANUAL) {
    this.bookUrl = bookUrl;
    this.selection = selection;
    this.source = source;
  }
}

/**
 * 上游 `interface BookCacheDownloadGateway`：上游还有 3 个 start 重载（List / bookUrl+indices / bookUrl+range），
 * ArkTS 无重载，本用例只声明单请求版本；别的调用方用到时再按参数拆名。
 */
export interface BookCacheDownloadGateway {
  start(request: CacheDownloadRequest): Promise<void>;
}

export class CacheBookChaptersUseCase {
  private readonly bookCacheDownloadGateway: BookCacheDownloadGateway;

  constructor(bookCacheDownloadGateway: BookCacheDownloadGateway) {
    this.bookCacheDownloadGateway = bookCacheDownloadGateway;
  }

  /** 下标去重后下发；返回真正下发的章数（上游 `chapterIndices: Iterable<Int>`，本端用数组）。 */
  async execute(bookUrl: string, chapterIndices: number[]): Promise<number> {
    const indices: Set<number> = new Set<number>();
    for (const index of chapterIndices) {
      indices.add(index);
    }
    if (indices.size === 0) {
      return 0;
    }
    await this.bookCacheDownloadGateway.start(
      new CacheDownloadRequest(bookUrl, ChapterSelection.indices(indices), CacheDownloadSource.MANUAL));
    return indices.size;
  }

  /** endIndex < startIndex 直接放弃（目录还没解析出来的书），与上游一致。 */
  async executeRange(bookUrl: string, startIndex: number, endIndex: number): Promise<number> {
    if (endIndex < startIndex) {
      return 0;
    }
    await this.bookCacheDownloadGateway.start(
      new CacheDownloadRequest(bookUrl, ChapterSelection.range(startIndex, endIndex), CacheDownloadSource.MANUAL));
    return endIndex - startIndex + 1;
  }
}
