import { Book } from '../data/entities/Book';
import { BookChapter } from '../data/entities/BookChapter';
import { BookSource } from '../data/entities/BookSource';
import { BookChapterDao } from '../data/dao/BookChapterDao';
import { BookSourceDao } from '../data/dao/BookSourceDao';
import { WebBook } from './webBook/WebBook';
import { Logger } from '../utils/AppLog';

/**
 * 上游 model/CacheBook.kt（855 行）的波 3 等价承载（issue #140 波 3，薄适配）。
 *
 * 范围（可证）：内存态（pendingAdmission / downloadState / downloadFailureMessages / summary）、
 * 书籍级 FIFO 准入（同时只准一本书）、单书内并发章节下载、正文落盘（.nb 布局与
 * BookCacheMaintenanceRepository.chapterContentFile 同源）、remove/stop/isPaused、
 * cacheSuccess / queueChanged / downloadSummary 三个通知面（Flow → 回调）。
 *
 * 失效范围（C 类登记）：无前台 Service / 长时任务（应用存活期内下载，进程被杀不恢复——
 * 上游靠 START_REDELIVER_INTENT）；无常驻通知（上游 NotificationCompat 常驻 + 取消按钮）；
 * 无图片下载（上游 saveImages 走 BookHelp 图片面，本端 BookCachePort 未转写，正文 .nb 照写）。
 * 下载期间不申请长时任务：应用前台足够；后台限制见 PR 未验证项。
 *
 * 断言（操作结果）：start 后 pendingAdmission 增量可见；下载完成章 cacheSuccess 触发、
 * downloadState.successCount 递增；remove 后该书的队列条目与内存态清零。
 */

/** 上游 CacheBook.downloadState 的投影（本端只承载管理屏消费的字段） */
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

/** 上游 CacheBookService 的准入请求（书籍级 FIFO） */
class AdmissionRequest {
  book: Book;
  startIndex: number;
  endIndex: number;

  constructor(book: Book, startIndex: number, endIndex: number) {
    this.book = book;
    this.startIndex = startIndex;
    this.endIndex = endIndex;
  }
}

/** 上游 WebBook.getContentAwait 的端口（与 model/cache/CacheDownloadRepository 同一约束） */
export interface CacheContentPort {
  getContentAwait(bookSource: BookSource, book: Book, chapter: BookChapter): Promise<string>;
}

/** 正文落盘端口（上游 BookHelp.saveText 的正文面；实现走 book_cache 布局） */
export interface CacheSavePort {
  saveChapterText(book: Book, chapter: BookChapter, content: string): void;

  hasChapterContent(book: Book, chapter: BookChapter): boolean;
}

/**
 * 波 3（issue #140）：两个装配适配器（AppModule 里 object literal 禁用 + 结构类型禁用，
 * 显式类落地；上游等价物是 Koin 的 singleOf 直接构造）。
 */
export class WebBookContentPort implements CacheContentPort {
  async getContentAwait(bookSource: BookSource, book: Book, chapter: BookChapter): Promise<string> {
    return await WebBook.getContentAwait(bookSource, book, chapter);
  }
}

export class MaintenanceSavePort implements CacheSavePort {
  private readonly maintenance: MaintenanceLike;

  constructor(maintenance: MaintenanceLike) {
    this.maintenance = maintenance;
  }

  saveChapterText(book: Book, chapter: BookChapter, content: string): void {
    this.maintenance.saveChapterText(book, chapter, content);
  }

  hasChapterContent(book: Book, chapter: BookChapter): boolean {
    return this.maintenance.hasChapterContent(book, chapter);
  }
}

/** 维护仓储的最小投影（避免 CacheBook 反向依赖 data/repository） */
export interface MaintenanceLike {
  saveChapterText(book: Book, chapter: BookChapter, content: string): void;

  hasChapterContent(book: Book, chapter: BookChapter): boolean;
}

/** 批量入队条目（上游 CacheBook.start(context, requests) 的载荷投影；显式类替代对象字面量类型） */
export class CacheQueueEntry {
  book: Book;
  startIndex: number;
  endIndex: number;

  constructor(book: Book, startIndex: number, endIndex: number) {
    this.book = book;
    this.startIndex = startIndex;
    this.endIndex = endIndex;
  }
}

export class CacheBook {
  /** 书籍级 FIFO：同时只准入一本（上游 CacheBookService maxActiveBookCount=1 同口径） */
  private static readonly MAX_ACTIVE_BOOK_COUNT: number = 1;
  /** 上游 CacheBook.maxDownloadConcurrency 的上限口径（实际并发由设置 threadCount 决定） */
  private static readonly DEFAULT_CONCURRENCY: number = 4;

  private static pendingAdmission: Map<string, number> = new Map<string, number>();
  private static downloadStates: Map<string, CacheBookState> = new Map<string, CacheBookState>();
  private static failureMessages: Map<string, string> = new Map<string, string>();
  private static queue: AdmissionRequest[] = [];
  private static runningBookUrl: string | null = null;
  private static isPaused: boolean = false;
  private static stopped: Set<string> = new Set<string>();
  private static contentPort: CacheContentPort | null = null;
  private static savePort: CacheSavePort | null = null;
  private static runnerStarted: boolean = false;
  private static summary: string = '';

  static onCacheSuccess: (chapter: BookChapter) => void = () => {};
  static onQueueChanged: (bookUrl: string) => void = () => {};
  static onStateChange: () => void = () => {};

  /** 装配点（AppModule）：正文网络面 + 落盘面 */
  static install(contentPort: CacheContentPort, savePort: CacheSavePort): void {
    CacheBook.contentPort = contentPort;
    CacheBook.savePort = savePort;
  }

  // ---- 读面（上游 val Flow 的等价快照；一次性读改写，见 Controller 文件头登记） ----

  /** 上游 pendingAdmissionFlow.value */
  static getPendingAdmission(): Map<string, number> {
    return CacheBook.pendingAdmission;
  }

  /** 上游 downloadStateFlow.value.books[bookUrl] */
  static getState(bookUrl: string): CacheBookState | null {
    return CacheBook.downloadStates.get(bookUrl) ?? null;
  }

  /** 上游 downloadState.isRunning（任一在跑书） */
  static isDownloadRunning(): boolean {
    for (const state of CacheBook.downloadStates.values()) {
      if (state.isRunning) {
        return true;
      }
    }
    return CacheBook.pendingAdmission.size > 0 && !CacheBook.isPaused;
  }

  /** 上游 downloadSummaryFlow.value */
  static getDownloadSummary(): string {
    return CacheBook.summary;
  }

  static getIsPaused(): boolean {
    return CacheBook.isPaused;
  }

  // ---- 写面（上游 start / remove / stop / pause） ----

  /** 上游 start(context, book, startIndex, endIndex)：Range 请求入队 */
  static start(book: Book, startIndex: number, endIndex: number): void {
    if (endIndex < startIndex) {
      return;
    }
    CacheBook.isPaused = false;
    CacheBook.stopped.delete(book.bookUrl);
    CacheBook.queue.push(new AdmissionRequest(book, startIndex, endIndex));
    CacheBook.pendingAdmission.set(book.bookUrl, endIndex - startIndex + 1);
    CacheBook.ensureState(book.bookUrl);
    CacheBook.onQueueChanged(book.bookUrl);
    CacheBook.startRunner();
  }

  /** 上游 start(context, requests)：批量入队（本地书过滤由调用方 BatchCacheDownloadUseCase 承担） */
  static startAll(entries: CacheQueueEntry[]): void {
    CacheBook.isPaused = false;
    for (const entry of entries) {
      if (entry.endIndex < entry.startIndex) {
        continue;
      }
      CacheBook.stopped.delete(entry.book.bookUrl);
      CacheBook.queue.push(new AdmissionRequest(entry.book, entry.startIndex, entry.endIndex));
      CacheBook.pendingAdmission.set(entry.book.bookUrl, entry.endIndex - entry.startIndex + 1);
      CacheBook.ensureState(entry.book.bookUrl);
      CacheBook.onQueueChanged(entry.book.bookUrl);
    }
    CacheBook.startRunner();
  }

  /** 上游 remove(context, bookUrl)：清队列 + 清内存态（书还在下载中时由执行循环自弃） */
  static remove(bookUrl: string): void {
    CacheBook.queue = CacheBook.queue.filter(
      (request: AdmissionRequest) => request.book.bookUrl !== bookUrl);
    CacheBook.pendingAdmission.delete(bookUrl);
    CacheBook.downloadStates.delete(bookUrl);
    CacheBook.failureMessages.delete(bookUrl);
    CacheBook.stopped.add(bookUrl);
    if (CacheBook.runningBookUrl === bookUrl) {
      CacheBook.runningBookUrl = null;
    }
    CacheBook.onQueueChanged(bookUrl);
    CacheBook.onStateChange();
  }

  /** 上游 stop(context)：清整个队列（正在下载的章节跑完当前章） */
  static stop(): void {
    CacheBook.queue = [];
    CacheBook.pendingAdmission.clear();
    CacheBook.onStateChange();
  }

  /** 上游 isPaused / pause / resume */
  static pause(): void {
    CacheBook.isPaused = true;
  }

  static resume(): void {
    CacheBook.isPaused = false;
    CacheBook.startRunner();
  }

  // ---- 执行面（书籍级准入 + 单书并发章节；上游 CacheBookService 的下载循环等价） ----

  private static startRunner(): void {
    if (CacheBook.runnerStarted || CacheBook.contentPort === null || CacheBook.savePort === null) {
      return;
    }
    CacheBook.runnerStarted = true;
    CacheBook.runQueue().catch((err: Error) => {
      Logger.error('CacheBook.runQueue failed: ' + err.message);
      CacheBook.runnerStarted = false;
    });
  }

  private static async runQueue(): Promise<void> {
    while (true) {
      if (CacheBook.isPaused) {
        CacheBook.runnerStarted = false;
        return;
      }
      const request: AdmissionRequest | null = CacheBook.nextAdmissible();
      if (request === null) {
        CacheBook.runnerStarted = false;
        CacheBook.refreshSummary();
        CacheBook.onStateChange();
        return;
      }
      CacheBook.runningBookUrl = request.book.bookUrl;
      try {
        await CacheBook.runBook(request);
      } catch (err) {
        Logger.error('CacheBook.runBook failed: ' + (err as Error).message);
        const state: CacheBookState | null = CacheBook.getState(request.book.bookUrl) ?? null;
        if (state !== null) {
          state.failureMessage = (err as Error).message;
        }
        CacheBook.failureMessages.set(request.book.bookUrl, (err as Error).message);
      }
      CacheBook.runningBookUrl = null;
      CacheBook.refreshSummary();
      CacheBook.onStateChange();
    }
  }

  private static nextAdmissible(): AdmissionRequest | null {
    while (CacheBook.queue.length > 0) {
      const head: AdmissionRequest = CacheBook.queue[0];
      if (CacheBook.stopped.has(head.book.bookUrl)) {
        CacheBook.queue.shift();
        continue;
      }
      CacheBook.queue.shift();
      return head;
    }
    return null;
  }

  private static async runBook(request: AdmissionRequest): Promise<void> {
    const book: Book = request.book;
    const bookSource: BookSource | null = await CacheBook.resolveBookSource(book);
    if (bookSource === null) {
      CacheBook.failureMessages.set(book.bookUrl, '书源不存在');
      const failed: CacheBookState | null = CacheBook.getState(book.bookUrl) ?? null;
      if (failed !== null) {
        failed.failureMessage = '书源不存在';
      }
      return;
    }
    const state: CacheBookState = CacheBook.ensureState(book.bookUrl);
    const indices: number[] = [];
    for (let index: number = request.startIndex; index <= request.endIndex; index++) {
      indices.push(index);
    }
    state.waitingCount = indices.length;
    // 单书内并发：threadCount 并发（上游 ExecutorCoroutineDispatcher 同口径，波 3 用分段 Promise）
    const concurrency: number = CacheBook.DEFAULT_CONCURRENCY;
    let cursor: number = 0;
    const worker = async (): Promise<void> => {
      while (cursor < indices.length) {
        const index: number = indices[cursor];
        cursor++;
        if (CacheBook.stopped.has(book.bookUrl)) {
          return;
        }
        state.waitingCount = Math.max(state.waitingCount - 1, 0);
        state.runningIndices.push(index);
        CacheBook.onStateChange();
        try {
          const chapter: BookChapter | null = await CacheBook.chapterOf(book, index);
          if (chapter === null) {
            state.failedIndices.push(index);
            continue;
          }
          const content: string = await (CacheBook.contentPort as CacheContentPort)
            .getContentAwait(bookSource, book, chapter);
          if (content.length === 0) {
            state.failedIndices.push(index);
            continue;
          }
          (CacheBook.savePort as CacheSavePort).saveChapterText(book, chapter, content);
          state.successCount++;
          CacheBook.onCacheSuccess(chapter);
        } catch (err) {
          state.failedIndices.push(index);
          state.failureMessage = (err as Error).message;
        } finally {
          state.runningIndices = state.runningIndices.filter((i: number) => i !== index);
        }
      }
      CacheBook.pendingAdmission.delete(book.bookUrl);
      CacheBook.onQueueChanged(book.bookUrl);
    };
    const workers: Promise<void>[] = [];
    for (let w: number = 0; w < concurrency; w++) {
      workers.push(worker());
    }
    await Promise.all(workers);
  }

  private static async resolveBookSource(book: Book): Promise<BookSource | null> {
    if (CacheBook.sourceDaoGetter === null) {
      return null;
    }
    return await CacheBook.sourceDaoGetter().getBookSource(book.origin);
  }

  static sourceDaoGetter: (() => BookSourceDao) | null = null;

  private static async chapterOf(book: Book, index: number): Promise<BookChapter | null> {
    if (CacheBook.chapterDaoGetter === null) {
      return null;
    }
    const list: BookChapter[] = await CacheBook.chapterDaoGetter().getChapterList(book.bookUrl);
    if (index < 0 || index >= list.length) {
      return null;
    }
    return list[index];
  }

  static chapterDaoGetter: (() => BookChapterDao) | null = null;

  private static ensureState(bookUrl: string): CacheBookState {
    let state: CacheBookState | null = CacheBook.downloadStates.get(bookUrl);
    if (state === null) {
      state = new CacheBookState();
      state.bookUrl = bookUrl;
      CacheBook.downloadStates.set(bookUrl, state);
    }
    return state;
  }

  /** 上游 CacheBook.downloadSummary（CacheBookService :122 每 1s 刷新的同一内容面） */
  private static refreshSummary(): void {
    let running: number = 0;
    let success: number = 0;
    let failed: number = 0;
    for (const state of CacheBook.downloadStates.values()) {
      running += state.waitingCount + state.runningIndices.length;
      success += state.successCount;
      failed += state.failedIndices.length;
    }
    if (running === 0 && success === 0 && failed === 0) {
      CacheBook.summary = '';
      return;
    }
    CacheBook.summary = '下载中 ' + running.toString() + ' 章 · 成功 ' + success.toString()
      + ' · 失败 ' + failed.toString();
  }


}
