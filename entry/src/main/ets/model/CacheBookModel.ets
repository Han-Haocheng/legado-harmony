/**
 * 上游 model/CacheBookModel.kt（976 行）的 ArkTS 1:1 转写（model 批 M-5 / #678）。
 *
 * 对齐口径：类名 / 公开方法名 / 字段 / 判定顺序 / 错误文案 / 事件回调顺序逐行对齐；
 * Host 接口方法名与语义逐项对齐。
 *
 * 平台差异（B 档，登记见 cases/model-remote-m5/README.md）：
 *   - 上游 `private val repository = CacheDownloadRepository()`（Koin/DAO 组合根）→ 构造注入或
 *     `CacheBookModel.install(repositoryFactory, platform)` 的工厂注入（未装配即 fail-closed）。
 *   - `ReadBook` / `BookHelp`（D 档未落）→ `CacheBookPlatformPort` 端口（当前书判定、contentLoadFinish、
 *     downloadedChapters/downloadFailChapters、getContent/countImagesInContent）。
 *   - `ConcurrentException`（exception/ 未落）→ 按 `Error.name === 'ConcurrentException'` 判定；
 *     `CancellationException` 同理按 name 判定（本端无 kotlinx.coroutines）。
 *   - `help/coroutine.Coroutine<T>` / `CompositeCoroutine` → 本文件 `CacheBookTask` / `Set<CacheBookTask>` 等价物：
 *     惰性起始、onSuccess/onError/onCancel/onFinally/start/cancel/timeout、start 后异步派发回调；
 *     `cancel()` 无法中断已发出的 Promise，只做取消标记并派发 onCancel/onFinally；
 *     `timeout` 用 Promise.race 定时器（超时按 error 路径派发，与上游 withTimeout 一致）；
 *     `delay` → setTimeout；`synchronized` → ArkTS 单线程事件循环（去锁，不改单线程可见行为）。
 *   - Kotlin 同名重载 ArkTS 不支持，按仓库惯例按参数形态分名：
 *     `download(scope, context)`（调度面）→ `downloadNext(scope, context)`；
 *     `isPaused(index)` → `isPausedChapter(index)`；`addDownload(index)` 与 `addDownload(start, end)`
 *     合一为 `addDownload(start, end = null)`（end=null 等价单章）。
 *   - 私有字段 `isPaused/isLoading/isStopped/waitingRetry` 与同名 public 方法冲突，改名
 *     `pausedValue/loadingValue/stoppedValue/waitingRetryValue`（public 方法名保持上游）。
 *   - `Pair<Int,Int>` → `CacheBookQueueCounts`（first/second）；嵌套 `Diagnostics` → 顶层
 *     `CacheBookModelDiagnostics`；嵌套 `Host` → 顶层 `CacheBookModelHost`。
 *   - 上游 `AppLog.put(msg, error)` → `Logger.error(msg)`（错误栈不入 golden 文本）；
 *     `ReadBook.contentLoadFinish` 等改走平台端口。
 */
import { Book } from '../data/entities/Book';
import { BookChapter } from '../data/entities/BookChapter';
import { BookSource } from '../data/entities/BookSource';
import { Logger } from '../utils/AppLog';
import {
  CACHE_DOWNLOAD_RETRY_LIMIT,
  CacheChapterProgress,
  CacheChapterProgressPhase,
  CacheDownloadCandidate,
  CacheDownloadRequest,
  CacheDownloadSource,
  ChapterSelection,
  ChapterSelectionIndices,
  ChapterSelectionRange,
  ChapterSelectionSingle,
  cacheRetryBackoffMs,
} from './cache/CacheDownloadModels';
import { CacheDownloadQueue } from './cache/CacheDownloadQueue';
import {
  CacheDownloadRepository,
  CacheTask,
  CoroutineContextLike,
  CoroutineScopeLike,
  CoroutineStart,
  SemaphoreLike,
} from './cache/CacheDownloadRepository';
import { CacheDownloadStateStore } from './cache/CacheDownloadStateStore';

/** 上游 CacheBookModel.Host（嵌套 interface）。 */
export interface CacheBookModelHost {
  stateStore: CacheDownloadStateStore;
  cacheBookMap: Map<string, CacheBookModel>;
  incrementSuccessCount(bookUrl: string, chapterIndex: number): number;
  onTaskQueuesChanged(bookUrl: string): void;
  onTaskRemoved(bookUrl: string, clearState?: boolean): void;
  onExplicitBookQueued(bookUrl: string): void;
  emitDownloadingIndices(bookUrl: string, indices: Set<number>): void;
  emitDownloadError(bookUrl: string, indices: Set<number>): void;
  emitChapterCached(chapter: BookChapter): void;
  errorIndices(bookUrl: string): Set<number>;
}

/** 上游 CacheBookModel.Diagnostics data class（嵌套 → 顶层）。 */
export class CacheBookModelDiagnostics {
  readonly waitingChapterCount: number;
  readonly runningChapterCount: number;
  readonly trackedChapterTaskCount: number;
  readonly isLoading: boolean;
  readonly waitingRetry: boolean;

  constructor(waitingChapterCount: number, runningChapterCount: number,
    trackedChapterTaskCount: number, isLoading: boolean, waitingRetry: boolean) {
    this.waitingChapterCount = waitingChapterCount;
    this.runningChapterCount = runningChapterCount;
    this.trackedChapterTaskCount = trackedChapterTaskCount;
    this.isLoading = isLoading;
    this.waitingRetry = waitingRetry;
  }
}

/** 上游 queueCounts(): Pair<Int, Int> 的投影（first=waiting, second=running）。 */
export class CacheBookQueueCounts {
  readonly first: number;
  readonly second: number;

  constructor(first: number, second: number) {
    this.first = first;
    this.second = second;
  }
}

/** 上游 internal data class PendingReadRequest */
export class PendingReadRequest {
  readonly resetPageOffset: boolean;
  readonly preserveReadAloudPosition: boolean;

  constructor(resetPageOffset: boolean, preserveReadAloudPosition: boolean) {
    this.resetPageOffset = resetPageOffset;
    this.preserveReadAloudPosition = preserveReadAloudPosition;
  }
}

/** 上游 internal fun mergePendingReadRequest */
export function mergePendingReadRequest(previous: PendingReadRequest | null,
  resetPageOffset: boolean, preserveReadAloudPosition: boolean): PendingReadRequest {
  const prevReset: boolean = previous === null ? false : previous.resetPageOffset;
  const prevPreserve: boolean = previous === null ? true : previous.preserveReadAloudPosition;
  return new PendingReadRequest(prevReset || resetPageOffset, prevPreserve && preserveReadAloudPosition);
}

/**
 * 上游 ReadBook（D 档未落）+ BookHelp 图片面 + LocalBook 的端口。
 * 只声明 CacheBookModel 消费的方法；未注入时相关路径显式抛错（fail-closed）。
 */
export interface CacheBookPlatformPort {
  /** 上游 ReadBook.book?.bookUrl == book.bookUrl */
  readBookIsCurrent(bookUrl: string): boolean;
  /** 上游 ReadBook.contentLoadFinish(book, chapter, content, resetPageOffset, canceled, preserveReadAloudPosition) */
  readBookContentLoadFinish(book: Book, chapter: BookChapter, content: string,
    resetPageOffset: boolean, canceled: boolean, preserveReadAloudPosition: boolean): void;
  /** 上游 ReadBook.downloadedChapters.add(chapter.index) */
  readBookAddDownloaded(chapterIndex: number): void;
  /** 上游 ReadBook.downloadFailChapters.remove(chapter.index) */
  readBookRemoveFailed(chapterIndex: number): void;
  /** 上游 ReadBook.downloadFailChapters[idx] = (old ?: 0) + 1 */
  readBookIncrementFailed(chapterIndex: number): void;
  /** 上游 BookHelp.getContent(book, chapter)（缺失返回 null） */
  bookHelpGetContent(book: Book, chapter: BookChapter): string | null;
  /** 上游 BookHelp.countImagesInContent(chapter, content) */
  bookHelpCountImagesInContent(chapter: BookChapter, content: string): number;
}

export type CacheBookTaskSuccessCallback = (value: string | null) => Promise<void>;
export type CacheBookTaskErrorCallback = (error: Error) => Promise<void>;
export type CacheBookTaskVoidCallback = () => Promise<void>;

/**
 * 上游 help/coroutine.Coroutine<T> 在 CacheBookModel 用到的子集（B 档平台替身）。
 * value 类型收窄为 string | null（正文任务成功值为 string；图片任务为 null），
 * 以避开 ArkTS 泛型集合不变性（上游 `Coroutine<*>` 的等价物）。
 */
export class CacheBookTask {
  private readonly source: () => Promise<string | null>;
  private timeoutMs: number = 0;
  private successCallback: CacheBookTaskSuccessCallback | null = null;
  private errorCallback: CacheBookTaskErrorCallback | null = null;
  private cancelCallback: CacheBookTaskVoidCallback | null = null;
  private finallyCallback: CacheBookTaskVoidCallback | null = null;
  private status: string = 'idle';

  constructor(source: () => Promise<string | null>) {
    this.source = source;
  }

  timeout(timeMillis: number): CacheBookTask {
    this.timeoutMs = timeMillis;
    return this;
  }

  onSuccess(block: CacheBookTaskSuccessCallback): CacheBookTask {
    this.successCallback = block;
    return this;
  }

  onError(block: CacheBookTaskErrorCallback): CacheBookTask {
    this.errorCallback = block;
    return this;
  }

  onCancel(block: CacheBookTaskVoidCallback): CacheBookTask {
    this.cancelCallback = block;
    return this;
  }

  onFinally(block: CacheBookTaskVoidCallback): CacheBookTask {
    this.finallyCallback = block;
    return this;
  }

  /** 上游 Coroutine.start()：惰性任务首次 start 才执行任务体 */
  start(): void {
    if (this.status !== 'idle') {
      return;
    }
    this.status = 'running';
    this.run().catch((err: Error) => {
      Logger.error('CacheBookTask run failed: ' + err.message);
    });
  }

  /** 上游 Coroutine.cancel()：无法中断底层 Promise，只标记取消并派发 onCancel/onFinally */
  cancel(): void {
    if (this.status === 'cancelled' || this.status === 'completed' || this.status === 'failed') {
      return;
    }
    this.status = 'cancelled';
    this.dispatchCancel();
  }

  private dispatchCancel(): void {
    this.runCancelCallbacks().catch((err: Error) => {
      Logger.error('CacheBookTask cancel callback failed: ' + err.message);
    });
  }

  private async runCancelCallbacks(): Promise<void> {
    if (this.cancelCallback !== null) {
      try {
        await this.cancelCallback();
      } catch (err) {
        Logger.error('CacheBookTask onCancel failed: ' + (err as Error).message);
      }
    }
    if (this.finallyCallback !== null) {
      try {
        await this.finallyCallback();
      } catch (err) {
        Logger.error('CacheBookTask onFinally failed: ' + (err as Error).message);
      }
    }
  }

  private async run(): Promise<void> {
    let value: string | null = null;
    let error: Error | null = null;
    try {
      if (this.timeoutMs > 0) {
        value = await CacheBookTask.awaitWithTimeout(this.source(), this.timeoutMs);
      } else {
        value = await this.source();
      }
    } catch (err) {
      error = err as Error;
    }
    if (this.status === 'cancelled') {
      return;
    }
    try {
      if (error !== null) {
        this.status = 'failed';
        if (this.errorCallback !== null) {
          await this.errorCallback(error);
        }
      } else {
        this.status = 'completed';
        if (this.successCallback !== null) {
          await this.successCallback(value);
        }
      }
    } catch (callbackError) {
      const cbErr: Error = callbackError as Error;
      if (this.status === 'completed' && this.errorCallback !== null) {
        this.status = 'failed';
        try {
          await this.errorCallback(cbErr);
        } catch (inner) {
          Logger.error('CacheBookTask onError failed: ' + (inner as Error).message);
        }
      } else {
        Logger.error('CacheBookTask callback failed: ' + cbErr.message);
      }
    }
    if (this.finallyCallback !== null) {
      try {
        await this.finallyCallback();
      } catch (err) {
        Logger.error('CacheBookTask onFinally failed: ' + (err as Error).message);
      }
    }
  }

  private static awaitWithTimeout(source: Promise<string | null>, ms: number): Promise<string | null> {
    return new Promise<string | null>((resolve: (value: string | null) => void,
      reject: (reason: Error) => void) => {
      let settled: boolean = false;
      const timer: number = setTimeout(() => {
        if (!settled) {
          settled = true;
          reject(new Error('Timed out waiting for ' + ms.toString() + ' ms'));
        }
      }, ms);
      source.then((value: string | null) => {
        if (!settled) {
          settled = true;
          clearTimeout(timer);
          resolve(value);
        }
      }, (error: Error) => {
        if (!settled) {
          settled = true;
          clearTimeout(timer);
          reject(error);
        }
      });
    });
  }
}

function wrapStringTask(task: CacheTask<string>): CacheBookTask {
  return new CacheBookTask(async (): Promise<string | null> => {
    const value: string = await task.startNow();
    return value;
  });
}

function wrapVoidTask(task: CacheTask<void>): CacheBookTask {
  return new CacheBookTask(async (): Promise<string | null> => {
    await task.startNow();
    return null;
  });
}

function delay(millis: number): Promise<void> {
  return new Promise<void>((resolve: () => void) => {
    setTimeout(() => {
      resolve();
    }, millis);
  });
}

/** 上游 ConcurrentException 的分界判定（exception/ConcurrentException.kt 尚未落地） */
function isConcurrentException(error: Error): boolean {
  return error.name === 'ConcurrentException';
}

/** 上游 kotlinx.coroutines.CancellationException 的分界判定（本端无协程库） */
function isCancellationException(error: Error): boolean {
  return error.name === 'CancellationException';
}

/** 上游 Throwable.localizedMessage（JS Error 为 message） */
function errorMessage(error: Error): string {
  return error.message !== undefined ? error.message : String(error);
}

class CacheIoContext implements CoroutineContextLike {
  readonly name: string = 'Dispatchers.IO';
}

const CACHE_IO_CONTEXT: CoroutineContextLike = new CacheIoContext();

export class CacheBookModel {
  /** Download timeout: 2 minutes（上游 companion DOWNLOAD_TIMEOUT_MS） */
  private static readonly DOWNLOAD_TIMEOUT_MS: number = 120000;

  bookSource: BookSource;
  book: Book;
  private readonly host: CacheBookModelHost;
  private readonly repository: CacheDownloadRepository;
  private readonly platformValue: CacheBookPlatformPort | null;
  private static repositoryFactory: (() => CacheDownloadRepository) | null = null;
  private static platformPort: CacheBookPlatformPort | null = null;

  private readonly queue: CacheDownloadQueue = new CacheDownloadQueue();
  private readonly onDownloadSet: Set<number> = new Set<number>();
  private readonly canceledDownloadSet: Set<number> = new Set<number>();
  private readonly pausedChapterSet: Set<number> = new Set<number>();
  private readonly pendingReadRequestMap: Map<number, PendingReadRequest> =
    new Map<number, PendingReadRequest>();
  private readonly chapterTasks: Map<number, CacheBookTask> = new Map<number, CacheBookTask>();
  private readonly tasks: Set<CacheBookTask> = new Set<CacheBookTask>();
  private readonly retryCountMap: Map<number, number> = new Map<number, number>();
  private stoppedValue: boolean = false;
  private waitingRetryValue: boolean = false;
  private loadingValue: boolean = false;
  private pausedValue: boolean = false;

  /** 组合根装配：CacheDownloadRepository 工厂 + ReadBook/BookHelp 端口（未装配即 fail-closed）。 */
  static install(repositoryFactory: () => CacheDownloadRepository, platform: CacheBookPlatformPort): void {
    CacheBookModel.repositoryFactory = repositoryFactory;
    CacheBookModel.platformPort = platform;
  }

  constructor(bookSource: BookSource, book: Book, host: CacheBookModelHost,
    repository: CacheDownloadRepository | null = null,
    platform: CacheBookPlatformPort | null = null) {
    this.bookSource = bookSource;
    this.book = book;
    this.host = host;
    this.repository = repository !== null ? repository : CacheBookModel.createRepository();
    this.platformValue = platform !== null ? platform : CacheBookModel.platformPort;
  }

  private static createRepository(): CacheDownloadRepository {
    const factory: (() => CacheDownloadRepository) | null = CacheBookModel.repositoryFactory;
    if (factory === null) {
      throw new Error('CacheBookModel: CacheDownloadRepository 工厂未注入（install 未调用）');
    }
    return factory();
  }

  private requirePlatform(): CacheBookPlatformPort {
    const port: CacheBookPlatformPort | null = this.platformValue;
    if (port === null) {
      throw new Error('CacheBookModel: CacheBookPlatformPort 未注入（install 未调用）');
    }
    return port;
  }

  private notifyDownloadSetChanged(): void {
    this.host.emitDownloadingIndices(this.book.bookUrl, new Set<number>(this.onDownloadSet));
    if (this.host.cacheBookMap.get(this.book.bookUrl) === this) {
      this.host.stateStore.updateBookQueue(this.book.bookUrl, this.queue.waitingCount(),
        new Set<number>(this.onDownloadSet), new Set<number>(this.pausedChapterSet));
    }
  }

  private notifyErrorChanged(): void {
    const errors: Set<number> = this.host.errorIndices(this.book.bookUrl);
    this.host.emitDownloadError(this.book.bookUrl, errors);
  }

  queueCounts(): CacheBookQueueCounts {
    return new CacheBookQueueCounts(this.queue.waitingCount(), this.onDownloadSet.size);
  }

  isWaiting(index: number): boolean {
    return this.queue.isWaiting(index);
  }

  isDownloading(index: number): boolean {
    return this.onDownloadSet.has(index);
  }

  isPaused(): boolean {
    return this.pausedValue;
  }

  /** 上游 isPaused(index: Int)（ArkTS 无同名重载，按仓库惯例分名） */
  isPausedChapter(index: number): boolean {
    return this.pausedChapterSet.has(index) ||
      (this.pausedValue && (this.queue.isWaiting(index) || this.onDownloadSet.has(index)));
  }

  downloadingIndices(): Set<number> {
    return new Set<number>(this.onDownloadSet);
  }

  pausedIndices(): Set<number> {
    return new Set<number>(this.pausedChapterSet);
  }

  pausedCount(): number {
    return this.pausedChapterSet.size + (this.pausedValue ?
      this.queue.waitingCount() + this.onDownloadSet.size : 0);
  }

  isRun(): boolean {
    return this.queue.waitingCount() > 0 || this.onDownloadSet.size > 0 ||
      this.loadingValue || this.chapterTasks.size > 0;
  }

  isStop(): boolean {
    return this.stoppedValue || (!this.isRun() && !this.waitingRetryValue);
  }

  isLoading(): boolean {
    return this.loadingValue;
  }

  isWaitingRetry(): boolean {
    return this.waitingRetryValue;
  }

  hasQueuedDownloads(): boolean {
    return this.queue.waitingCount() > 0 ||
      this.onDownloadSet.size > 0 ||
      this.pausedChapterSet.size > 0 ||
      this.loadingValue ||
      this.chapterTasks.size > 0;
  }

  hasRunnableDownloads(): boolean {
    return !this.pausedValue && (
      this.queue.waitingCount() > 0 ||
      this.onDownloadSet.size > 0 ||
      this.loadingValue ||
      this.chapterTasks.size > 0);
  }

  hasInFlightDownloads(): boolean {
    return this.waitingRetryValue || (!this.pausedValue && (
      this.onDownloadSet.size > 0 ||
      this.chapterTasks.size > 0 ||
      this.loadingValue));
  }

  hasLaunchableChapters(): boolean {
    return !this.pausedValue && (this.queue.hasLaunchableChapter(this.onDownloadSet) || this.loadingValue);
  }

  diagnostics(): CacheBookModelDiagnostics {
    return new CacheBookModelDiagnostics(this.queue.waitingCount(), this.onDownloadSet.size,
      this.chapterTasks.size, this.loadingValue, this.waitingRetryValue);
  }

  setLoading(): void {
    this.loadingValue = true;
    this.host.onTaskQueuesChanged(this.book.bookUrl);
  }

  pause(): boolean {
    if (!this.hasQueuedDownloads()) {
      return false;
    }
    this.pausedValue = true;
    this.loadingValue = false;
    this.waitingRetryValue = false;
    const running: number[] = Array.from(this.onDownloadSet);
    for (let i = 0; i < running.length; i++) {
      const index: number = running[i];
      this.canceledDownloadSet.add(index);
      this.pausedChapterSet.add(index);
      this.host.stateStore.clearChapterProgress(this.book.bookUrl, index);
    }
    this.onDownloadSet.clear();
    const waiting: number[] = this.queue.waitingIndices();
    for (let i = 0; i < waiting.length; i++) {
      const index: number = waiting[i];
      this.queue.removeChapter(index);
      this.pausedChapterSet.add(index);
    }
    const taskList: CacheBookTask[] = Array.from(this.chapterTasks.values());
    for (let i = 0; i < taskList.length; i++) {
      const task: CacheBookTask = taskList[i];
      this.tasks.delete(task);
      task.cancel();
    }
    this.chapterTasks.clear();
    this.notifyDownloadSetChanged();
    this.host.onTaskQueuesChanged(this.book.bookUrl);
    return true;
  }

  resume(): boolean {
    if (!this.pausedValue && this.pausedChapterSet.size === 0) {
      return false;
    }
    this.pausedValue = false;
    if (this.pausedChapterSet.size > 0) {
      this.queue.enqueueSelection(new ChapterSelectionIndices(new Set<number>(this.pausedChapterSet)));
      this.pausedChapterSet.clear();
    }
    this.notifyDownloadSetChanged();
    this.host.onTaskQueuesChanged(this.book.bookUrl);
    return true;
  }

  stop(): void {
    this.queue.clear();
    this.canceledDownloadSet.clear();
    this.pausedChapterSet.clear();
    this.chapterTasks.clear();
    this.pendingReadRequestMap.clear();
    const taskList: CacheBookTask[] = Array.from(this.tasks);
    for (let i = 0; i < taskList.length; i++) {
      taskList[i].cancel();
    }
    this.tasks.clear();
    this.retryCountMap.clear();
    this.stoppedValue = true;
    this.pausedValue = false;
    this.loadingValue = false;
    this.onDownloadSet.clear();
    this.notifyDownloadSetChanged();
    this.host.onTaskQueuesChanged(this.book.bookUrl);
  }

  /** 上游 addDownload(start, end)；单章形态 addDownload(index) 用 end=null 表达 */
  addDownload(start: number, end: number | null = null): void {
    const endIndex: number = end === null ? start : end;
    this.addRequest(new CacheDownloadRequest(this.book.bookUrl,
      new ChapterSelectionRange(start, endIndex), CacheDownloadSource.ReadPreload));
  }

  addDownloads(indices: number[]): void {
    const values: Set<number> = new Set<number>(indices);
    if (values.size === 0) {
      return;
    }
    this.addRequest(new CacheDownloadRequest(this.book.bookUrl,
      new ChapterSelectionIndices(values), CacheDownloadSource.Manual));
  }

  addRequest(request: CacheDownloadRequest): void {
    const enqueueExplicit: boolean = request.source !== CacheDownloadSource.ReadPreload;
    if (enqueueExplicit) {
      this.host.onExplicitBookQueued(this.book.bookUrl);
    }
    this.stoppedValue = false;
    const selected: Set<number> = this.selectionIndices(request.selection);
    if (this.pausedValue && request.source !== CacheDownloadSource.ReadPreload) {
      this.releaseBookPauseKeepingOnly(selected);
      this.pausedValue = false;
    }
    const selection: ChapterSelection = request.selection;
    if (selection instanceof ChapterSelectionRange) {
      const range: ChapterSelectionRange = selection as ChapterSelectionRange;
      for (let i = range.start; i <= range.end; i++) {
        this.canceledDownloadSet.delete(i);
        this.pausedChapterSet.delete(i);
      }
    } else if (selection instanceof ChapterSelectionIndices) {
      (selection as ChapterSelectionIndices).values.forEach((index: number) => {
        this.canceledDownloadSet.delete(index);
        this.pausedChapterSet.delete(index);
      });
    } else if (selection instanceof ChapterSelectionSingle) {
      const single: ChapterSelectionSingle = selection as ChapterSelectionSingle;
      this.canceledDownloadSet.delete(single.index);
      this.pausedChapterSet.delete(single.index);
    }
    this.queue.enqueue(request);
    // 单章/少量章节提到队首，避免排在失败重试之后；大 Range 保持懒游标
    if (selection instanceof ChapterSelectionSingle) {
      this.queue.prioritize((selection as ChapterSelectionSingle).index);
    } else if (selection instanceof ChapterSelectionIndices) {
      const indices: ChapterSelectionIndices = selection as ChapterSelectionIndices;
      if (indices.values.size <= 16) {
        const values: number[] = Array.from(indices.values).reverse();
        for (let i = 0; i < values.length; i++) {
          this.queue.prioritize(values[i]);
        }
      }
    }
    this.host.cacheBookMap.set(this.book.bookUrl, this);
    this.loadingValue = false;
    this.notifyDownloadSetChanged();
    this.host.onTaskQueuesChanged(this.book.bookUrl);
  }

  private onSuccess(chapter: BookChapter): void {
    this.onDownloadSet.delete(chapter.index);
    this.chapterTasks.delete(chapter.index);
    this.host.incrementSuccessCount(this.book.bookUrl, chapter.index);
    this.retryCountMap.delete(chapter.index);
    this.host.stateStore.markSuccess(this.book.bookUrl, chapter.index);
    this.notifyDownloadSetChanged();
    this.notifyErrorChanged();
    this.host.emitChapterCached(chapter);
  }

  private onPreError(chapter: BookChapter, error: Error): void {
    this.waitingRetryValue = true;
    if (!isConcurrentException(error)) {
      const current: number = this.retryCountMap.get(chapter.index) ?? 0;
      this.retryCountMap.set(chapter.index, current + 1);
      this.host.stateStore.markFailed(this.book.bookUrl, chapter.index);
    }
    this.onDownloadSet.delete(chapter.index);
    this.chapterTasks.delete(chapter.index);
  }

  private onPostError(chapter: BookChapter, error: Error): void {
    const retryCount: number = this.retryCountMap.get(chapter.index) ?? 0;
    if (retryCount < CACHE_DOWNLOAD_RETRY_LIMIT && !this.stoppedValue) {
      this.queue.enqueueSelection(new ChapterSelectionSingle(chapter.index));
    } else {
      Logger.error('下载' + this.book.name + '-' + chapter.title + '失败\n' + errorMessage(error));
    }
    this.waitingRetryValue = false;
  }

  /** 本次失败后还会重试则返回重试序号（1 起），否则返回 0（不必再等退避）。 */
  private retryAttemptAfterFailure(index: number): number {
    const attempt: number = this.retryCountMap.get(index) ?? 0;
    return (attempt >= 1 && attempt < CACHE_DOWNLOAD_RETRY_LIMIT && !this.stoppedValue) ? attempt : 0;
  }

  private onError(chapter: BookChapter, error: Error): void {
    this.onPreError(chapter, error);
    this.onPostError(chapter, error);
    this.notifyDownloadSetChanged();
    this.notifyErrorChanged();
  }

  private onCancel(index: number, requeue: boolean = true): void {
    this.onDownloadSet.delete(index);
    this.chapterTasks.delete(index);
    const wasCanceled: boolean = this.canceledDownloadSet.delete(index);
    if (requeue && !this.stoppedValue && !wasCanceled) {
      this.queue.enqueueSelection(new ChapterSelectionSingle(index));
    }
    this.notifyDownloadSetChanged();
  }

  private onFinally(): void {
    const bookUrl: string = this.book.bookUrl;
    const shouldRemove: boolean = this.queue.waitingCount() === 0 &&
      this.onDownloadSet.size === 0 && this.pausedChapterSet.size === 0;
    if (shouldRemove) {
      this.host.onTaskRemoved(bookUrl, false);
    } else {
      this.host.onTaskQueuesChanged(bookUrl);
    }
    this.notifyDownloadSetChanged();
  }

  removeDownload(index: number): boolean {
    const removedWaiting: boolean = this.queue.removeChapter(index);
    const removedPaused: boolean = this.pausedChapterSet.delete(index);
    const task: CacheBookTask | undefined = this.chapterTasks.get(index);
    this.chapterTasks.delete(index);
    const removedRunning: boolean = this.onDownloadSet.has(index) || task !== undefined;
    if (removedRunning) {
      this.canceledDownloadSet.add(index);
      this.onDownloadSet.delete(index);
      if (task !== undefined) {
        this.tasks.delete(task);
        task.cancel();
      }
    }
    if (!removedWaiting && !removedRunning && !removedPaused) {
      return false;
    }
    this.notifyDownloadSetChanged();
    if (this.queue.waitingCount() === 0 && this.onDownloadSet.size === 0 &&
      this.pausedChapterSet.size === 0) {
      this.host.onTaskRemoved(this.book.bookUrl, true);
    } else {
      this.host.onTaskQueuesChanged(this.book.bookUrl);
    }
    return true;
  }

  pauseDownload(index: number): boolean {
    const removedWaiting: boolean = this.queue.removeChapter(index);
    const task: CacheBookTask | undefined = this.chapterTasks.get(index);
    this.chapterTasks.delete(index);
    const removedRunning: boolean = this.onDownloadSet.has(index) || task !== undefined;
    if (!removedWaiting && !removedRunning) {
      return false;
    }
    this.pausedChapterSet.add(index);
    if (removedRunning) {
      this.canceledDownloadSet.add(index);
      this.onDownloadSet.delete(index);
      if (task !== undefined) {
        this.tasks.delete(task);
        task.cancel();
      }
    }
    this.host.stateStore.clearChapterProgress(this.book.bookUrl, index);
    this.notifyDownloadSetChanged();
    this.host.onTaskQueuesChanged(this.book.bookUrl);
    return true;
  }

  resumeDownload(index: number): boolean {
    const fromChapterPause: boolean = this.pausedChapterSet.delete(index);
    const bookPaused: boolean = this.pausedValue;
    if (!fromChapterPause && !bookPaused) {
      return false;
    }
    if (bookPaused) {
      this.releaseBookPauseKeepingOnly(new Set<number>([index]));
    }
    if (!this.queue.isWaiting(index)) {
      this.queue.enqueueSelection(new ChapterSelectionSingle(index));
    }
    this.queue.prioritize(index);
    this.notifyDownloadSetChanged();
    this.host.onTaskQueuesChanged(this.book.bookUrl);
    return true;
  }

  /** 解除整书暂停：仅 keepRunnable 留在等待队列，其余等待章转入单章暂停。 */
  private releaseBookPauseKeepingOnly(keepRunnable: Set<number>): void {
    if (!this.pausedValue) {
      return;
    }
    const waiting: number[] = this.queue.waitingIndices();
    for (let i = 0; i < waiting.length; i++) {
      const idx: number = waiting[i];
      if (!keepRunnable.has(idx)) {
        this.queue.removeChapter(idx);
        this.pausedChapterSet.add(idx);
      }
    }
    this.pausedValue = false;
  }

  private selectionIndices(selection: ChapterSelection): Set<number> {
    if (selection instanceof ChapterSelectionRange) {
      const range: ChapterSelectionRange = selection as ChapterSelectionRange;
      const out: Set<number> = new Set<number>();
      for (let i = range.start; i <= range.end; i++) {
        out.add(i);
      }
      return out;
    }
    if (selection instanceof ChapterSelectionIndices) {
      return new Set<number>((selection as ChapterSelectionIndices).values);
    }
    const single: ChapterSelectionSingle = selection as ChapterSelectionSingle;
    return new Set<number>([single.index]);
  }

  /** 上游 download(scope, context)：从待下载列表内取第一条下载（ArkTS 分名 downloadNext） */
  async downloadNext(scope: CoroutineScopeLike, context: CoroutineContextLike): Promise<void> {
    const candidate: CacheDownloadCandidate | null = this.nextDownloadCandidate();
    if (candidate === null) {
      return;
    }
    const chapterIndex: number = candidate.chapterIndex;
    const chapter: BookChapter | null = await this.repository.getChapter(this.book.bookUrl, chapterIndex);
    if (chapter === null) {
      this.onSkipped(chapterIndex);
      return;
    }
    if (chapter.isVolume) {
      this.host.emitChapterCached(chapter);
      this.onSkipped(chapterIndex);
      return;
    }
    if (this.repository.hasImageContent(this.book, chapter, this.queue.isExplicitDownload(chapter.index))) {
      this.onSkipped(chapterIndex);
      return;
    }
    if (this.repository.hasContent(this.book, chapter)) {
      this.reportImageDownloadProgress(chapter, 0, null);
      const raw: CacheTask<void> = this.repository.saveCachedImagesTask(scope, context,
        this.bookSource, this.book, chapter, CoroutineStart.LAZY,
        async (completed: number, total: number): Promise<void> => {
          this.reportImageDownloadProgress(chapter, completed, total);
        }, this.queue.isExplicitDownload(chapter.index));
      const task: CacheBookTask = wrapVoidTask(raw);
      if (!this.attachTaskIfActive(task, chapter, chapterIndex, scope, context, false)) {
        task.cancel();
        return;
      }
      task.start();
      return;
    }
    this.reportContentDownloadProgress(chapterIndex);
    const rawContent: CacheTask<string> = this.repository.cacheContentTask(scope, this.bookSource,
      this.book, chapter, context, CoroutineStart.LAZY, context);
    const task: CacheBookTask = wrapStringTask(rawContent).timeout(CacheBookModel.DOWNLOAD_TIMEOUT_MS);
    if (!this.attachTaskIfActive(task, chapter, chapterIndex, scope, context, true)) {
      task.cancel();
      return;
    }
    task.start();
  }

  private nextDownloadCandidate(): CacheDownloadCandidate | null {
    if (this.pausedValue) {
      return null;
    }
    const candidate: CacheDownloadCandidate | null = this.queue.next(this.book.bookUrl, this.onDownloadSet);
    if (candidate === null) {
      this.notifyDownloadSetChanged();
      if (!this.loadingValue && this.onDownloadSet.size === 0 && this.pausedChapterSet.size === 0) {
        this.host.onTaskRemoved(this.book.bookUrl, false);
      } else {
        this.host.onTaskQueuesChanged(this.book.bookUrl);
      }
      return null;
    }
    const chapterIndex: number = candidate.chapterIndex;
    if (this.onDownloadSet.has(chapterIndex)) {
      return null;
    }
    this.onDownloadSet.add(chapterIndex);
    this.host.stateStore.clearFailure(this.book.bookUrl, chapterIndex);
    this.notifyDownloadSetChanged();
    return candidate;
  }

  private onSkipped(index: number): void {
    this.onDownloadSet.delete(index);
    this.chapterTasks.delete(index);
    this.notifyDownloadSetChanged();
    if (this.queue.waitingCount() === 0 && this.onDownloadSet.size === 0 &&
      this.pausedChapterSet.size === 0 && !this.loadingValue) {
      this.host.onTaskRemoved(this.book.bookUrl, false);
    } else {
      this.host.onTaskQueuesChanged(this.book.bookUrl);
    }
  }

  private attachTaskIfActive(task: CacheBookTask, chapter: BookChapter, chapterIndex: number,
    scope: CoroutineScopeLike, context: CoroutineContextLike,
    chainImagesAfterContent: boolean = false): boolean {
    if (this.stoppedValue || this.pausedValue || !this.onDownloadSet.has(chapterIndex)) {
      if (!this.stoppedValue && this.pausedValue && this.onDownloadSet.delete(chapterIndex)) {
        this.queue.enqueueSelection(new ChapterSelectionSingle(chapterIndex));
        this.notifyDownloadSetChanged();
        this.host.onTaskQueuesChanged(this.book.bookUrl);
      }
      return false;
    }
    this.attachCallbacks(task, chapter, chapterIndex, scope, context, chainImagesAfterContent, null);
    this.chapterTasks.set(chapterIndex, task);
    this.tasks.add(task);
    return true;
  }

  private attachCallbacks(task: CacheBookTask, chapter: BookChapter, chapterIndex: number,
    scope: CoroutineScopeLike, context: CoroutineContextLike,
    chainImagesAfterContent: boolean = false, content: string | null = null): void {
    task.onSuccess(async (value: string | null): Promise<void> => {
      const explicitDownload: boolean = this.queue.isExplicitDownload(chapterIndex);
      if ((chainImagesAfterContent || explicitDownload)
        && !this.repository.hasImageContent(this.book, chapter, explicitDownload)) {
        let contentValue: string | null = value;
        if (contentValue === null) {
          contentValue = content;
        }
        if (contentValue === null) {
          contentValue = this.requirePlatform().bookHelpGetContent(this.book, chapter);
        }
        this.startImageCacheTask(scope, context, chapter, chapterIndex,
          contentValue === null ? '' : contentValue);
        return;
      }
      this.completeChapterCache(chapter, content !== null ? content : value);
    });
    task.onError(async (error: Error): Promise<void> => {
      this.onPreError(chapter, error);
      const attempt: number = this.retryAttemptAfterFailure(chapter.index);
      try {
        if (attempt > 0) {
          await delay(cacheRetryBackoffMs(attempt));
        }
      } finally {
        this.onPostError(chapter, error);
      }
      this.emitPendingReadError(chapter, error);
    });
    task.onCancel(async (): Promise<void> => {
      this.onCancel(chapterIndex, false);
      this.emitPendingReadCanceled(chapter);
    });
    task.onFinally(async (): Promise<void> => {
      if (this.chapterTasks.get(chapterIndex) === task) {
        this.chapterTasks.delete(chapterIndex);
        this.tasks.delete(task);
      }
      this.onFinally();
    });
  }

  private completeChapterCache(chapter: BookChapter, content: string | null): void {
    this.onSuccess(chapter);
    if (content !== null) {
      this.emitPendingReadContent(chapter, content);
    }
  }

  private startImageCacheTask(scope: CoroutineScopeLike, context: CoroutineContextLike,
    chapter: BookChapter, chapterIndex: number, content: string): void {
    if (this.stoppedValue || this.pausedValue || !this.onDownloadSet.has(chapterIndex)) {
      if (!this.stoppedValue && this.pausedValue && this.onDownloadSet.delete(chapterIndex)) {
        this.queue.enqueueSelection(new ChapterSelectionSingle(chapterIndex));
      } else {
        this.onDownloadSet.delete(chapterIndex);
      }
      this.host.stateStore.clearChapterProgress(this.book.bookUrl, chapterIndex);
      this.notifyDownloadSetChanged();
      this.host.onTaskQueuesChanged(this.book.bookUrl);
      return;
    }
    this.reportImageDownloadProgress(chapter, 0, null);
    const raw: CacheTask<void> = this.repository.saveCachedImagesTask(scope, context,
      this.bookSource, this.book, chapter, CoroutineStart.LAZY,
      async (completed: number, total: number): Promise<void> => {
        this.reportImageDownloadProgress(chapter, completed, total);
      }, this.queue.isExplicitDownload(chapter.index));
    const imageTask: CacheBookTask = wrapVoidTask(raw);
    this.attachCallbacks(imageTask, chapter, chapterIndex, scope, context, false, content);
    this.chapterTasks.set(chapterIndex, imageTask);
    this.tasks.add(imageTask);
    imageTask.start();
  }

  private reportContentDownloadProgress(chapterIndex: number): void {
    this.host.stateStore.updateChapterProgress(this.book.bookUrl, chapterIndex,
      new CacheChapterProgress(CacheChapterProgressPhase.CONTENT, 0, 1));
  }

  /** 上游 total 默认参数 = imageCountInChapter(chapter)（本端 total=null 时现算） */
  private reportImageDownloadProgress(chapter: BookChapter, completed: number,
    total: number | null = null): void {
    const totalCount: number = total === null ? this.imageCountInChapter(chapter) : total;
    this.host.stateStore.updateChapterProgress(this.book.bookUrl, chapter.index,
      new CacheChapterProgress(CacheChapterProgressPhase.IMAGES, completed, totalCount));
  }

  private imageCountInChapter(chapter: BookChapter): number {
    const content: string | null = this.requirePlatform().bookHelpGetContent(this.book, chapter);
    if (content === null) {
      return 0;
    }
    return this.requirePlatform().bookHelpCountImagesInContent(chapter, content);
  }

  private async ensureChapterImagesCached(chapter: BookChapter): Promise<void> {
    if (this.repository.hasImageContent(this.book, chapter, this.queue.isExplicitDownload(chapter.index))) {
      return;
    }
    this.reportImageDownloadProgress(chapter, 0, null);
    await this.repository.saveCachedImagesAwait(this.bookSource, this.book, chapter,
      async (completed: number, total: number): Promise<void> => {
        this.reportImageDownloadProgress(chapter, completed, total);
      }, this.queue.isExplicitDownload(chapter.index));
  }

  async downloadAwait(chapter: BookChapter): Promise<string> {
    this.onDownloadSet.add(chapter.index);
    this.queue.removeChapter(chapter.index);
    this.notifyDownloadSetChanged();
    try {
      const content: string = await this.repository.downloadContentAwait(this.bookSource, this.book, chapter);
      await this.ensureChapterImagesCached(chapter);
      this.onSuccess(chapter);
      const platform: CacheBookPlatformPort = this.requirePlatform();
      platform.readBookAddDownloaded(chapter.index);
      platform.readBookRemoveFailed(chapter.index);
      return content;
    } catch (e) {
      const error: Error = e as Error;
      if (isCancellationException(error)) {
        this.onCancel(chapter.index, false);
        return 'download canceled';
      }
      this.onError(chapter, error);
      this.requirePlatform().readBookIncrementFailed(chapter.index);
      return '获取正文失败\n' + errorMessage(error);
    } finally {
      this.host.onTaskQueuesChanged(this.book.bookUrl);
    }
  }

  /** 上游 download(scope, chapter, semaphore, resetPageOffset, preserveReadAloudPosition)（阅读页正文下载） */
  download(scope: CoroutineScopeLike, chapter: BookChapter, semaphore: SemaphoreLike | null = null,
    resetPageOffset: boolean = false, preserveReadAloudPosition: boolean = false): boolean {
    if (!this.markChapterDownloadStarted(chapter.index)) {
      // Chapter is already in onDownloadSet. Check if the task is actually alive.
      const hasLiveTask: boolean = this.chapterTasks.has(chapter.index);
      if (!hasLiveTask) {
        // Stale entry: onDownloadSet has the index but no live task. Clean up and retry.
        this.onDownloadSet.delete(chapter.index);
        this.notifyDownloadSetChanged();
        if (!this.markChapterDownloadStarted(chapter.index)) {
          this.markPendingReadRequest(chapter.index, resetPageOffset, preserveReadAloudPosition);
          return false;
        }
      } else {
        this.markPendingReadRequest(chapter.index, resetPageOffset, preserveReadAloudPosition);
        return true;
      }
    }
    const raw: CacheTask<string> = this.repository.downloadContentTask(scope, this.bookSource,
      this.book, chapter, CACHE_IO_CONTEXT, CoroutineStart.LAZY, CACHE_IO_CONTEXT, semaphore);
    const task: CacheBookTask = wrapStringTask(raw).timeout(CacheBookModel.DOWNLOAD_TIMEOUT_MS);
    task.onSuccess(async (content: string | null): Promise<void> => {
      const text: string = content === null ? '' : content;
      // 正文先交给阅读器；缓存成功态等图片完成后再标记
      this.downloadFinish(chapter, text, resetPageOffset, false, preserveReadAloudPosition);
      this.emitPendingReadContent(chapter, text);
      try {
        await this.ensureChapterImagesCached(chapter);
        this.onSuccess(chapter);
        const platform: CacheBookPlatformPort = this.requirePlatform();
        platform.readBookAddDownloaded(chapter.index);
        platform.readBookRemoveFailed(chapter.index);
      } catch (e) {
        const error: Error = e as Error;
        if (isCancellationException(error)) {
          throw error;
        }
        this.onError(chapter, error);
        this.requirePlatform().readBookIncrementFailed(chapter.index);
        // 不覆盖已展示的正文
      }
    });
    task.onError(async (error: Error): Promise<void> => {
      this.onError(chapter, error);
      this.requirePlatform().readBookIncrementFailed(chapter.index);
      this.downloadFinish(chapter, '获取正文失败\n' + errorMessage(error), resetPageOffset, false,
        preserveReadAloudPosition);
      this.emitPendingReadError(chapter, error);
    });
    task.onCancel(async (): Promise<void> => {
      this.onCancel(chapter.index, false);
      this.downloadFinish(chapter, 'download canceled', resetPageOffset, true, preserveReadAloudPosition);
    });
    task.onFinally(async (): Promise<void> => {
      if (this.chapterTasks.get(chapter.index) === task) {
        this.chapterTasks.delete(chapter.index);
      }
      this.host.onTaskQueuesChanged(this.book.bookUrl);
    });
    task.start();
    this.chapterTasks.set(chapter.index, task);
    return true;
  }

  private markChapterDownloadStarted(index: number): boolean {
    if (this.onDownloadSet.has(index)) {
      return false;
    }
    this.onDownloadSet.add(index);
    this.queue.removeChapter(index);
    this.notifyDownloadSetChanged();
    return true;
  }

  private markPendingReadRequest(index: number, resetPageOffset: boolean,
    preserveReadAloudPosition: boolean): void {
    const previous: PendingReadRequest | null = this.pendingReadRequestMap.get(index) ?? null;
    this.pendingReadRequestMap.set(index,
      mergePendingReadRequest(previous, resetPageOffset, preserveReadAloudPosition));
  }

  private consumePendingReadRequest(index: number): PendingReadRequest | null {
    const request: PendingReadRequest | null = this.pendingReadRequestMap.get(index) ?? null;
    this.pendingReadRequestMap.delete(index);
    return request;
  }

  private emitPendingReadContent(chapter: BookChapter, content: string): void {
    const request: PendingReadRequest | null = this.consumePendingReadRequest(chapter.index);
    if (request === null) {
      return;
    }
    this.downloadFinish(chapter, content, request.resetPageOffset, false,
      request.preserveReadAloudPosition);
  }

  private emitPendingReadError(chapter: BookChapter, error: Error): void {
    const request: PendingReadRequest | null = this.consumePendingReadRequest(chapter.index);
    if (request === null) {
      return;
    }
    this.downloadFinish(chapter, '获取正文失败\n' + errorMessage(error), request.resetPageOffset, false,
      request.preserveReadAloudPosition);
  }

  private emitPendingReadCanceled(chapter: BookChapter): void {
    const request: PendingReadRequest | null = this.consumePendingReadRequest(chapter.index);
    if (request === null) {
      return;
    }
    this.downloadFinish(chapter, 'download canceled', request.resetPageOffset, false,
      request.preserveReadAloudPosition);
  }

  private downloadFinish(chapter: BookChapter, content: string, resetPageOffset: boolean,
    canceled: boolean, preserveReadAloudPosition: boolean): void {
    const platform: CacheBookPlatformPort = this.requirePlatform();
    if (platform.readBookIsCurrent(this.book.bookUrl)) {
      platform.readBookContentLoadFinish(this.book, chapter, content, resetPageOffset, canceled,
        preserveReadAloudPosition);
    }
  }
}
