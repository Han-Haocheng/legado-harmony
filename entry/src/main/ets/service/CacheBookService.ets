/**
 * 缓存书前台服务（逻辑面 1:1）。上游：app/src/main/java/io/legado/app/service/CacheBookService.kt（636 行）。
 * 上游 pin 2e2c63c3a7d2786719919fd0b11a197af9cf29bd（UPSTREAM_LOCK）。
 *
 * 对齐口径：类名 / 常量 / 公开方法名 / 字段 / 判定顺序 / Intent 重建 / 准入队列与 generation /
 * flush/admit/drain / 通知与诊断文案逐行对齐；允许的内部实现差异（平台替身，四档登记见
 * docs/known-deviations.md「其余逻辑根批 M-5b-1」）：
 *  - Android Service / NotificationCompat / PendingIntent / notificationManager / appCtx / Runtime
 *    → `CacheBookServiceHost`（通知字段快照、资源串、stopSelf/startForeground、运行时内存、日志）；
 *  - `appDb.bookChapterDao.getChapterCount/insert` 与 `Book.update()` → `CacheBookServiceDataPort`；
 *  - R.string/R.drawable → 资源名（宿主解析，值取自 products string.json）；IntentAction / NotificationId 直引常量；
 *  - `BaseService`（D-2 平台基类不移植）的 onCreate/onStartCommand/onDestroy 生命周期行以
 *    baseOnCreate/baseOnStartCommand/baseOnDestroy 等价保留；`execute(...).onFinally {}` →
 *    `setTimeout(0)` 启动的协程 + then 收尾（与 BaseService 替身的调度步对齐）；
 *  - kotlinx.coroutines：`lifecycleScope.launch`/`serviceCommandScope.launch` → 立即起跑的 async 函数 +
 *    作用域 active 标志；`Mutex` → CacheBookMutex；`delay` → cacheBookDelay；
 *    `CompletableDeferred<Unit>` 的 idle 等待者 → resolve 回调表；`ExecutorCoroutineDispatcher` →
 *    CacheBookExecutorDispatcher（CacheBook.startProcessJob 的 context 标记对象，线程池本身不模拟）；
 *  - `CacheBook.cacheBookMap` / 集合迭代顺序：ArkTS Map/数组保持插入序（golden 侧 ConcurrentHashMap/hashMapOf
 *    已按平台替身替换为 LinkedHashMap/linkedMapOf/linkedSetOf，与单线程事件循环下的 ArkTS 顺序一致）。
 *  - 协程取消（isActive）只以 lifecycleActive/serviceScopeActive 布尔近似（失效范围见 known-deviations）。
 */
import { AppConst } from '../constant/AppConst';
import { IntentAction } from '../constant/IntentAction';
import { NotificationId } from '../constant/NotificationId';
import { Book } from '../data/entities/Book';
import { BookChapter } from '../data/entities/BookChapter';
import type { DownloadCacheSettingsGateway } from '../domain/gateway/DownloadCacheSettingsGateway';
import {
  CacheBook,
  CacheBookMutex,
  cacheBookDelay,
  cacheBookErrorMessage,
} from '../model/CacheBook';
import { CacheDownloadAdmissionQueue } from '../model/cache/CacheDownloadAdmissionQueue';
import {
  CacheDownloadRequest,
  CacheDownloadSource,
  ChapterSelectionIndices,
  ChapterSelectionRange,
} from '../model/cache/CacheDownloadModels';
import type { CoroutineContextLike } from '../model/cache/CacheDownloadRepository';
import { WebBook } from '../model/webBook/WebBook';
import type { CacheBookModel } from '../model/CacheBookModel';

/** 上游 android.app.Service.START_NOT_STICKY / START_REDELIVER_INTENT */
const START_NOT_STICKY: number = 2;
const START_REDELIVER_INTENT: number = 3;
/** 上游 NotificationCompat.VISIBILITY_PUBLIC */
const VISIBILITY_PUBLIC: number = 1;

/** 上游 android.content.Intent：action + String/Int/Long/IntArray extras */
export class CacheBookServiceIntent {
  action: string = '';
  private readonly extras: Map<string, Object> = new Map<string, Object>();

  constructor(action: string = '') {
    this.action = action;
  }

  putExtra(key: string, value: string | number | number[]): CacheBookServiceIntent {
    this.extras.set(key, value as Object);
    return this;
  }

  getStringExtra(key: string): string | null {
    if (!this.extras.has(key)) {
      return null;
    }
    const value: Object = this.extras.get(key) as Object;
    return typeof value === 'string' ? value as string : null;
  }

  getIntExtra(key: string, defaultValue: number): number {
    if (!this.extras.has(key)) {
      return defaultValue;
    }
    const value: Object = this.extras.get(key) as Object;
    return typeof value === 'number' ? value as number : defaultValue;
  }

  getLongExtra(key: string, defaultValue: number): number {
    return this.getIntExtra(key, defaultValue);
  }

  getIntArrayExtra(key: string): number[] | null {
    if (!this.extras.has(key)) {
      return null;
    }
    const value: Object = this.extras.get(key) as Object;
    return Array.isArray(value) ? value as number[] : null;
  }
}

/** 上游 android.content.Context（startForegroundService 投递面，由宿主实现） */
export interface CacheBookServiceContext {
  startForegroundService(intent: CacheBookServiceIntent): void;
}

/** PendingIntent 的等价物（activityPendingIntent / servicePendingIntent 的返回） */
export class CacheBookPendingIntent {
  readonly kind: string;
  readonly code: string;

  constructor(kind: string, code: string) {
    this.kind = kind;
    this.code = code;
  }

  toString(): string {
    return this.kind + ':' + this.code;
  }
}

/** NotificationCompat.Builder 的等价物（宿主提供实现；字段语义与 Android Builder 同名） */
export interface CacheBookNotificationBuilder {
  setSmallIcon(icon: string): CacheBookNotificationBuilder;
  setOngoing(ongoing: boolean): CacheBookNotificationBuilder;
  setOnlyAlertOnce(onlyAlertOnce: boolean): CacheBookNotificationBuilder;
  setContentTitle(title: string): CacheBookNotificationBuilder;
  setContentText(text: string): CacheBookNotificationBuilder;
  setContentIntent(intent: CacheBookPendingIntent): CacheBookNotificationBuilder;
  addAction(icon: string, title: string, intent: CacheBookPendingIntent): CacheBookNotificationBuilder;
  setVisibility(visibility: number): CacheBookNotificationBuilder;
  setProgress(max: number, progress: number, indeterminate: boolean): CacheBookNotificationBuilder;
  build(): CacheBookNotificationSpec;
}

/** NotificationCompat.Builder.build() 的快照 */
export class CacheBookNotificationSpec {
  channelId: string = '';
  smallIcon: string = '';
  contentTitle: string = '';
  contentText: string = '';
  progressMax: number = 0;
  progress: number = 0;
  indeterminate: boolean = false;
  ongoing: boolean = false;
  onlyAlertOnce: boolean = false;
  visibility: number = 0;
  actions: string[] = [];
  contentIntent: string = '';
}

/** 上游 java.lang.Runtime 内存读数（诊断日志的 heap 段；只作平台信息，不进 golden 断言） */
export class CacheBookRuntimeMemory {
  readonly usedMb: number;
  readonly totalMb: number;
  readonly maxMb: number;

  constructor(usedMb: number, totalMb: number, maxMb: number) {
    this.usedMb = usedMb;
    this.totalMb = totalMb;
    this.maxMb = maxMb;
  }
}

/** 服务宿主端口（通知 / 资源串 / 前台 / 内存 / 日志） */
export interface CacheBookServiceHost {
  newNotificationBuilder(channelId: string): CacheBookNotificationBuilder;
  getString(resName: string): string;
  notify(id: number, notification: CacheBookNotificationSpec): void;
  startForeground(id: number, notification: CacheBookNotificationSpec): void;
  stopForeground(flag: number): void;
  stopSelf(): void;
  activityPendingIntent(code: string): CacheBookPendingIntent;
  servicePendingIntent(action: string): CacheBookPendingIntent;
  runtimeMemory(): CacheBookRuntimeMemory;
  /** 上游 LogUtils.e("CacheBook", message)（CacheBook 协调器的启动服务失败日志） */
  logError(message: string): void;
  /** 上游 AppLog.put(message, throwable, toast) */
  appLog(message: string): void;
  /** 上游 LogUtils.d("CacheBookDiagnostics") { message } */
  logDiagnostics(message: string): void;
}

/** appDb 章节/书籍读写面（上游 appDb.bookChapterDao / Book.update()） */
export interface CacheBookServiceDataPort {
  chapterCount(bookUrl: string): Promise<number>;
  insertChapters(chapters: BookChapter[]): Promise<void>;
  updateBook(book: Book): Promise<void>;
}

/** 上游 kotlinx.coroutines.ExecutorCoroutineDispatcher 的等价物：CacheBook.startProcessJob 的 context 标记 */
export class CacheBookExecutorDispatcher implements CoroutineContextLike {
  readonly name: string;
  readonly poolSize: number;
  closed: boolean = false;

  constructor(name: string, poolSize: number) {
    this.name = name;
    this.poolSize = poolSize;
  }

  close(): void {
    this.closed = true;
  }
}

/** 上游 CacheBookService$downloadJob 的句柄（Job 的等价物：active 标记） */
class CacheBookJobToken {
  active: boolean = true;
}

/** 上游 private data class AdmissionRequest(request, fromAdmissionQueue, generation) */
class AdmissionRequest {
  readonly request: CacheDownloadRequest;
  readonly fromAdmissionQueue: boolean;
  readonly generation: number;

  constructor(request: CacheDownloadRequest, fromAdmissionQueue: boolean, generation: number) {
    this.request = request;
    this.fromAdmissionQueue = fromAdmissionQueue;
    this.generation = generation;
  }
}

export class CacheBookService {
  /** 上游 companion: private const val MB = 1024L * 1024L */
  private static readonly MB: number = 1048576;
  private static readonly DIAGNOSTICS_LOG_INTERVAL_MILLIS: number = 5000;
  private static readonly MAX_IDLE_SPIN_MS: number = 60000;

  /** 上游 companion: @Volatile var isRun = false（private set；本端由服务自身维护） */
  static isRun: boolean = false;

  private readonly gateway: DownloadCacheSettingsGateway;
  private readonly host: CacheBookServiceHost;
  private readonly data: CacheBookServiceDataPort;
  private readonly threadCount: number;
  private readonly maxActiveBookCount: number = 1;
  private readonly admissionQueue: CacheDownloadAdmissionQueue;
  private readonly admittingBookUrls: Set<string> = new Set<string>();
  private readonly admissionGenerations: Map<string, number> = new Map<string, number>();
  private readonly admissionBuffers: Map<string, AdmissionRequest[]> = new Map<string, AdmissionRequest[]>();
  private readonly admissionIdleWaiters: Map<string, Array<() => void>> =
    new Map<string, Array<() => void>>();
  private cachePool: CacheBookExecutorDispatcher | null = null;
  private serviceScopeActive: boolean = true;
  private serviceCommandMutex: CacheBookMutex = new CacheBookMutex();
  private serviceCommandTail: Promise<void> = Promise.resolve();
  private downloadJob: CacheBookJobToken | null = null;
  private notificationContent: string;
  private readonly bookLocks: Map<string, CacheBookMutex> = new Map<string, CacheBookMutex>();
  private lastDiagnosticsLogTime: number = 0;
  private notificationBuilder: CacheBookNotificationBuilder | null = null;
  private lastNotificationTime: number = 0;
  private isForeground: boolean = false;
  private lifecycleActive: boolean = true;

  constructor(gateway: DownloadCacheSettingsGateway, host: CacheBookServiceHost,
    data: CacheBookServiceDataPort) {
    this.gateway = gateway;
    this.host = host;
    this.data = data;
    const configured: number = gateway.currentSettings.cacheBookThreadCount;
    this.threadCount = configured < 1 ? 1 : (configured > CacheBook.maxDownloadConcurrency
      ? CacheBook.maxDownloadConcurrency : configured);
    this.admissionQueue = new CacheDownloadAdmissionQueue(this.maxActiveBookCount);
    this.notificationContent = host.getString('service_starting');
  }

  private getNotificationBuilder(): CacheBookNotificationBuilder {
    if (this.notificationBuilder === null) {
      const builder: CacheBookNotificationBuilder =
        this.host.newNotificationBuilder(AppConst.channelIdDownload);
      builder.setSmallIcon('ic_download')
        .setOngoing(true)
        .setOnlyAlertOnce(true)
        .setContentTitle(this.host.getString('offline_cache'))
        .setContentIntent(this.host.activityPendingIntent('cacheActivity'));
      builder.addAction('ic_stop_black_24dp', this.host.getString('cancel'),
        this.host.servicePendingIntent(IntentAction.stop));
      builder.setVisibility(VISIBILITY_PUBLIC);
      this.notificationBuilder = builder;
    }
    return this.notificationBuilder;
  }

  /** 上游 base/BaseService.kt onCreate：startForegroundNotification + isForeground = true */
  private baseOnCreate(): void {
    this.startForegroundNotification();
    this.isForeground = true;
  }

  private baseOnStartCommand(_intent: CacheBookServiceIntent | null, _flags: number,
    _startId: number): void {
    if (!this.isForeground) {
      this.startForegroundNotification();
      this.isForeground = true;
    }
  }

  private baseOnDestroy(): void {
    this.isForeground = false;
    this.lifecycleActive = false;
  }

  onCreate(): void {
    this.baseOnCreate();
    if (this.cachePool !== null) {
      this.cachePool.close();
    }
    this.cachePool = new CacheBookExecutorDispatcher('CacheBookExecutor',
      Math.min(this.threadCount, AppConst.MAX_THREAD));
    CacheBookService.isRun = true;
    void this.runTicker();
  }

  private async runTicker(): Promise<void> {
    while (this.lifecycleActive) {
      await cacheBookDelay(1000);
      if (!this.lifecycleActive) {
        break;
      }
      this.drainPendingDownloadRequests();
      this.logDownloadDiagnostics();
      this.notificationContent = CacheBook.downloadSummary;
      this.upCacheBookNotification(false);
    }
  }

  onStartCommand(intent: CacheBookServiceIntent | null, flags: number, startId: number): number {
    let startResult: number = START_REDELIVER_INTENT;
    if (intent !== null) {
      const action: string = intent.action;
      if (action === IntentAction.start) {
        const request: CacheDownloadRequest | null = this.reconstructRequestFromIntent(intent);
        if (request === null) {
          this.stopIfIdle();
        } else {
          this.addDownloadRequest(request);
        }
      } else if (action === IntentAction.remove) {
        const bookUrl: string | null = intent.getStringExtra('bookUrl');
        const removeRequestId: number = intent.getLongExtra('removeRequestId', -1);
        if (bookUrl !== null) {
          this.handleRemoveAction(bookUrl, removeRequestId);
        }
      } else if (action === IntentAction.stop) {
        startResult = START_NOT_STICKY;
        this.host.stopSelf();
      } else if (action === IntentAction.pause) {
        this.launchServiceCommand(async (): Promise<void> => {
          await this.flushPendingAdmissionsIntoModels();
          CacheBook.pauseAllFromService();
          this.notificationContent = CacheBook.downloadSummary;
          this.upCacheBookNotification(true);
        });
      } else if (action === IntentAction.resume) {
        this.launchServiceCommand(async (): Promise<void> => {
          CacheBook.resumeFromService();
          this.ensureDownloadJob();
          this.notificationContent = CacheBook.downloadSummary;
          this.upCacheBookNotification(true);
        });
      } else if (action === IntentAction.continueDownload) {
        this.launchServiceCommand(async (): Promise<void> => {
          CacheBook.clearGlobalPauseFromService();
          this.ensureDownloadJob();
          this.notificationContent = CacheBook.downloadSummary;
          this.upCacheBookNotification(true);
        });
      }
    }
    this.baseOnStartCommand(intent, flags, startId);
    return startResult;
  }

  onDestroy(): void {
    CacheBookService.isRun = false;
    if (this.cachePool !== null) {
      this.cachePool.close();
    }
    this.admissionQueue.clear();
    this.admissionBuffers.clear();
    this.admittingBookUrls.clear();
    const waiters: Array<() => void> = [];
    this.admissionIdleWaiters.forEach((list: Array<() => void>): void => {
      for (const waiter of list) {
        waiters.push(waiter);
      }
    });
    this.admissionIdleWaiters.clear();
    for (const waiter of waiters) {
      waiter();
    }
    CacheBook.shutdownPreservingPaused();
    this.baseOnDestroy();
    this.serviceScopeActive = false;
  }

  private reconstructRequestFromIntent(intent: CacheBookServiceIntent): CacheDownloadRequest | null {
    const bookUrl: string | null = intent.getStringExtra('bookUrl');
    if (bookUrl === null) {
      return null;
    }
    const sourceName: string | null = intent.getStringExtra('source');
    let source: CacheDownloadSource = CacheDownloadSource.Manual;
    if (sourceName !== null) {
      if (sourceName === 'Batch') {
        source = CacheDownloadSource.Batch;
      } else if (sourceName === 'ReadPreload') {
        source = CacheDownloadSource.ReadPreload;
      } else if (sourceName === 'Manual') {
        source = CacheDownloadSource.Manual;
      }
    }
    const indices: number[] | null = intent.getIntArrayExtra('indices');
    if (indices !== null && indices.length > 0) {
      return new CacheDownloadRequest(bookUrl, new ChapterSelectionIndices(new Set<number>(indices)), source);
    }
    const start: number = intent.getIntExtra('start', 0);
    const end: number = intent.getIntExtra('end', 0);
    if (end < start) {
      return null;
    }
    return new CacheDownloadRequest(bookUrl, new ChapterSelectionRange(start, end), source);
  }

  /** 将准入队列与 admission 缓冲中的请求全部写入 CacheBookModel，并清除 pending 计数。 */
  private async flushPendingAdmissionsIntoModels(): Promise<void> {
    const bufferedRequests: CacheDownloadRequest[] = [];
    for (const bookUrl of Array.from(this.admissionGenerations.keys())) {
      const current: number = this.admissionGenerations.get(bookUrl) ?? 0;
      this.admissionGenerations.set(bookUrl, current + 1);
    }
    this.admissionBuffers.forEach((buffer: AdmissionRequest[]): void => {
      while (buffer.length > 0) {
        const admission: AdmissionRequest = buffer.shift() as AdmissionRequest;
        bufferedRequests.push(admission.request);
      }
    });
    this.admissionBuffers.clear();
    this.admittingBookUrls.clear();
    const waiters: Array<() => void> = [];
    this.admissionIdleWaiters.forEach((list: Array<() => void>): void => {
      for (const waiter of list) {
        waiters.push(waiter);
      }
    });
    this.admissionIdleWaiters.clear();
    for (const waiter of waiters) {
      waiter();
    }
    const queuedRequests: CacheDownloadRequest[] = this.admissionQueue.drainAll();
    for (const request of bufferedRequests.concat(queuedRequests)) {
      const cacheBook = await CacheBook.getOrCreateByUrl(request.bookUrl);
      if (cacheBook === null) {
        continue;
      }
      cacheBook.addRequest(request);
      CacheBook.removePendingAdmissionRequest(request);
    }
  }

  private addDownloadRequest(request: CacheDownloadRequest): void {
    this.addDownloadRequestsToQueue([request]);
  }

  private addDownloadRequestsToQueue(requests: CacheDownloadRequest[]): void {
    if (requests.length === 0) {
      return;
    }
    for (const request of requests) {
      this.submitDownloadRequest(request, false);
    }
    this.ensureDownloadJob();
  }

  private submitDownloadRequest(request: CacheDownloadRequest, fromAdmissionQueue: boolean): void {
    let shouldStart: boolean = false;
    const generation: number = this.admissionGenerations.get(request.bookUrl) ?? 0;
    let buffer: AdmissionRequest[] | undefined = this.admissionBuffers.get(request.bookUrl);
    if (buffer === undefined) {
      buffer = [];
      this.admissionBuffers.set(request.bookUrl, buffer);
    }
    buffer.push(new AdmissionRequest(request, fromAdmissionQueue, generation));
    if (!this.admittingBookUrls.has(request.bookUrl)) {
      this.admittingBookUrls.add(request.bookUrl);
      shouldStart = true;
    }
    if (shouldStart) {
      this.startAdmissionJob(request.bookUrl);
    }
  }

  private startAdmissionJob(bookUrl: string): void {
    setTimeout((): void => {
      this.runAdmissionJob(bookUrl);
    }, 0);
  }

  private runAdmissionJob(bookUrl: string): void {
    const loop = async (): Promise<void> => {
      while (this.lifecycleActive) {
        const admission: AdmissionRequest | null = this.nextAdmissionRequest(bookUrl);
        if (admission === null) {
          return;
        }
        await this.processAdmissionRequest(admission);
      }
    };
    void loop().then((): void => {
      this.afterAdmissionJob(bookUrl);
    }, (error: Error): void => {
      this.host.logError(cacheBookErrorMessage(error));
      this.afterAdmissionJob(bookUrl);
    });
  }

  private afterAdmissionJob(bookUrl: string): void {
    this.finishAdmissionJob(bookUrl);
    this.drainPendingDownloadRequests();
    this.ensureDownloadJob();
  }

  private nextAdmissionRequest(bookUrl: string): AdmissionRequest | null {
    const buffer: AdmissionRequest[] | undefined = this.admissionBuffers.get(bookUrl);
    if (buffer === undefined || buffer.length === 0) {
      return null;
    }
    return buffer.shift() as AdmissionRequest;
  }

  private isAdmissionCurrent(admission: AdmissionRequest): boolean {
    return (this.admissionGenerations.get(admission.request.bookUrl) ?? 0) === admission.generation;
  }

  private async processAdmissionRequest(admission: AdmissionRequest): Promise<void> {
    const request: CacheDownloadRequest = admission.request;
    if (!this.isAdmissionCurrent(admission)) {
      return;
    }
    const cacheBook = await CacheBook.getOrCreateByUrl(request.bookUrl);
    if (cacheBook === null) {
      this.markBookAdmissionFailed(request.bookUrl, this.host.getString('error_no_source'));
      return;
    }
    if (!this.isAdmissionCurrent(admission)) {
      CacheBook.removeModelFromService(request.bookUrl, cacheBook);
      return;
    }
    if (request.source !== CacheDownloadSource.ReadPreload) {
      CacheBook.ensureExplicitFifo(request.bookUrl);
    }
    const book: Book = cacheBook.book;
    const chapterCount: number = await this.data.chapterCount(request.bookUrl);
    if (chapterCount === 0) {
      cacheBook.setLoading();
      let bookMutex: CacheBookMutex | undefined = this.bookLocks.get(request.bookUrl);
      if (bookMutex === undefined) {
        bookMutex = new CacheBookMutex();
        this.bookLocks.set(request.bookUrl, bookMutex);
      }
      const abort: boolean = await bookMutex.withLock(async (): Promise<boolean> => {
        const name: string = book.name;
        if (!this.isAdmissionCurrent(admission)) {
          CacheBook.removeModelFromService(request.bookUrl, cacheBook);
          return true;
        }
        if (book.tocUrl.length === 0) {
          try {
            await WebBook.getBookInfoAwait(cacheBook.bookSource, book);
          } catch (error) {
            this.markBookAdmissionFailed(request.bookUrl,
              this.host.getString('error_get_book_info'), cacheBook);
            this.host.appLog('《' + name + '》目录为空且加载详情页失败\n' +
              cacheBookErrorMessage(error as Error));
            return true;
          }
        }
        if (!this.isAdmissionCurrent(admission)) {
          CacheBook.removeModelFromService(request.bookUrl, cacheBook);
          return true;
        }
        let toc: BookChapter[] | null = null;
        try {
          toc = await WebBook.getChapterListAwait(cacheBook.bookSource, book);
        } catch (error) {
          if (book.totalChapterNum > 0) {
            book.totalChapterNum = 0;
            await this.data.updateBook(book);
          }
          this.markBookAdmissionFailed(request.bookUrl,
            this.host.getString('error_get_chapter_list'), cacheBook);
          this.host.appLog('《' + name + '》目录为空且加载目录失败\n' +
            cacheBookErrorMessage(error as Error));
          return true;
        }
        if (toc !== null) {
          await this.data.insertChapters(toc);
        }
        await this.data.updateBook(book);
        return false;
      });
      if (abort) {
        return;
      }
    }
    if (!this.isAdmissionCurrent(admission)) {
      CacheBook.removeModelFromService(request.bookUrl, cacheBook);
      return;
    }
    cacheBook.addRequest(request);
    if (admission.fromAdmissionQueue) {
      CacheBook.removePendingAdmissionRequest(request);
    }
    this.notificationContent = CacheBook.downloadSummary;
  }

  private admittedBookUrls(): Set<string> {
    const urls: Set<string> = new Set<string>();
    CacheBook.cacheBookMap.forEach((model, bookUrl: string): void => {
      if (model.isLoading() || model.isWaitingRetry() || model.hasRunnableDownloads()) {
        urls.add(bookUrl);
      }
    });
    for (const bookUrl of this.admittingBookUrls) {
      urls.add(bookUrl);
    }
    return urls;
  }

  private hasPendingDownloadRequests(): boolean {
    return !this.admissionQueue.isEmpty();
  }

  private hasAdmittingRequests(): boolean {
    return this.admittingBookUrls.size > 0;
  }

  private removeQueuedBook(bookUrl: string): boolean {
    return this.admissionQueue.removeBook(bookUrl);
  }

  private cancelAdmission(bookUrl: string): boolean {
    const current: number = this.admissionGenerations.get(bookUrl) ?? 0;
    this.admissionGenerations.set(bookUrl, current + 1);
    const buffer: AdmissionRequest[] | undefined = this.admissionBuffers.get(bookUrl);
    const removedBuffered: boolean = buffer !== undefined && buffer.length > 0;
    this.admissionBuffers.delete(bookUrl);
    return removedBuffered || this.admittingBookUrls.has(bookUrl);
  }

  private registerAdmissionIdleWaiter(bookUrl: string): Promise<void> | null {
    if (!this.admittingBookUrls.has(bookUrl)) {
      return null;
    }
    let list: Array<() => void> | undefined = this.admissionIdleWaiters.get(bookUrl);
    if (list === undefined) {
      list = [];
      this.admissionIdleWaiters.set(bookUrl, list);
    }
    return new Promise<void>((resolve: () => void): void => {
      (list as Array<() => void>).push(resolve);
    });
  }

  private handleRemoveAction(bookUrl: string, removeRequestId: number): void {
    const removedQueued: boolean = this.removeQueuedBook(bookUrl);
    const removedAdmission: boolean = this.cancelAdmission(bookUrl);
    const removedActive: boolean = CacheBook.removeBookFromService(bookUrl);
    const removed: boolean = removedQueued || removedAdmission || removedActive;
    const finish = (value: boolean): void => {
      if (removeRequestId >= 0) {
        CacheBook.completePendingRemoveRequest(removeRequestId, value);
      }
      this.stopIfIdle();
    };
    const waiter: Promise<void> | null = this.registerAdmissionIdleWaiter(bookUrl);
    if (waiter === null) {
      finish(removed);
    } else {
      void waiter.then((): void => {
        finish(removed);
      });
    }
  }

  private markBookAdmissionFailed(bookUrl: string, message: string,
    model: CacheBookModel | null = null): void {
    this.removeQueuedBook(bookUrl);
    if (model !== null) {
      CacheBook.removeModelFromService(bookUrl, model);
    }
    CacheBook.markBookFailed(bookUrl, message);
  }

  private finishAdmissionJob(bookUrl: string): void {
    const buffer: AdmissionRequest[] | undefined = this.admissionBuffers.get(bookUrl);
    if (buffer !== undefined && buffer.length > 0) {
      this.startAdmissionJob(bookUrl);
      return;
    }
    this.admissionBuffers.delete(bookUrl);
    this.admittingBookUrls.delete(bookUrl);
    const recheck: AdmissionRequest[] | undefined = this.admissionBuffers.get(bookUrl);
    if (recheck !== undefined && recheck.length > 0) {
      this.admittingBookUrls.add(bookUrl);
      this.startAdmissionJob(bookUrl);
      return;
    }
    const waiters: Array<() => void> = this.admissionIdleWaiters.get(bookUrl) ?? [];
    this.admissionIdleWaiters.delete(bookUrl);
    for (const waiter of waiters) {
      waiter();
    }
  }

  private drainPendingDownloadRequests(): void {
    while (true) {
      const request: CacheDownloadRequest | null = this.admissionQueue.pollReady(this.admittedBookUrls());
      if (request === null) {
        return;
      }
      this.submitDownloadRequest(request, true);
    }
  }

  private ensureDownloadJob(): void {
    if (this.downloadJob !== null && this.downloadJob.active) {
      return;
    }
    const token: CacheBookJobToken = new CacheBookJobToken();
    this.downloadJob = token;
    void this.runDownloadLoop(token);
  }

  private async runDownloadLoop(token: CacheBookJobToken): Promise<void> {
    try {
      let idleSince: number = -1;
      while (this.lifecycleActive) {
        this.drainPendingDownloadRequests();
        if (CacheBook.isGloballyPaused) {
          break;
        }
        if (CacheBook.isRun) {
          idleSince = -1;
          await CacheBook.startProcessJob(this.cachePool as CacheBookExecutorDispatcher);
          continue;
        }
        if (!this.hasPendingDownloadRequests() && !this.hasAdmittingRequests()) {
          break;
        }
        const now: number = Date.now();
        if (idleSince < 0) {
          idleSince = now;
        }
        if (now - idleSince > CacheBookService.MAX_IDLE_SPIN_MS) {
          break;
        }
        await cacheBookDelay(200);
      }
    } finally {
      token.active = false;
      if (this.downloadJob === token) {
        this.downloadJob = null;
      }
      this.stopIfIdle();
    }
  }

  private stopIfIdle(): void {
    if (!CacheBook.isRun && !this.hasPendingDownloadRequests() && !this.hasAdmittingRequests()) {
      this.host.stopSelf();
    }
  }

  private upCacheBookNotification(force: boolean = false): void {
    const now: number = Date.now();
    if (!force && now - this.lastNotificationTime < 500) {
      return;
    }
    this.lastNotificationTime = now;
    const total: number = CacheBook.totalCount;
    const progress: number = CacheBook.completedCount;
    const pendingBookCount: number = this.admissionQueue.size;
    const summary: string = pendingBookCount > 0
      ? CacheBook.downloadSummary + ' | 待入队:' + pendingBookCount.toString()
      : CacheBook.downloadSummary;
    const builder: CacheBookNotificationBuilder = this.getNotificationBuilder();
    builder.setContentText(summary);
    if (total > 0) {
      builder.setProgress(total, progress, false);
    } else {
      builder.setProgress(0, 0, true);
    }
    this.host.notify(NotificationId.CacheBookService, builder.build());
  }

  private logDownloadDiagnostics(): void {
    const now: number = Date.now();
    if (now - this.lastDiagnosticsLogTime < CacheBookService.DIAGNOSTICS_LOG_INTERVAL_MILLIS) {
      return;
    }
    this.lastDiagnosticsLogTime = now;
    const pendingBookCount: number = this.admissionQueue.size;
    if (!CacheBook.isRun && pendingBookCount === 0 && !this.hasAdmittingRequests()) {
      return;
    }
    const diagnostics = CacheBook.diagnostics();
    const memory: CacheBookRuntimeMemory = this.host.runtimeMemory();
    this.host.logDiagnostics(
      'activeBooks=' + diagnostics.activeBookCount.toString() +
      ', admittingBooks=' + this.admittingBookCount().toString() +
      ', pendingBooks=' + pendingBookCount.toString() +
      ', waitingChapters=' + diagnostics.waitingChapterCount.toString() +
      ', runningChapters=' + diagnostics.runningChapterCount.toString() +
      ', chapterTasks=' + diagnostics.trackedChapterTaskCount.toString() +
      ', loadingBooks=' + diagnostics.loadingBookCount.toString() +
      ', retryingBooks=' + diagnostics.retryingBookCount.toString() +
      ', configuredThreads=' + this.threadCount.toString() +
      ', heap=' + memory.usedMb.toString() + 'MB/' + memory.totalMb.toString() +
      'MB max=' + memory.maxMb.toString() + 'MB');
  }

  private admittingBookCount(): number {
    return this.admittingBookUrls.size;
  }

  /** 上游 lifecycleScope.launch { ... } 的等价承接（立即起跑，不阻塞调用方） */
  private launchServiceCommand(block: () => Promise<void>): void {
    const previous: Promise<void> = this.serviceCommandTail;
    let release: () => void = (): void => {};
    this.serviceCommandTail = new Promise<void>((resolve: (value: void) => void): void => {
      release = (): void => {
        resolve();
      };
    });
    const run = async (): Promise<void> => {
      await previous;
      try {
        if (this.serviceScopeActive) {
          await block();
        }
      } finally {
        release();
      }
    };
    void run();
  }

  /** 更新通知（上游 override fun startForegroundNotification()） */
  startForegroundNotification(): void {
    const builder: CacheBookNotificationBuilder = this.getNotificationBuilder();
    builder.setContentText(this.notificationContent);
    const notification: CacheBookNotificationSpec = builder.build();
    this.host.startForeground(NotificationId.CacheBookService, notification);
  }
}

