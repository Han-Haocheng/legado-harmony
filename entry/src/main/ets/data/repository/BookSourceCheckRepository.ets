/**
 * 书源校验仓储。上游：app/src/main/java/io/legado/app/data/repository/BookSourceCheckRepository.kt（249 行）。
 *
 * 1:1 面：check(sourceIds, keyword) 的编排（清态→并发池→逐源校验→汇总）、checkOne 的超时/失败分类/
 * respondTime/错误注释/落库、checkSource 的搜索与发现两组校验、checkBook 的目录与正文两级校验、
 * updateResult 的完成计数规则、非法分组收集后抛 NoStackTraceException——全部逐条对应。
 *
 * 形态差异（三条，均已登记 docs/known-deviations.md「AI 数据层 / 书源校验」节）：
 *  1. 上游 `withTimeout(timeoutMillis)` + `TimeoutCancellationException` 依赖协程超时；本端无协程取消，
 *     用 Promise.race + 超时哨兵 CheckTimeoutError 实现（先例 help/http/Call.ets:102），语义为「超时后
 *     不再等待、按超时分类」，**不保证**已发出的网络请求被中断；
 *  2. 上游把 Rhino 的 ScriptException 与 WrappedException 都归「js失效」；本端 JS 引擎是 QuickJS 封装，
 *     对应物是 JsEvalError / JsTimeoutError，**没有 WrappedException 这一层包装**，故少一层分类；
 *  3. 上游 `updateSources(source)` 只更新已存在行；本端仓储同能力方法是 `upsert(source)`（不存在则插入）。
 *     本流程的 source 均先经 getBookSource 读出，插入分支不可达；仍按「存在才写」保守处理（见 checkOne）。
 *  4. 上游靠 coroutineScope 取消表达「取消」；本端网关没有取消入口，Cancelled 仅在内部 canceled 标记为真时
 *     可达（当前无外部写入者），保留该分支以保持状态机与上游一致。
 */
import { BookSourceCheckFailure, BookSourceCheckGateway, BookSourceCheckResult, BookSourceCheckState,
  BookSourceCheckStatus } from '../../domain/gateway/BookSourceCheckGateway';
import { CheckSourceSettings, CheckSourceSettingsGateway } from '../../domain/gateway/CheckSourceSettingsGateway';
import { DownloadCacheSettingsGateway } from '../../domain/gateway/DownloadCacheSettingsGateway';
import { BookSourceRepository } from './BookSourceRepository';
import { BookSource } from '../entities/BookSource';
import { Book } from '../entities/Book';
import { BookChapter } from '../entities/BookChapter';
import { ExploreKind } from '../entities/rule/ExploreKind';
import { SearchBook } from '../entities/SearchBook';
import { WebBook } from '../../model/webBook/WebBook';
import { BookSourceType } from '../../constant/BookSourceType';
import { ContentEmptyException } from '../../exception/ContentEmptyException';
import { TocEmptyException } from '../../exception/TocEmptyException';
import { NoStackTraceException } from '../../service/localBook/import/Models';
import { JsEvalError, JsTimeoutError } from '../../service/jsengine/JsEngineError';

/** 上游 TimeoutCancellationException 的本端承载：只用于把「超时」从其它失败里分出来 */
class CheckTimeoutError extends Error {
  readonly timeoutMillis: number;

  constructor(timeoutMillis: number) {
    super('source check timeout after ' + String(timeoutMillis) + ' ms');
    this.name = 'CheckTimeoutError';
    this.timeoutMillis = timeoutMillis;
  }
}

/** 上游 withTimeout(millis) { block }：超时 reject CheckTimeoutError（不打断已发出的请求） */
function withTimeout<T>(task: Promise<T>, timeoutMillis: number): Promise<T> {
  return new Promise<T>((resolve: (value: T) => void, reject: (reason: Object) => void) => {
    let settled: boolean = false;
    const timer: number = setTimeout(() => {
      if (!settled) {
        settled = true;
        reject(new CheckTimeoutError(timeoutMillis));
      }
    }, timeoutMillis);
    task.then((value: T) => {
      if (!settled) {
        settled = true;
        clearTimeout(timer);
        resolve(value);
      }
    }, (error: Object) => {
      if (!settled) {
        settled = true;
        clearTimeout(timer);
        reject(error);
      }
    });
  });
}

export class BookSourceCheckRepository implements BookSourceCheckGateway {
  private readonly bookSourceRepository: BookSourceRepository;
  private readonly settingsGateway: CheckSourceSettingsGateway;
  private readonly downloadCacheSettingsGateway: DownloadCacheSettingsGateway;
  private stateValue: BookSourceCheckState = new BookSourceCheckState();
  private readonly listeners: ((state: BookSourceCheckState) => void)[] = [];
  /** 上游由 coroutineScope 取消驱动；本端无取消入口，保留标记以维持状态机 */
  private canceled: boolean = false;

  constructor(bookSourceRepository: BookSourceRepository, settingsGateway: CheckSourceSettingsGateway,
    downloadCacheSettingsGateway: DownloadCacheSettingsGateway) {
    this.bookSourceRepository = bookSourceRepository;
    this.settingsGateway = settingsGateway;
    this.downloadCacheSettingsGateway = downloadCacheSettingsGateway;
  }

  /** 上游 override val state: StateFlow<BookSourceCheckState> */
  get state(): BookSourceCheckState {
    return this.stateValue;
  }

  /** 上游 state.collect 的替代：注册即回调当前快照 */
  subscribe(listener: (state: BookSourceCheckState) => void): () => void {
    this.listeners.push(listener);
    listener(this.stateValue);
    return (): void => {
      const index: number = this.listeners.indexOf(listener);
      if (index >= 0) {
        this.listeners.splice(index, 1);
      }
    };
  }

  private publish(next: BookSourceCheckState): void {
    this.stateValue = next;
    for (const listener of this.listeners.slice()) {
      listener(next);
    }
  }

  /** 上游 override suspend fun check(sourceIds: Set<String>, keyword: String) */
  async check(sourceIds: Set<string>, keyword: string): Promise<void> {
    if (sourceIds.size === 0 || this.stateValue.isRunning) {
      return;
    }
    const ids: string[] = Array.from(sourceIds);
    const pending: Map<string, BookSourceCheckResult> = new Map<string, BookSourceCheckResult>();
    for (const id of ids) {
      pending.set(id, new BookSourceCheckResult(BookSourceCheckStatus.PENDING));
    }
    this.canceled = false;
    this.publish(new BookSourceCheckState(true, ids.length, 0, '', pending));
    const threadCount: number = Math.max(1, this.downloadCacheSettingsGateway.currentSettings.threadCount);
    const checkKeyword: string = keyword.trim().length === 0 ? '我的' : keyword;
    let completedNormally: boolean = false;
    try {
      await BookSourceCheckRepository.runLimited(ids, threadCount, async (id: string): Promise<void> => {
        try {
          await this.checkOne(id, checkKeyword);
        } catch (error) {
          if (this.canceled) {
            return;
          }
          this.updateResult(id, '', BookSourceCheckStatus.FAILED,
            BookSourceCheckFailure.CHECK_FAILED, BookSourceCheckRepository.displayMessage(error));
        }
      });
      completedNormally = true;
    } finally {
      const unfinishedStatus: string = completedNormally
        ? BookSourceCheckStatus.FAILED : BookSourceCheckStatus.CANCELLED;
      const results: Map<string, BookSourceCheckResult> = new Map<string, BookSourceCheckResult>();
      let completed: number = 0;
      this.stateValue.results.forEach((result: BookSourceCheckResult, id: string) => {
        if (BookSourceCheckStatus.isTerminal(result.status)) {
          results.set(id, result);
          completed += 1;
        } else {
          const failure: string | null = completedNormally ? BookSourceCheckFailure.INCOMPLETE : null;
          results.set(id, new BookSourceCheckResult(unfinishedStatus, failure, null));
          completed += 1;
        }
      });
      this.publish(new BookSourceCheckState(false, this.stateValue.total, completed, '', results));
    }
  }

  /** 上游 private suspend fun checkOne(sourceId: String, keyword: String) */
  private async checkOne(sourceId: string, keyword: string): Promise<void> {
    const source: BookSource | null = await this.bookSourceRepository.getBookSource(sourceId);
    if (source === null) {
      this.updateResult(sourceId, '', BookSourceCheckStatus.FAILED, BookSourceCheckFailure.SOURCE_MISSING, null);
      return;
    }
    const startedAt: number = Date.now();
    this.updateResult(sourceId, source.bookSourceName, BookSourceCheckStatus.RUNNING, null, null);
    const settings: CheckSourceSettings = this.settingsGateway.currentSettings;
    const timeoutMillis: number = settings.timeoutMillis;
    let failure: Object | null = null;
    try {
      await withTimeout(this.checkSource(source, keyword), timeoutMillis);
      source.respondTime = Date.now() - startedAt;
    } catch (error) {
      failure = error as Object;
      if (this.canceled) {
        return;
      }
      if (error instanceof CheckTimeoutError) {
        source.addGroup('校验超时');
      } else if (error instanceof JsEvalError || error instanceof JsTimeoutError) {
        source.addGroup('js失效');
      } else if (!(error instanceof NoStackTraceException)) {
        source.addGroup('网站失效');
      }
      source.addErrorComment(BookSourceCheckRepository.asError(error));
      source.respondTime = timeoutMillis + Date.now() - startedAt;
    }
    let saveFailure: Object | null = null;
    try {
      // 上游 updateSources：只更新已存在行；本端 upsert 兼插入，故先确认存在（本流程必然存在）
      const existing: BookSource | null = await this.bookSourceRepository.getBookSource(source.bookSourceUrl);
      if (existing !== null) {
        await this.bookSourceRepository.upsert(source);
      }
    } catch (error) {
      saveFailure = error as Object;
    }
    if (this.canceled) {
      return;
    }
    if (failure !== null) {
      this.updateResult(sourceId, source.bookSourceName, BookSourceCheckStatus.FAILED,
        BookSourceCheckFailure.CHECK_FAILED, BookSourceCheckRepository.displayMessage(failure));
    } else if (saveFailure !== null) {
      this.updateResult(sourceId, source.bookSourceName, BookSourceCheckStatus.FAILED,
        BookSourceCheckFailure.SAVE_FAILED, BookSourceCheckRepository.displayMessage(saveFailure));
    } else {
      this.updateResult(sourceId, source.bookSourceName, BookSourceCheckStatus.SUCCEEDED, null, null);
    }
  }

  /** 上游 private fun updateResult(id, name, status, failure = null, detail = null) */
  private updateResult(id: string, name: string, status: string, failure: string | null,
    detail: string | null): void {
    const state: BookSourceCheckState = this.stateValue;
    const previous: BookSourceCheckResult | undefined = state.results.get(id);
    let completed: number = state.completed;
    const previousTerminal: boolean = previous !== undefined && BookSourceCheckStatus.isTerminal(previous.status);
    if (!previousTerminal && BookSourceCheckStatus.isTerminal(status)) {
      completed += 1;
    }
    const results: Map<string, BookSourceCheckResult> = new Map<string, BookSourceCheckResult>();
    state.results.forEach((result: BookSourceCheckResult, key: string) => {
      results.set(key, result);
    });
    results.set(id, new BookSourceCheckResult(status, failure, detail));
    const currentSourceName: string = name.trim().length > 0 ? name : state.currentSourceName;
    this.publish(new BookSourceCheckState(state.isRunning, state.total, completed, currentSourceName, results));
  }

  /** 上游 private suspend fun checkSource(source: BookSource, keyword: String) */
  private async checkSource(source: BookSource, keyword: string): Promise<void> {
    const settings: CheckSourceSettings = this.settingsGateway.currentSettings;
    source.removeInvalidGroups();
    source.removeErrorComment();
    if (settings.checkSearch) {
      const word: string = source.getCheckKeyword(keyword);
      const searchUrl: string | null = source.searchUrl;
      if (searchUrl === null || searchUrl.trim().length === 0) {
        source.addGroup('搜索链接规则为空');
      } else {
        source.removeGroup('搜索链接规则为空');
        const books: SearchBook[] = await WebBook.searchBookAwait(source, word);
        if (books.length === 0) {
          source.addGroup('搜索失效');
        } else {
          source.removeGroup('搜索失效');
          await this.checkBook(books[0].toBook(), source, true);
        }
      }
    }
    if (settings.checkDiscovery) {
      const exploreUrl: string | null = source.exploreUrl;
      if (exploreUrl !== null && exploreUrl.trim().length > 0) {
        const kinds: ExploreKind[] = await source.exploreKinds();
        let kindUrl: string | null = null;
        for (const kind of kinds) {
          const url: string | null = kind.url;
          if (url !== null && url.trim().length > 0) {
            kindUrl = url;
            break;
          }
        }
        if (kindUrl === null) {
          source.addGroup('发现规则为空');
        } else {
          source.removeGroup('发现规则为空');
          const books: SearchBook[] = await WebBook.exploreBookAwait(source, kindUrl);
          if (books.length === 0) {
            source.addGroup('发现失效');
          } else {
            source.removeGroup('发现失效');
            await this.checkBook(books[0].toBook(), source, false);
          }
        }
      }
    }
    const invalidGroups: string = source.getInvalidGroupNames();
    if (invalidGroups.trim().length > 0) {
      throw new NoStackTraceException(invalidGroups);
    }
  }

  /** 上游 private suspend fun checkBook(book, source, searchBook) */
  private async checkBook(book: Book, source: BookSource, searchBook: boolean): Promise<void> {
    const settings: CheckSourceSettings = this.settingsGateway.currentSettings;
    const type: string = searchBook ? '搜索' : '发现';
    try {
      if (!settings.checkInfo) {
        return;
      }
      if (book.tocUrl.trim().length === 0) {
        await WebBook.getBookInfoAwait(source, book);
      }
      if (!settings.checkCategory || source.bookSourceType === BookSourceType.file) {
        return;
      }
      const all: BookChapter[] = await WebBook.getChapterListAwait(source, book);
      const toc: BookChapter[] = [];
      for (const chapter of all) {
        if (chapter.isVolume && chapter.url.startsWith(chapter.title)) {
          continue;
        }
        toc.push(chapter);
        if (toc.length === 2) {
          break;
        }
      }
      if (toc.length === 0) {
        // 上游 toc.first() 在空目录上抛 NoSuchElementException，等同「校验失败」
        throw new Error('toc is empty');
      }
      const nextUrl: string = toc.length > 1 ? toc[1].url : toc[0].url;
      if (settings.checkContent) {
        await WebBook.getContentAwait(source, book, toc[0], nextUrl, false);
      }
    } catch (error) {
      if (error instanceof ContentEmptyException) {
        source.addGroup(type + '正文失效');
      } else if (error instanceof TocEmptyException) {
        source.addGroup(type + '目录失效');
      } else {
        throw error as Error;
      }
    }
    source.removeGroup(type + '目录失效');
    source.removeGroup(type + '正文失效');
  }

  /** 有界并发：按 threadCount 分批，批内并发、批间串行（与上游固定线程池的并发上限等价） */
  private static async runLimited(ids: string[], limit: number,
    worker: (id: string) => Promise<void>): Promise<void> {
    let index: number = 0;
    while (index < ids.length) {
      const batch: string[] = ids.slice(index, index + limit);
      index += batch.length;
      const tasks: Promise<void>[] = [];
      for (const id of batch) {
        tasks.push(worker(id));
      }
      await Promise.all(tasks);
    }
  }

  /** 上游 Throwable?.displayMessage()：localizedMessage 非空白用它，否则用异常类简单名 */
  private static displayMessage(error: Object | null): string | null {
    if (error === null) {
      return null;
    }
    if (error instanceof Error) {
      const message: string = (error as Error).message;
      if (message !== null && message !== undefined && message.trim().length > 0) {
        return message;
      }
      const name: string = (error as Error).name;
      return name.trim().length > 0 ? name : 'Error';
    }
    return 'Error';
  }

  /** 上游 addErrorComment(e: Throwable)：本端入参是 Error，这里把非 Error 兜底包一层 */
  private static asError(error: Object): Error {
    if (error instanceof Error) {
      return error as Error;
    }
    return new Error(String(error));
  }
}
