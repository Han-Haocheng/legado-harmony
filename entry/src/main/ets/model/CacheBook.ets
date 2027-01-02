/**
 * 缓存书协调器（逻辑/模型面 1:1）。上游：app/src/main/java/io/legado/app/model/CacheBook.kt（855 行）。
 * 上游 pin 2e2c63c3a7d2786719919fd0b11a197af9cf29bd（UPSTREAM_LOCK）。
 *
 * 对齐口径：类名 / 常量 / 公开方法名 / 字段 / 判定顺序 / 通知文案逐行对齐；允许的内部实现差异：
 *  - 上游 `object CacheBook` → 静态类（与 constant/* 的 object 落法一致）；
 *  - Kotlin 同名重载 ArkTS 不支持，按仓库惯例按参数形态分名：
 *    `getOrCreate(bookUrl)` → `getOrCreateByUrl(bookUrl)`；
 *    `start(context, book, selectedIndices)` → `startIndices(book, selectedIndices)`；
 *    `start(context, book, startIndex, endIndex)` → `start(book, startIndex, endIndex)`；
 *    `start(context, request, isLocal)` → `startRequest(request, isLocal)`；
 *    `start(context, requests)` → `startRequests(requests)`；
 *    `removePendingAdmission(request)` → `removePendingAdmissionRequest(request)`；
 *  - Android `Context` 参数 → 平台上下文由 `install(...)` 注入的 `CacheBookServiceContext` 承担，
 *    公开入口去掉 context 形参（bridge/ui 既有调用点 `remove(bookUrl)` / `start(book, start, end)` 同形保留）；
 *  - kotlinx.coroutines：`delay` → setTimeout（cacheBookDelay）、`Mutex` → CacheBookMutex、
 *    `CompletableDeferred` → CacheBookDeferred、`withTimeout` → Promise.race 定时器；
 *    `flow { ... }.onStart{}.onEachParallel(concurrency){ ... }.onCompletion{}.collect()` →
 *    `runProcessFlow`：循环按上游 emit 顺序逐个 `downloadNext`，以 inflight 队列实现
 *    `flatMapMerge(concurrency)` 的并发上限（emit 到上限时等待任一完成），收尾等全部完成；
 *    `workingState.first { it }` → `waitWorkingState()`（setWorkingState(true) 时唤醒）；
 *    协程取消（currentCoroutineContext().isActive）未模拟（失效范围见 known-deviations M-5b-1）。
 *  - kotlinx.flow：`downloadStateFlow` → `getDownloadState()/subscribeDownloadState`（委托 stateStore）；
 *    `cacheSuccessFlow` / `queueChangedFlow` → `subscribeCacheSuccess/subscribeQueueChanged`；
 *    `downloadSummaryFlow` / `pendingAdmissionFlow` / `downloadingIndicesFlow` / `downloadErrorFlow`
 *    → `getDownloadSummaryFlow()`（见下方 getter 口径）+ subscribe*（当前值 + 订阅回调）；
 *    `Pair<String, Set<Int>>` → `CacheBookBookIndicesState`；
 *  - Koin `DownloadCacheSettingsGateway` / `appDb` → `install(...)` 注入的 getter 闭包（未装配即 fail-closed）；
 *  - 旧波 3 兼容面（既有 ui/bridge/data 调用点）：`CacheBookState` / `CacheQueueEntry` / `getState` /
 *    `getPendingAdmission` / `isDownloadRunning` / `startAll` / `onCacheSuccess/onQueueChanged/onStateChange`，
 *    只是把 canonical 状态投影给旧读面，不承载第二套执行逻辑（登记见 docs/known-deviations.md「其余逻辑根批 M-5b-1」）。
 */
import { Book } from '../data/entities/Book';
import { BookChapter } from '../data/entities/BookChapter';
import { BookSource } from '../data/entities/BookSource';
import type { CacheableBook } from '../data/entities/CacheableBook';
import type { BookDao } from '../data/dao/BookDao';
import type { BookSourceDao } from '../data/dao/BookSourceDao';
import type { BookChapterDao } from '../data/dao/BookChapterDao';
import type { DownloadCacheSettingsGateway } from '../domain/gateway/DownloadCacheSettingsGateway';
import {
  CacheDownloadRequest,
  CacheDownloadSource,
  ChapterSelectionIndices,
  ChapterSelectionRange,
  ChapterSelectionSingle,
} from './cache/CacheDownloadModels';
import type { ChapterSelection } from './cache/CacheDownloadModels';
import { CacheDownloadStateStore } from './cache/CacheDownloadStateStore';
import type { CacheDownloadState } from './cache/CacheDownloadModels';
import { ExplicitCacheBookFifo } from './cache/ExplicitCacheBookFifo';
import { CacheBookModel } from './CacheBookModel';
import type { CacheBookModelHost } from './CacheBookModel';
import { CacheBookService } from '../service/CacheBookService';
import type { CacheBookServiceContext } from '../service/CacheBookService';
import { CacheBookServiceIntent } from '../service/CacheBookService';
import { IntentAction } from '../constant/IntentAction';
import { isLocal } from '../help/book/BookExtensions';
import { Logger } from '../utils/AppLog';
import type { CoroutineContextLike, CoroutineScopeLike } from './cache/CacheDownloadRepository';

/** 上游 CacheBook.maxDownloadConcurrency = 8 */
export const CACHE_BOOK_MAX_DOWNLOAD_CONCURRENCY: number = 8;

/** 上游 CacheBook.Diagnostics（嵌套 data class → 顶层类） */
export class CacheBookDiagnostics {
  readonly activeBookCount: number;
  readonly waitingChapterCount: number;
  readonly runningChapterCount: number;
  readonly trackedChapterTaskCount: number;
  readonly loadingBookCount: number;
  readonly retryingBookCount: number;

  constructor(activeBookCount: number, waitingChapterCount: number, runningChapterCount: number,
    trackedChapterTaskCount: number, loadingBookCount: number, retryingBookCount: number) {
    this.activeBookCount = activeBookCount;
    this.waitingChapterCount = waitingChapterCount;
    this.runningChapterCount = runningChapterCount;
    this.trackedChapterTaskCount = trackedChapterTaskCount;
    this.loadingBookCount = loadingBookCount;
    this.retryingBookCount = retryingBookCount;
  }
}

/** 上游 private data class QueueStats */
class CacheBookQueueStats {
  readonly waitingCount: number;
  readonly downloadingCount: number;

  constructor(waitingCount: number, downloadingCount: number) {
    this.waitingCount = waitingCount;
    this.downloadingCount = downloadingCount;
  }
}

/** 上游 downloadingIndicesFlow/downloadErrorFlow 的 Pair<String, Set<Int>> 投影 */
export class CacheBookBookIndicesState {
  readonly bookUrl: string;
  readonly indices: Set<number>;

  constructor(bookUrl: string, indices: Set<number>) {
    this.bookUrl = bookUrl;
    this.indices = indices;
  }
}

/** 平台替身：kotlinx.coroutines.delay（单线程事件循环 + 平台定时器） */
export function cacheBookDelay(millis: number): Promise<void> {
  return new Promise<void>((resolve: () => void): void => {
    setTimeout((): void => {
      resolve();
    }, millis);
  });
}

/** 平台替身：kotlinx.coroutines.sync.Mutex（单线程事件循环下用 promise 链保证互斥） */
export class CacheBookMutex {
  private tail: Promise<void> = Promise.resolve();

  async withLock<T>(block: () => Promise<T>): Promise<T> {
    const previous: Promise<void> = this.tail;
    let release: () => void = (): void => {};
    this.tail = new Promise<void>((resolve: (value: void) => void): void => {
      release = (): void => {
        resolve();
      };
    });
    await previous;
    try {
      return await block();
    } finally {
      release();
    }
  }
}

/** 平台替身：kotlinx.coroutines.CompletableDeferred（首次 complete 生效，await 即取结果或挂起） */
export class CacheBookDeferred<T> {
  private done: boolean = false;
  private value: T | null = null;
  private waiters: Array<(value: T) => void> = [];

  complete(value: T): boolean {
    if (this.done) {
      return false;
    }
    this.done = true;
    this.value = value;
    const list: Array<(value: T) => void> = this.waiters;
    this.waiters = [];
    for (const waiter of list) {
      waiter(value);
    }
    return true;
  }

  await(): Promise<T> {
    if (this.done) {
      return Promise.resolve(this.value as T);
    }
    return new Promise<T>((resolve: (value: T) => void): void => {
      this.waiters.push(resolve);
    });
  }
}

/** 旧波 3 兼容：CacheBookState 投影（见文件头兼容面说明；数据源 = canonical stateStore） */
export class CacheBookState {
  bookUrl: string = '';
  waitingCount: number = 0;
  runningIndices: number[] = [];
  successCount: number = 0;
  failedIndices: number[] = [];
  failureMessage: string | null = null;

  get isRunning(): boolean {
    return this.waitingCount > 0 || this.runningIndices.length > 0;
  }
}

/** 旧波 3 兼容：批量入队条目（上游 CacheBook.start(context, requests) 的载荷在旧调用点的形状） */
export class CacheQueueEntry {
  readonly book: Book;
  readonly startIndex: number;
  readonly endIndex: number;

  constructor(book: Book, startIndex: number, endIndex: number) {
    this.book = book;
    this.startIndex = startIndex;
    this.endIndex = endIndex;
  }
}

/** 上游 CacheBook.CacheBookCoordinator 的 ArkTS 承载（调度状态 + 单飞 processMutex） */
class CacheBookCoordinator {
  readonly taskMap: Map<string, CacheBookModel> = new Map<string, CacheBookModel>();
  private readonly processMutex: CacheBookMutex = new CacheBookMutex();
  private workingStateValue: boolean = true;
  private workingStateWaiters: Array<() => void> = [];

  setWorkingState(value: boolean): void {
    this.workingStateValue = value;
    if (value) {
      const waiters: Array<() => void> = this.workingStateWaiters;
      this.workingStateWaiters = [];
      for (const waiter of waiters) {
        waiter();
      }
    }
  }

  private waitWorkingState(): Promise<void> {
    if (this.workingStateValue) {
      return Promise.resolve();
    }
    return new Promise<void>((resolve: () => void): void => {
      this.workingStateWaiters.push(resolve);
    });
  }

  async startProcessJob(context: CoroutineContextLike): Promise<void> {
    await this.processMutex.withLock(async (): Promise<void> => {
      this.setWorkingState(true);
      const concurrency: number = clampThreadCount(
        CacheBook.requireSettingsGateway().currentSettings.cacheBookThreadCount, 1, CACHE_BOOK_MAX_DOWNLOAD_CONCURRENCY);
      CacheBook.updateSummary();
      try {
        await this.runProcessFlow(concurrency, context);
      } finally {
        CacheBook.updateSummary();
      }
    });
  }

  private async runProcessFlow(concurrency: number, context: CoroutineContextLike): Promise<void> {
    const inflight: Array<Promise<void>> = [];
    let firstError: Error | null = null;
    const scope: CoroutineScopeLike = new CacheBookScopeImpl();
    const launch = (model: CacheBookModel): void => {
      const running: Promise<void> = model.downloadNext(scope, context).then((): void => {
        removePromise(inflight, tracked);
      }, (error: Error): void => {
        if (firstError === null) {
          firstError = error;
        }
        removePromise(inflight, tracked);
      });
      const tracked: Promise<void> = running;
      inflight.push(tracked);
    };
    const emitModel = async (model: CacheBookModel): Promise<void> => {
      while (inflight.length >= concurrency) {
        await Promise.race(inflight);
      }
      launch(model);
    };
    while (this.taskMap.size > 0 && !CacheBook.isPausedValue) {
      if (!this.workingStateValue) {
        await this.waitWorkingState();
      }
      let emitted: boolean = false;
      const fifoOrder: string[] = CacheBook.explicitFifo.snapshot();
      let fifoHead: string | null = this.selectExclusiveFifoHead(fifoOrder);
      if (fifoHead === null) {
        const secondOrder: string[] = CacheBook.explicitFifo.snapshot();
        fifoHead = this.selectExclusiveFifoHead(secondOrder);
      }
      if (fifoHead !== null) {
        const headModel: CacheBookModel | null = this.taskMap.get(fifoHead) ?? null;
        if (headModel !== null && headModel.hasLaunchableChapters()) {
          for (let i: number = 0; i < concurrency; i++) {
            if (headModel.hasLaunchableChapters()) {
              await emitModel(headModel);
              emitted = true;
            }
          }
        }
      }
      const explicitBookUrls: Set<string> = new Set<string>(CacheBook.explicitFifo.snapshot());
      for (const entry of Array.from(this.taskMap.entries())) {
        const bookUrl: string = entry[0];
        const model: CacheBookModel = entry[1];
        if (explicitBookUrls.has(bookUrl)) {
          continue;
        }
        if (model.hasLaunchableChapters()) {
          await emitModel(model);
          emitted = true;
        }
      }
      if (!emitted) {
        let keepWaiting: boolean = false;
        for (const model of this.taskMap.values()) {
          if (model.isLoading() || model.isWaitingRetry() || model.hasRunnableDownloads()) {
            keepWaiting = true;
            break;
          }
        }
        if (keepWaiting) {
          await cacheBookDelay(800);
        } else {
          break;
        }
      }
    }
    await Promise.all(inflight);
    if (firstError !== null) {
      throw firstError;
    }
  }

  private selectExclusiveFifoHead(order: string[]): string | null {
    for (const bookUrl of order) {
      const model: CacheBookModel | undefined = this.taskMap.get(bookUrl);
      if (model === undefined) {
        continue;
      }
      if (model.hasRunnableDownloads() || model.isWaitingRetry()) {
        return bookUrl;
      }
    }
    return null;
  }
}

class CacheBookScopeImpl implements CoroutineScopeLike {
  readonly name: string = 'CacheBookScope';
}

function removePromise(list: Array<Promise<void>>, target: Promise<void>): void {
  const index: number = list.indexOf(target);
  if (index >= 0) {
    list.splice(index, 1);
  }
}

function clampThreadCount(value: number, min: number, max: number): number {
  if (value < min) {
    return min;
  }
  if (value > max) {
    return max;
  }
  return value;
}

/** 上游 Throwable.localizedMessage 的 ArkTS 投影（JS Error 为 message） */
export function cacheBookErrorMessage(error: Error): string {
  return error.message !== undefined ? error.message : String(error);
}

function selectionValid(request: CacheDownloadRequest): boolean {
  const selection: ChapterSelection = request.selection;
  if (selection instanceof ChapterSelectionRange) {
    return (selection as ChapterSelectionRange).end >= (selection as ChapterSelectionRange).start;
  }
  if (selection instanceof ChapterSelectionIndices) {
    return (selection as ChapterSelectionIndices).values.size > 0;
  }
  return true;
}

function pendingChapterCount(request: CacheDownloadRequest): number {
  const selection: ChapterSelection = request.selection;
  if (selection instanceof ChapterSelectionRange) {
    const range: ChapterSelectionRange = selection as ChapterSelectionRange;
    return range.end - range.start + 1;
  }
  if (selection instanceof ChapterSelectionIndices) {
    return (selection as ChapterSelectionIndices).values.size;
  }
  return 1;
}

/** 上游 ModelHostImpl（嵌套 private class）→ 顶层类，委托回 CacheBook 静态面 */
class CacheBookModelHostImpl implements CacheBookModelHost {
  get stateStore(): CacheDownloadStateStore {
    return CacheBook.stateStore;
  }

  get cacheBookMap(): Map<string, CacheBookModel> {
    return CacheBook.cacheBookMap;
  }

  incrementSuccessCount(bookUrl: string, chapterIndex: number): number {
    return CacheBook.markChapterCached(bookUrl, chapterIndex);
  }

  onTaskQueuesChanged(bookUrl: string): void {
    CacheBook.notifyTaskQueuesChanged(bookUrl);
  }

  onTaskRemoved(bookUrl: string, clearState: boolean = false): void {
    CacheBook.notifyTaskRemoved(bookUrl, clearState);
  }

  onExplicitBookQueued(bookUrl: string): void {
    CacheBook.onExplicitBookQueued(bookUrl);
  }

  emitDownloadingIndices(bookUrl: string, indices: Set<number>): void {
    CacheBook.emitDownloadingIndices(bookUrl, indices);
  }

  emitDownloadError(bookUrl: string, indices: Set<number>): void {
    CacheBook.emitDownloadError(bookUrl, indices);
  }

  emitChapterCached(chapter: BookChapter): void {
    CacheBook.emitCacheSuccess(chapter);
  }

  errorIndices(bookUrl: string): Set<number> {
    return CacheBook.errorIndices(bookUrl);
  }
}

export class CacheBook {
  /** 上游 const val maxDownloadConcurrency = 8 */
  static readonly maxDownloadConcurrency: number = CACHE_BOOK_MAX_DOWNLOAD_CONCURRENCY;
  private static readonly SUMMARY_UPDATE_THROTTLE_MS: number = 100;

  /** 平台装配（上游 Koin/appDb/Context 的替身入口；未装配即 fail-closed） */
  private static bookDaoGetter: (() => BookDao) | null = null;
  private static bookSourceDaoGetter: (() => BookSourceDao) | null = null;
  private static bookChapterDaoGetter: (() => BookChapterDao) | null = null;
  private static settingsGatewayGetter: (() => DownloadCacheSettingsGateway) | null = null;
  private static serviceContextGetter: (() => CacheBookServiceContext | null) | null = null;

  private static modelHost: CacheBookModelHost = new CacheBookModelHostImpl();
  private static coordinator: CacheBookCoordinator = new CacheBookCoordinator();
  private static explicitFifo: ExplicitCacheBookFifo = new ExplicitCacheBookFifo();
  private static stateStore: CacheDownloadStateStore = new CacheDownloadStateStore();
  private static pendingRemoveRequests: Map<number, CacheBookDeferred<boolean>> =
    new Map<number, CacheBookDeferred<boolean>>();
  private static pendingRequestIdCounter: number = 0;
  private static isPausedValue: boolean = false;

  // ---- kotlinx.flow 投影：当前值 + 订阅回调 ----
  private static cacheSuccessListeners: Array<(chapter: BookChapter) => void> = [];
  private static queueChangedListeners: Array<(bookUrl: string) => void> = [];
  private static downloadSummaryValue: string = '';
  private static downloadSummaryListeners: Array<(summary: string) => void> = [];
  private static pendingAdmissionValue: Map<string, number> = new Map<string, number>();
  private static pendingAdmissionListeners: Array<(pending: Map<string, number>) => void> = [];
  private static downloadingIndicesValue: CacheBookBookIndicesState =
    new CacheBookBookIndicesState('', new Set<number>());
  private static downloadingIndicesListeners: Array<(state: CacheBookBookIndicesState) => void> = [];
  private static downloadErrorValue: CacheBookBookIndicesState =
    new CacheBookBookIndicesState('', new Set<number>());
  private static downloadErrorListeners: Array<(state: CacheBookBookIndicesState) => void> = [];
  private static lastQueueStats: CacheBookQueueStats = new CacheBookQueueStats(0, 0);
  private static lastSummaryUpdateTime: number = 0;
  private static successDownloadCount: number = 0;
  private static uniqueCachedCount: number = 0;
  private static successChapterIndices: Map<string, Set<number>> = new Map<string, Set<number>>();

  // ---- 旧波 3 兼容回调（仅既有 ui 调用点使用；canonical 侧走订阅） ----
  static onCacheSuccess: (chapter: BookChapter) => void = (): void => {};
  static onQueueChanged: (bookUrl: string) => void = (): void => {};
  static onStateChange: () => void = (): void => {};

  /** 组合根装配（AppModule.init）：DAO/设置网关 getter + 前台服务上下文（未落地时可传 null getter → fail-closed）。 */
  static install(
    bookDaoGetter: () => BookDao,
    bookSourceDaoGetter: () => BookSourceDao,
    bookChapterDaoGetter: () => BookChapterDao,
    settingsGatewayGetter: () => DownloadCacheSettingsGateway,
    serviceContextGetter: (() => CacheBookServiceContext | null) | null,
  ): void {
    CacheBook.bookDaoGetter = bookDaoGetter;
    CacheBook.bookSourceDaoGetter = bookSourceDaoGetter;
    CacheBook.bookChapterDaoGetter = bookChapterDaoGetter;
    CacheBook.settingsGatewayGetter = settingsGatewayGetter;
    CacheBook.serviceContextGetter = serviceContextGetter;
  }

  private static requireBookDao(): BookDao {
    const getter: (() => BookDao) | null = CacheBook.bookDaoGetter;
    if (getter === null) {
      throw new Error('CacheBook: bookDao 未装配（AppModule 未调用 install）');
    }
    return getter();
  }

  private static requireBookSourceDao(): BookSourceDao {
    const getter: (() => BookSourceDao) | null = CacheBook.bookSourceDaoGetter;
    if (getter === null) {
      throw new Error('CacheBook: bookSourceDao 未装配（AppModule 未调用 install）');
    }
    return getter();
  }

  private static requireBookChapterDao(): BookChapterDao {
    const getter: (() => BookChapterDao) | null = CacheBook.bookChapterDaoGetter;
    if (getter === null) {
      throw new Error('CacheBook: bookChapterDao 未装配（AppModule 未调用 install）');
    }
    return getter();
  }

  static requireSettingsGateway(): DownloadCacheSettingsGateway {
    const getter: (() => DownloadCacheSettingsGateway) | null = CacheBook.settingsGatewayGetter;
    if (getter === null) {
      throw new Error('CacheBook: DownloadCacheSettingsGateway 未装配（AppModule 未调用 install）');
    }
    return getter();
  }

  private static requireServiceContext(): CacheBookServiceContext {
    const getter: (() => CacheBookServiceContext | null) | null = CacheBook.serviceContextGetter;
    if (getter === null) {
      throw new Error('前台服务上下文未装配');
    }
    const context: CacheBookServiceContext | null = getter();
    if (context === null) {
      throw new Error('前台服务上下文未装配');
    }
    return context;
  }

  // ---- 读面（上游 val Flow 的当前值 + 订阅入口） ----

  /** 上游 downloadStateFlow.value（委托 stateStore） */
  static getDownloadState(): CacheDownloadState {
    return CacheBook.stateStore.state;
  }

  /** 上游 downloadStateFlow.collect { }（委托 stateStore） */
  static subscribeDownloadState(listener: (state: CacheDownloadState) => void): () => void {
    return CacheBook.stateStore.subscribe(listener);
  }

  /** 上游 downloadSummaryFlow.value */
  static getDownloadSummaryFlow(): string {
    return CacheBook.downloadSummaryValue;
  }

  static subscribeDownloadSummary(listener: (summary: string) => void): () => void {
    CacheBook.downloadSummaryListeners.push(listener);
    return (): void => {
      const index: number = CacheBook.downloadSummaryListeners.indexOf(listener);
      if (index >= 0) {
        CacheBook.downloadSummaryListeners.splice(index, 1);
      }
    };
  }

  /** 上游 pendingAdmissionFlow.value（同时是旧波 3 getPendingAdmission 兼容读面） */
  static getPendingAdmission(): Map<string, number> {
    return CacheBook.pendingAdmissionValue;
  }

  static subscribePendingAdmission(listener: (pending: Map<string, number>) => void): () => void {
    CacheBook.pendingAdmissionListeners.push(listener);
    return (): void => {
      const index: number = CacheBook.pendingAdmissionListeners.indexOf(listener);
      if (index >= 0) {
        CacheBook.pendingAdmissionListeners.splice(index, 1);
      }
    };
  }

  /** 上游 downloadingIndicesFlow.value */
  static getDownloadingIndices(): CacheBookBookIndicesState {
    return CacheBook.downloadingIndicesValue;
  }

  static subscribeDownloadingIndices(listener: (state: CacheBookBookIndicesState) => void): () => void {
    CacheBook.downloadingIndicesListeners.push(listener);
    return (): void => {
      const index: number = CacheBook.downloadingIndicesListeners.indexOf(listener);
      if (index >= 0) {
        CacheBook.downloadingIndicesListeners.splice(index, 1);
      }
    };
  }

  /** 上游 downloadErrorFlow.value */
  static getDownloadError(): CacheBookBookIndicesState {
    return CacheBook.downloadErrorValue;
  }

  static subscribeDownloadError(listener: (state: CacheBookBookIndicesState) => void): () => void {
    CacheBook.downloadErrorListeners.push(listener);
    return (): void => {
      const index: number = CacheBook.downloadErrorListeners.indexOf(listener);
      if (index >= 0) {
        CacheBook.downloadErrorListeners.splice(index, 1);
      }
    };
  }

  /** 上游 cacheSuccessFlow.collect { } */
  static subscribeCacheSuccess(listener: (chapter: BookChapter) => void): () => void {
    CacheBook.cacheSuccessListeners.push(listener);
    return (): void => {
      const index: number = CacheBook.cacheSuccessListeners.indexOf(listener);
      if (index >= 0) {
        CacheBook.cacheSuccessListeners.splice(index, 1);
      }
    };
  }

  /** 上游 queueChangedFlow.collect { } */
  static subscribeQueueChanged(listener: (bookUrl: string) => void): () => void {
    CacheBook.queueChangedListeners.push(listener);
    return (): void => {
      const index: number = CacheBook.queueChangedListeners.indexOf(listener);
      if (index >= 0) {
        CacheBook.queueChangedListeners.splice(index, 1);
      }
    };
  }

  private static emitCacheSuccess(chapter: BookChapter): void {
    const listeners: Array<(chapter: BookChapter) => void> = CacheBook.cacheSuccessListeners.slice();
    for (const listener of listeners) {
      listener(chapter);
    }
    CacheBook.onCacheSuccess(chapter);
  }

  private static emitQueueChanged(bookUrl: string): void {
    const listeners: Array<(bookUrl: string) => void> = CacheBook.queueChangedListeners.slice();
    for (const listener of listeners) {
      listener(bookUrl);
    }
    CacheBook.onQueueChanged(bookUrl);
  }

  private static emitDownloadingIndices(bookUrl: string, indices: Set<number>): void {
    CacheBook.downloadingIndicesValue = new CacheBookBookIndicesState(bookUrl, new Set<number>(indices));
    const listeners: Array<(state: CacheBookBookIndicesState) => void> =
      CacheBook.downloadingIndicesListeners.slice();
    for (const listener of listeners) {
      listener(CacheBook.downloadingIndicesValue);
    }
  }

  private static emitDownloadError(bookUrl: string, indices: Set<number>): void {
    CacheBook.downloadErrorValue = new CacheBookBookIndicesState(bookUrl, new Set<number>(indices));
    const listeners: Array<(state: CacheBookBookIndicesState) => void> =
      CacheBook.downloadErrorListeners.slice();
    for (const listener of listeners) {
      listener(CacheBook.downloadErrorValue);
    }
  }

  private static setDownloadSummary(summary: string): void {
    if (summary !== CacheBook.downloadSummaryValue) {
      CacheBook.downloadSummaryValue = summary;
      const listeners: Array<(summary: string) => void> = CacheBook.downloadSummaryListeners.slice();
      for (const listener of listeners) {
        listener(summary);
      }
    }
  }

  private static setPendingAdmission(pending: Map<string, number>): void {
    CacheBook.pendingAdmissionValue = pending;
    const listeners: Array<(pending: Map<string, number>) => void> =
      CacheBook.pendingAdmissionListeners.slice();
    for (const listener of listeners) {
      listener(pending);
    }
  }

  private static notifyStateChange(): void {
    CacheBook.onStateChange();
  }

  /** 上游 cacheBookMap: ConcurrentHashMap<String, CacheBookModel> */
  static get cacheBookMap(): Map<string, CacheBookModel> {
    return CacheBook.coordinator.taskMap;
  }

  /** 上游 markChapterCached（private）：返回值是本次会话的完成单元数 */
  private static markChapterCached(bookUrl: string, chapterIndex: number): number {
    let indices: Set<number> | undefined = CacheBook.successChapterIndices.get(bookUrl);
    if (indices === undefined) {
      indices = new Set<number>();
      CacheBook.successChapterIndices.set(bookUrl, indices);
    }
    if (!indices.has(chapterIndex)) {
      indices.add(chapterIndex);
      CacheBook.uniqueCachedCount++;
    }
    CacheBook.successDownloadCount++;
    return CacheBook.successDownloadCount;
  }

  private static clearSuccessCount(): void {
    CacheBook.successChapterIndices.clear();
    CacheBook.uniqueCachedCount = 0;
    CacheBook.successDownloadCount = 0;
  }

  static errorIndices(bookUrl: string): Set<number> {
    const state = CacheBook.stateStore.bookState(bookUrl);
    return state === null ? new Set<number>() : new Set<number>(state.failedIndices);
  }

  static markBookFailed(bookUrl: string, message: string): void {
    CacheBook.removePendingAdmission(bookUrl);
    CacheBook.stateStore.markBookFailed(bookUrl, message);
    CacheBook.updateSummary();
    CacheBook.emitQueueChanged(bookUrl);
  }

  static diagnostics(): CacheBookDiagnostics {
    let waiting: number = 0;
    let running: number = 0;
    let trackedTasks: number = 0;
    let loading: number = 0;
    let retrying: number = 0;
    CacheBook.cacheBookMap.forEach((model: CacheBookModel): void => {
      const item = model.diagnostics();
      waiting += item.waitingChapterCount;
      running += item.runningChapterCount;
      trackedTasks += item.trackedChapterTaskCount;
      if (item.isLoading) {
        loading++;
      }
      if (item.waitingRetry) {
        retrying++;
      }
    });
    return new CacheBookDiagnostics(CacheBook.cacheBookMap.size, waiting, running, trackedTasks, loading, retrying);
  }

  private static collectQueueStats(): CacheBookQueueStats {
    const state: CacheDownloadState = CacheBook.stateStore.state;
    let pendingSum: number = 0;
    CacheBook.pendingAdmissionValue.forEach((value: number): void => {
      pendingSum += value;
    });
    return new CacheBookQueueStats(state.totalWaiting + pendingSum, state.totalRunning);
  }

  private static updateSummary(): void {
    const now: number = Date.now();
    if (now - CacheBook.lastSummaryUpdateTime < CacheBook.SUMMARY_UPDATE_THROTTLE_MS) {
      return;
    }
    CacheBook.lastSummaryUpdateTime = now;
    const stats: CacheBookQueueStats = CacheBook.collectQueueStats();
    CacheBook.lastQueueStats = stats;
    CacheBook.setDownloadSummary(CacheBook.buildSummary(stats));
  }

  private static updateSummaryImmediate(): void {
    const stats: CacheBookQueueStats = CacheBook.collectQueueStats();
    CacheBook.lastQueueStats = stats;
    CacheBook.setDownloadSummary(CacheBook.buildSummary(stats));
  }

  /** 上游 suspend fun getOrCreate(bookUrl: String): CacheBookModel?（重载分名 getOrCreateByUrl） */
  static async getOrCreateByUrl(bookUrl: string): Promise<CacheBookModel | null> {
    const book: Book | null = await CacheBook.requireBookDao().getBook(bookUrl);
    if (book === null) {
      return null;
    }
    const source: BookSource | null = await CacheBook.requireBookSourceDao().getBookSource(book.origin);
    if (source === null) {
      return null;
    }
    return CacheBook.getOrCreate(source, book);
  }

  /** 上游 @Synchronized fun getOrCreate(bookSource: BookSource, book: Book): CacheBookModel */
  static getOrCreate(bookSource: BookSource, book: Book): CacheBookModel {
    const existing: CacheBookModel | undefined = CacheBook.cacheBookMap.get(book.bookUrl);
    if (existing !== undefined) {
      existing.bookSource = bookSource;
      existing.book = book;
      return existing;
    }
    const model: CacheBookModel = new CacheBookModel(bookSource, book, CacheBook.modelHost);
    CacheBook.cacheBookMap.set(book.bookUrl, model);
    CacheBook.updateSummary();
    return model;
  }

  private static updateBookSource(newBookSource: BookSource): void {
    const sourceUrl: string = newBookSource.bookSourceUrl;
    CacheBook.cacheBookMap.forEach((model: CacheBookModel): void => {
      if (model.bookSource.bookSourceUrl === sourceUrl && model.bookSource !== newBookSource) {
        model.bookSource = newBookSource;
      }
    });
  }

  /** 上游 suspend fun start(context, book, selectedIndices)（context 由装配注入；重载分名 startIndices） */
  static startIndices(book: Book, selectedIndices: number[]): void {
    CacheBook.startRequest(
      new CacheDownloadRequest(book.bookUrl, new ChapterSelectionIndices(new Set<number>(selectedIndices))),
      isLocal(book),
    );
  }

  /** 上游 suspend fun start(context, book, startIndex, endIndex)（context 由装配注入） */
  static start(book: Book, startIndex: number, endIndex: number): void {
    CacheBook.startRequest(
      new CacheDownloadRequest(book.bookUrl, new ChapterSelectionRange(startIndex, endIndex)),
      isLocal(book),
    );
  }

  /** 上游 fun start(context, request: CacheDownloadRequest, isLocal: Boolean = false) */
  static startRequest(request: CacheDownloadRequest, isLocalFlag: boolean = false): void {
    if (isLocalFlag) {
      return;
    }
    if (!selectionValid(request)) {
      return;
    }
    if (request.source !== CacheDownloadSource.ReadPreload) {
      CacheBook.isPausedValue = false;
    }
    CacheBook.startCacheBookService((intent: CacheBookServiceIntent): void => {
      intent.action = IntentAction.start;
      CacheBook.putRequestExtras(intent, request);
    });
  }

  /** 上游 suspend fun start(context, requests: List<CacheDownloadRequest>) */
  static async startRequests(requests: CacheDownloadRequest[]): Promise<void> {
    const validRequests: CacheDownloadRequest[] =
      requests.filter((item: CacheDownloadRequest): boolean => selectionValid(item));
    if (validRequests.length === 0) {
      return;
    }
    const urls: string[] = [];
    for (const request of validRequests) {
      if (urls.indexOf(request.bookUrl) < 0) {
        urls.push(request.bookUrl);
      }
    }
    const cacheable: CacheableBook[] = await CacheBook.requireBookDao().getCacheableBooks(urls);
    const localBookUrls: Set<string> = new Set<string>();
    for (const item of cacheable) {
      if (item.isLocal) {
        localBookUrls.add(item.bookUrl);
      }
    }
    const finalRequests: CacheDownloadRequest[] =
      validRequests.filter((item: CacheDownloadRequest): boolean => !localBookUrls.has(item.bookUrl));
    if (finalRequests.length === 0) {
      return;
    }
    let anyNotPreload: boolean = false;
    for (const request of validRequests) {
      if (request.source !== CacheDownloadSource.ReadPreload) {
        anyNotPreload = true;
        break;
      }
    }
    if (anyNotPreload) {
      CacheBook.isPausedValue = false;
    }
    for (const request of finalRequests) {
      CacheBook.startCacheBookService((intent: CacheBookServiceIntent): void => {
        intent.action = IntentAction.start;
        CacheBook.putRequestExtras(intent, request);
      });
    }
  }

  private static putRequestExtras(intent: CacheBookServiceIntent, request: CacheDownloadRequest): void {
    intent.putExtra('bookUrl', request.bookUrl);
    intent.putExtra('source', request.source);
    const selection: ChapterSelection = request.selection;
    if (selection instanceof ChapterSelectionRange) {
      const range: ChapterSelectionRange = selection as ChapterSelectionRange;
      intent.putExtra('start', range.start);
      intent.putExtra('end', range.end);
    } else if (selection instanceof ChapterSelectionIndices) {
      const indices: ChapterSelectionIndices = selection as ChapterSelectionIndices;
      intent.putExtra('indices', Array.from(indices.values));
    } else if (selection instanceof ChapterSelectionSingle) {
      const single: ChapterSelectionSingle = selection as ChapterSelectionSingle;
      intent.putExtra('start', single.index);
      intent.putExtra('end', single.index);
    }
  }

  private static startCacheBookService(configIntent: (intent: CacheBookServiceIntent) => void): boolean {
    const intent: CacheBookServiceIntent = new CacheBookServiceIntent();
    configIntent(intent);
    try {
      CacheBook.requireServiceContext().startForegroundService(intent);
      return true;
    } catch (error) {
      Logger.error('启动下载服务失败: ' + cacheBookErrorMessage(error as Error));
      return false;
    }
  }

  /** 上游 fun remove(context, bookUrl)（context 由装配注入；签名与 bridge/ui 既有调用点一致） */
  static remove(bookUrl: string): void {
    if (!CacheBookService.isRun) {
      CacheBook.removeBookFromService(bookUrl);
      return;
    }
    const started: boolean = CacheBook.startCacheBookService((intent: CacheBookServiceIntent): void => {
      intent.action = IntentAction.remove;
      intent.putExtra('bookUrl', bookUrl);
    });
    if (!started) {
      CacheBook.removeBookFromService(bookUrl);
    }
  }

  /** 上游 suspend fun removeAwait(context, bookUrl): Boolean */
  static async removeAwait(bookUrl: string): Promise<boolean> {
    if (!CacheBookService.isRun) {
      return CacheBook.removeBookFromService(bookUrl);
    }
    CacheBook.pendingRequestIdCounter++;
    const requestId: number = CacheBook.pendingRequestIdCounter;
    const removeRequest: CacheBookDeferred<boolean> = new CacheBookDeferred<boolean>();
    CacheBook.pendingRemoveRequests.set(requestId, removeRequest);
    const started: boolean = CacheBook.startCacheBookService((intent: CacheBookServiceIntent): void => {
      intent.action = IntentAction.remove;
      intent.putExtra('bookUrl', bookUrl);
      intent.putExtra('removeRequestId', requestId);
    });
    if (!started) {
      CacheBook.pendingRemoveRequests.delete(requestId);
      return CacheBook.removeBookFromService(bookUrl);
    }
    try {
      return await CacheBook.withTimeout<boolean>(removeRequest.await(), 30000);
    } catch (e) {
      CacheBook.pendingRemoveRequests.delete(requestId);
      return false;
    }
  }

  private static withTimeout<T>(promise: Promise<T>, timeoutMs: number): Promise<T> {
    return new Promise<T>((resolve: (value: T) => void, reject: (reason: Error) => void): void => {
      let settled: boolean = false;
      const timer = setTimeout((): void => {
        if (!settled) {
          settled = true;
          reject(new Error('TimeoutCancellationException'));
        }
      }, timeoutMs);
      promise.then((value: T): void => {
        if (!settled) {
          settled = true;
          clearTimeout(timer);
          resolve(value);
        }
      }, (error: Error): void => {
        if (!settled) {
          settled = true;
          clearTimeout(timer);
          reject(error);
        }
      });
    });
  }

  static completePendingRemoveRequest(requestId: number, removed: boolean): void {
    const deferred: CacheBookDeferred<boolean> | undefined = CacheBook.pendingRemoveRequests.get(requestId);
    if (deferred !== undefined) {
      CacheBook.pendingRemoveRequests.delete(requestId);
      deferred.complete(removed);
    }
  }

  static removeBookFromService(bookUrl: string): boolean {
    const model: CacheBookModel | undefined = CacheBook.cacheBookMap.get(bookUrl);
    CacheBook.cacheBookMap.delete(bookUrl);
    if (model !== undefined) {
      model.stop();
    }
    CacheBook.explicitFifo.remove(bookUrl);
    CacheBook.removePendingAdmission(bookUrl);
    CacheBook.stateStore.removeBook(bookUrl);
    CacheBook.updateSummary();
    CacheBook.emitQueueChanged(bookUrl);
    CacheBook.notifyStateChange();
    return model !== undefined;
  }

  static removeModelFromService(bookUrl: string, model: CacheBookModel): boolean {
    const existing: CacheBookModel | undefined = CacheBook.cacheBookMap.get(bookUrl);
    if (existing !== model) {
      return false;
    }
    CacheBook.cacheBookMap.delete(bookUrl);
    model.stop();
    CacheBook.explicitFifo.remove(bookUrl);
    CacheBook.stateStore.removeBook(bookUrl);
    CacheBook.updateSummary();
    CacheBook.emitQueueChanged(bookUrl);
    CacheBook.notifyStateChange();
    return true;
  }

  static removeChapter(bookUrl: string, chapterIndex: number): boolean {
    const model: CacheBookModel | undefined = CacheBook.cacheBookMap.get(bookUrl);
    return model !== undefined && model.removeDownload(chapterIndex);
  }

  /** 上游 fun stop(context)（context 由装配注入；旧调用点 CacheBook.stop() 同形） */
  static stop(): void {
    if (CacheBookService.isRun) {
      const started: boolean = CacheBook.startCacheBookService((intent: CacheBookServiceIntent): void => {
        intent.action = IntentAction.stop;
      });
      if (!started) {
        CacheBook.close(false);
      }
    }
  }

  /** 上游 fun pause(context) */
  static pause(): void {
    if (CacheBookService.isRun) {
      const started: boolean = CacheBook.startCacheBookService((intent: CacheBookServiceIntent): void => {
        intent.action = IntentAction.pause;
      });
      if (!started) {
        CacheBook.pauseAllFromService();
      }
    } else {
      CacheBook.pauseAllFromService();
    }
  }

  /** 上游 fun resume(context): Boolean */
  static resume(): boolean {
    if (!CacheBook.hasQueuedDownloads) {
      return false;
    }
    CacheBook.resumeFromService();
    const started: boolean = CacheBook.startCacheBookService((intent: CacheBookServiceIntent): void => {
      intent.action = IntentAction.resume;
    });
    if (!started) {
      CacheBook.isPausedValue = false;
    }
    return true;
  }

  static pauseAllFromService(): boolean {
    const hadTasks: boolean = CacheBook.hasQueuedDownloads;
    if (!hadTasks) {
      return false;
    }
    CacheBook.isPausedValue = true;
    CacheBook.cacheBookMap.forEach((model: CacheBookModel, bookUrl: string): void => {
      model.pause();
      CacheBook.emitQueueChanged(bookUrl);
    });
    CacheBook.updateSummary();
    CacheBook.notifyStateChange();
    return true;
  }

  static resumeFromService(): void {
    CacheBook.isPausedValue = false;
    CacheBook.cacheBookMap.forEach((model: CacheBookModel): void => {
      model.resume();
    });
    CacheBook.updateSummary();
    for (const bookUrl of Array.from(CacheBook.cacheBookMap.keys())) {
      CacheBook.emitQueueChanged(bookUrl);
    }
    CacheBook.notifyStateChange();
  }

  /** 清除全局暂停并唤醒调度，不调用各书 CacheBookModel.resume（保留单章暂停）。 */
  static clearGlobalPauseFromService(): void {
    CacheBook.isPausedValue = false;
    CacheBook.updateSummary();
    for (const bookUrl of Array.from(CacheBook.cacheBookMap.keys())) {
      CacheBook.emitQueueChanged(bookUrl);
    }
  }

  /** 上游 fun pauseBook(context, bookUrl): Boolean */
  static pauseBook(bookUrl: string): boolean {
    const model: CacheBookModel | undefined = CacheBook.cacheBookMap.get(bookUrl);
    const paused: boolean = model !== undefined && model.pause();
    if (paused) {
      CacheBook.updateSummary();
      CacheBook.emitQueueChanged(bookUrl);
      CacheBook.notifyStateChange();
    }
    return paused;
  }

  /** 上游 fun resumeBook(context, bookUrl): Boolean */
  static resumeBook(bookUrl: string): boolean {
    const model: CacheBookModel | undefined = CacheBook.cacheBookMap.get(bookUrl);
    if (model === undefined) {
      return false;
    }
    if (!model.isPaused() && model.pausedIndices().size === 0) {
      return false;
    }
    const hasActiveOther: boolean = CacheBook.hasActiveExplicitDownloadBesides(bookUrl);
    const resumed: boolean = model.resume();
    if (!resumed) {
      return false;
    }
    CacheBook.repositionExplicitBookOnResume(bookUrl, hasActiveOther);
    CacheBook.isPausedValue = false;
    CacheBook.updateSummary();
    CacheBook.emitQueueChanged(bookUrl);
    CacheBook.kickContinueDownload();
    return true;
  }

  static pauseChapter(bookUrl: string, chapterIndex: number): boolean {
    const model: CacheBookModel | undefined = CacheBook.cacheBookMap.get(bookUrl);
    const paused: boolean = model !== undefined && model.pauseDownload(chapterIndex);
    if (paused) {
      CacheBook.updateSummary();
      CacheBook.emitQueueChanged(bookUrl);
      CacheBook.notifyStateChange();
    }
    return paused;
  }

  /** 上游 fun resumeChapter(context, bookUrl, chapterIndex): Boolean */
  static resumeChapter(bookUrl: string, chapterIndex: number): boolean {
    const model: CacheBookModel | undefined = CacheBook.cacheBookMap.get(bookUrl);
    if (model === undefined) {
      return false;
    }
    if (!model.isPausedChapter(chapterIndex)) {
      return false;
    }
    const hasActiveOther: boolean = CacheBook.hasActiveExplicitDownloadBesides(bookUrl);
    const resumed: boolean = model.resumeDownload(chapterIndex);
    if (!resumed) {
      return false;
    }
    CacheBook.repositionExplicitBookOnResume(bookUrl, hasActiveOther);
    CacheBook.isPausedValue = false;
    CacheBook.updateSummary();
    CacheBook.emitQueueChanged(bookUrl);
    CacheBook.kickContinueDownload();
    return true;
  }

  private static hasActiveExplicitDownloadBesides(bookUrl: string): boolean {
    const others: string[] = CacheBook.explicitFifo.urlsBesides(bookUrl);
    for (const url of others) {
      const model: CacheBookModel | undefined = CacheBook.cacheBookMap.get(url);
      if (model !== undefined && model.hasInFlightDownloads()) {
        return true;
      }
    }
    return false;
  }

  private static repositionExplicitBookOnResume(bookUrl: string, hasActiveOther: boolean): void {
    if (!CacheBook.explicitFifo.contains(bookUrl)) {
      return;
    }
    if (hasActiveOther) {
      CacheBook.explicitFifo.moveToTail(bookUrl);
    } else {
      CacheBook.explicitFifo.moveToHead(bookUrl);
    }
  }

  private static kickContinueDownload(): void {
    const started: boolean = CacheBook.startCacheBookService((intent: CacheBookServiceIntent): void => {
      intent.action = IntentAction.continueDownload;
    });
    if (!started) {
      CacheBook.clearGlobalPauseFromService();
    }
  }

  /** 上游 fun close(clearFailureState: Boolean = false) */
  static close(clearFailureState: boolean = false): void {
    CacheBook.isPausedValue = false;
    CacheBook.cacheBookMap.forEach((model: CacheBookModel): void => {
      model.stop();
    });
    CacheBook.cacheBookMap.clear();
    CacheBook.explicitFifo.clear();
    CacheBook.clearSuccessCount();
    const pending: Array<CacheBookDeferred<boolean>> = Array.from(CacheBook.pendingRemoveRequests.values());
    for (const deferred of pending) {
      deferred.complete(false);
    }
    CacheBook.pendingRemoveRequests.clear();
    CacheBook.clearPendingAdmissions();
    if (clearFailureState) {
      CacheBook.stateStore.clear();
    } else {
      CacheBook.stateStore.clearRuntimeState();
    }
    CacheBook.updateSummaryImmediate();
    CacheBook.notifyStateChange();
  }

  /** 上游 fun shutdownPreservingPaused() */
  static shutdownPreservingPaused(): void {
    CacheBook.isPausedValue = false;
    const toRemove: string[] = [];
    CacheBook.cacheBookMap.forEach((model: CacheBookModel, bookUrl: string): void => {
      const keep: boolean = model.isPaused() || model.pausedIndices().size > 0;
      if (keep) {
        return;
      }
      toRemove.push(bookUrl);
      model.stop();
    });
    for (const bookUrl of toRemove) {
      CacheBook.cacheBookMap.delete(bookUrl);
      CacheBook.explicitFifo.remove(bookUrl);
    }
    CacheBook.clearSuccessCount();
    const pending: Array<CacheBookDeferred<boolean>> = Array.from(CacheBook.pendingRemoveRequests.values());
    for (const deferred of pending) {
      deferred.complete(false);
    }
    CacheBook.pendingRemoveRequests.clear();
    CacheBook.clearPendingAdmissions();
    CacheBook.stateStore.clearRuntimeState();
    CacheBook.updateSummaryImmediate();
    CacheBook.notifyStateChange();
  }

  static setWorkingState(value: boolean): void {
    CacheBook.coordinator.setWorkingState(value);
  }

  static async startProcessJob(context: CoroutineContextLike): Promise<void> {
    await CacheBook.coordinator.startProcessJob(context);
  }

  static get totalCount(): number {
    const stats: CacheBookQueueStats = CacheBook.collectQueueStats();
    return stats.waitingCount + stats.downloadingCount + CacheBook.successDownloadCount +
      CacheBook.stateStore.state.totalFailure;
  }

  static get completedCount(): number {
    return CacheBook.successDownloadCount + CacheBook.stateStore.state.totalFailure;
  }

  static get downloadSummary(): string {
    const stats: CacheBookQueueStats = CacheBook.collectQueueStats();
    return CacheBook.buildSummary(stats);
  }

  static get isRun(): boolean {
    if (CacheBook.isPausedValue) {
      return false;
    }
    if (CacheBook.lastQueueStats.waitingCount > 0 || CacheBook.lastQueueStats.downloadingCount > 0) {
      return true;
    }
    for (const model of CacheBook.cacheBookMap.values()) {
      if (model.hasRunnableDownloads() || model.isLoading() || model.isWaitingRetry()) {
        return true;
      }
    }
    return false;
  }

  static get hasQueuedDownloads(): boolean {
    for (const model of CacheBook.cacheBookMap.values()) {
      if (model.hasQueuedDownloads()) {
        return true;
      }
    }
    return CacheBook.pendingAdmissionValue.size > 0;
  }

  static get hasPausedDownloads(): boolean {
    if (CacheBook.isPausedValue && CacheBook.hasQueuedDownloads) {
      return true;
    }
    for (const model of CacheBook.cacheBookMap.values()) {
      if (model.isPaused() || model.pausedIndices().size > 0) {
        return true;
      }
    }
    return false;
  }

  static get isGloballyPaused(): boolean {
    return CacheBook.isPausedValue && CacheBook.hasQueuedDownloads;
  }

  private static buildSummary(stats: CacheBookQueueStats): string {
    const hasGlobalPause: boolean = CacheBook.isPausedValue && (stats.waitingCount > 0 || stats.downloadingCount > 0);
    const downloadingCount: number = hasGlobalPause ? 0 : stats.downloadingCount;
    const waitingCount: number = hasGlobalPause ? 0 : stats.waitingCount;
    let modelPausedCount: number = 0;
    for (const model of CacheBook.cacheBookMap.values()) {
      modelPausedCount += model.pausedCount();
    }
    let pausedCount: number = Math.max(CacheBook.stateStore.state.totalPaused, modelPausedCount);
    if (hasGlobalPause) {
      pausedCount += stats.waitingCount + stats.downloadingCount;
    }
    return '下载中:' + downloadingCount.toString() + ' | 等待:' + waitingCount.toString() +
      ' | 暂停:' + pausedCount.toString() + ' | 失败:' + CacheBook.stateStore.state.totalFailure.toString() +
      ' | 已缓存:' + CacheBook.uniqueCachedCount.toString();
  }

  static addPendingAdmissions(requests: CacheDownloadRequest[]): void {
    const counts: Map<string, number> = new Map<string, number>();
    for (const request of requests) {
      const count: number = pendingChapterCount(request);
      if (count <= 0) {
        continue;
      }
      const previous: number = counts.get(request.bookUrl) ?? 0;
      counts.set(request.bookUrl, previous + count);
    }
    if (counts.size === 0) {
      return;
    }
    const next: Map<string, number> = new Map<string, number>(CacheBook.pendingAdmissionValue);
    counts.forEach((count: number, bookUrl: string): void => {
      const previous: number = next.get(bookUrl) ?? 0;
      next.set(bookUrl, previous + count);
    });
    CacheBook.setPendingAdmission(next);
    CacheBook.updateSummary();
    for (const bookUrl of Array.from(counts.keys())) {
      CacheBook.emitQueueChanged(bookUrl);
    }
  }

  static removePendingAdmissionRequest(request: CacheDownloadRequest): void {
    const chapterCount: number = pendingChapterCount(request);
    if (chapterCount <= 0) {
      return;
    }
    const current: number = CacheBook.pendingAdmissionValue.get(request.bookUrl) ?? 0;
    const remaining: number = current - chapterCount;
    const next: Map<string, number> = new Map<string, number>(CacheBook.pendingAdmissionValue);
    if (remaining > 0) {
      next.set(request.bookUrl, remaining);
    } else {
      next.delete(request.bookUrl);
    }
    CacheBook.setPendingAdmission(next);
    CacheBook.updateSummary();
    CacheBook.emitQueueChanged(request.bookUrl);
  }

  static removePendingAdmission(bookUrl: string): void {
    if (!CacheBook.pendingAdmissionValue.has(bookUrl)) {
      return;
    }
    const next: Map<string, number> = new Map<string, number>(CacheBook.pendingAdmissionValue);
    next.delete(bookUrl);
    CacheBook.setPendingAdmission(next);
    CacheBook.updateSummary();
    CacheBook.emitQueueChanged(bookUrl);
  }

  private static clearPendingAdmissions(): void {
    if (CacheBook.pendingAdmissionValue.size === 0) {
      return;
    }
    const bookUrls: string[] = Array.from(CacheBook.pendingAdmissionValue.keys());
    CacheBook.setPendingAdmission(new Map<string, number>());
    CacheBook.updateSummary();
    for (const bookUrl of bookUrls) {
      CacheBook.emitQueueChanged(bookUrl);
    }
  }

  private static notifyTaskQueuesChanged(bookUrl: string): void {
    const model: CacheBookModel | undefined = CacheBook.cacheBookMap.get(bookUrl);
    if (model !== undefined) {
      CacheBook.stateStore.updateBookQueue(
        bookUrl,
        model.queueCounts().first,
        model.downloadingIndices(),
        model.pausedIndices(),
      );
      CacheBook.emitDownloadingIndices(bookUrl, model.downloadingIndices());
      CacheBook.emitDownloadError(bookUrl, CacheBook.errorIndices(bookUrl));
    }
    CacheBook.updateSummary();
    CacheBook.emitQueueChanged(bookUrl);
    CacheBook.notifyStateChange();
  }

  private static notifyTaskRemoved(bookUrl: string, clearState: boolean = false): void {
    CacheBook.cacheBookMap.delete(bookUrl);
    CacheBook.explicitFifo.remove(bookUrl);
    if (clearState) {
      CacheBook.stateStore.removeBook(bookUrl);
    }
    CacheBook.updateSummary();
    CacheBook.emitQueueChanged(bookUrl);
    CacheBook.notifyStateChange();
  }

  private static onExplicitBookQueued(bookUrl: string): void {
    CacheBook.ensureExplicitFifo(bookUrl);
  }

  /** 显式离线缓存尽早登记 FIFO（准入/setLoading 之前即可）。 */
  static ensureExplicitFifo(bookUrl: string): void {
    CacheBook.explicitFifo.ensure(bookUrl);
  }

  /** 显式离线缓存的书籍排队顺序（FIFO），供缓存管理列表稳定排序。 */
  static explicitDownloadOrder(): string[] {
    return CacheBook.explicitFifo.snapshot();
  }

  // ---- 旧波 3 兼容静态读面（只投影 canonical 状态；见文件头） ----

  static getState(bookUrl: string): CacheBookState | null {
    const current = CacheBook.stateStore.bookState(bookUrl);
    if (current === null) {
      return null;
    }
    const state: CacheBookState = new CacheBookState();
    state.bookUrl = current.bookUrl;
    state.waitingCount = current.waitingCount;
    state.runningIndices = Array.from(current.runningIndices);
    state.successCount = current.successCount;
    state.failedIndices = Array.from(current.failedIndices);
    state.failureMessage = current.failureMessage;
    return state;
  }

  static isDownloadRunning(): boolean {
    if (CacheBook.stateStore.state.isRunning) {
      return true;
    }
    return CacheBook.pendingAdmissionValue.size > 0 && !CacheBook.isPausedValue;
  }

  static startAll(entries: CacheQueueEntry[]): void {
    for (const entry of entries) {
      if (entry.endIndex < entry.startIndex) {
        continue;
      }
      CacheBook.startRequest(
        new CacheDownloadRequest(entry.book.bookUrl, new ChapterSelectionRange(entry.startIndex, entry.endIndex)),
        isLocal(entry.book),
      );
    }
  }
}
