/**
 * 上游 model/cache/CacheDownloadModels.kt（77 行）的 ArkTS 1:1 转写。
 *
 * 对齐口径（model 层 1:1）：类名 / 字段名 / 枚举成员名 / 默认值逐字对齐。内部实现差异只有：
 *   - 上游 sealed interface ChapterSelection 的嵌套 data class 变体（Range/Indices/Single）→ ArkTS 无嵌套类型，
 *     落成顶层类 ChapterSelectionRange / ChapterSelectionIndices / ChapterSelectionSingle，都 implements ChapterSelection，
 *     判型用 instanceof；
 *   - Kotlin data class → 只读字段类（readonly），构造参数顺序与上游字段顺序一致；
 *   - Kotlin Set<Int> / Map<...> → Set<number> / Map<...>；Long → number；Float → number。
 */

/** 单章缓存失败的最大重试次数：缓存队列与阅读页预下载共用同一口径。 */
export const CACHE_DOWNLOAD_RETRY_LIMIT: number = 3;

/**
 * 第 attempt 次失败后的退避时长（attempt 从 1 开始）。
 *
 * 上限压在 4 秒：独占 FIFO 下重试中的书仍占着队首，退避过长会让后面的书干等。
 */
export function cacheRetryBackoffMs(attempt: number): number {
  if (attempt === 1) {
    return 1000;
  }
  if (attempt === 2) {
    return 2000;
  }
  return 4000;
}

/** 上游 sealed interface ChapterSelection */
export interface ChapterSelection {
}

/** 上游 ChapterSelection.Range(start, end) */
export class ChapterSelectionRange implements ChapterSelection {
  readonly start: number;
  readonly end: number;

  constructor(start: number, end: number) {
    this.start = start;
    this.end = end;
  }
}

/** 上游 ChapterSelection.Indices(values: Set<Int>) */
export class ChapterSelectionIndices implements ChapterSelection {
  readonly values: Set<number>;

  constructor(values: Set<number>) {
    this.values = values;
  }
}

/** 上游 ChapterSelection.Single(index) */
export class ChapterSelectionSingle implements ChapterSelection {
  readonly index: number;

  constructor(index: number) {
    this.index = index;
  }
}

/** 上游 enum class CacheDownloadSource（成员名即值） */
export enum CacheDownloadSource {
  Manual = 'Manual',
  Batch = 'Batch',
  ReadPreload = 'ReadPreload',
}

/** 上游 data class CacheDownloadRequest */
export class CacheDownloadRequest {
  readonly bookUrl: string;
  readonly selection: ChapterSelection;
  readonly source: CacheDownloadSource;

  constructor(bookUrl: string, selection: ChapterSelection,
    source: CacheDownloadSource = CacheDownloadSource.Manual) {
    this.bookUrl = bookUrl;
    this.selection = selection;
    this.source = source;
  }
}

/** 上游 data class CacheDownloadCandidate */
export class CacheDownloadCandidate {
  readonly bookUrl: string;
  readonly chapterIndex: number;

  constructor(bookUrl: string, chapterIndex: number) {
    this.bookUrl = bookUrl;
    this.chapterIndex = chapterIndex;
  }
}

/** 上游 data class CacheDownloadQueueSnapshot */
export class CacheDownloadQueueSnapshot {
  readonly waitingCount: number;

  constructor(waitingCount: number) {
    this.waitingCount = waitingCount;
  }
}

/** 上游 enum class CacheChapterProgressPhase（成员名即值） */
export enum CacheChapterProgressPhase {
  CONTENT = 'CONTENT',
  IMAGES = 'IMAGES',
}

/** 上游 data class CacheChapterProgress */
export class CacheChapterProgress {
  readonly phase: CacheChapterProgressPhase;
  readonly completed: number;
  readonly total: number;

  constructor(phase: CacheChapterProgressPhase, completed: number, total: number) {
    this.phase = phase;
    this.completed = completed;
    this.total = total;
  }

  /** 上游 val fraction: Float get() = if (total <= 0) 0f else completed.toFloat() / total */
  get fraction(): number {
    return this.total <= 0 ? 0 : this.completed / this.total;
  }
}

/** 上游 data class CacheBookDownloadState */
export class CacheBookDownloadState {
  readonly bookUrl: string;
  readonly waitingCount: number;
  readonly runningIndices: Set<number>;
  readonly pausedIndices: Set<number>;
  readonly failedIndices: Set<number>;
  readonly successCount: number;
  readonly failureMessage: string | null;
  readonly chapterProgress: Map<number, CacheChapterProgress>;

  constructor(bookUrl: string, waitingCount: number = 0,
    runningIndices: Set<number> = new Set<number>(),
    pausedIndices: Set<number> = new Set<number>(),
    failedIndices: Set<number> = new Set<number>(),
    successCount: number = 0, failureMessage: string | null = null,
    chapterProgress: Map<number, CacheChapterProgress> = new Map<number, CacheChapterProgress>()) {
    this.bookUrl = bookUrl;
    this.waitingCount = waitingCount;
    this.runningIndices = runningIndices;
    this.pausedIndices = pausedIndices;
    this.failedIndices = failedIndices;
    this.successCount = successCount;
    this.failureMessage = failureMessage;
    this.chapterProgress = chapterProgress;
  }
}

/** 上游 data class CacheDownloadState */
export class CacheDownloadState {
  readonly isRunning: boolean;
  readonly totalWaiting: number;
  readonly totalRunning: number;
  readonly totalPaused: number;
  readonly totalSuccess: number;
  readonly totalFailure: number;
  readonly books: Map<string, CacheBookDownloadState>;

  constructor(isRunning: boolean = false, totalWaiting: number = 0, totalRunning: number = 0,
    totalPaused: number = 0, totalSuccess: number = 0, totalFailure: number = 0,
    books: Map<string, CacheBookDownloadState> = new Map<string, CacheBookDownloadState>()) {
    this.isRunning = isRunning;
    this.totalWaiting = totalWaiting;
    this.totalRunning = totalRunning;
    this.totalPaused = totalPaused;
    this.totalSuccess = totalSuccess;
    this.totalFailure = totalFailure;
    this.books = books;
  }
}
