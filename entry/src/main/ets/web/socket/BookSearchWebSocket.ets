/**
 * 上游 web/socket/BookSearchWebSocket.kt（124 行）1:1 转写（B 档：Ktor 会话/Koin/协程→本端边界）。
 *
 * 逐项对应：
 *  - 非 JSON 文本帧 → send("数据必须为Json格式") + close(NORMAL, SEARCH_FINISH) + break；
 *  - JSON 解析失败/非对象 → 静默忽略（上游仅 if (searchMap != null)）；
 *  - key 缺失/trim 后为空 → send(R.string.cannot_empty) + close(NORMAL, SEARCH_FINISH) + break；
 *  - 有效 key → startSearch(key)：取消上一次 searchJob、清空 sentBookUrls、searchControl.resume()、
 *    在后台执行 SearchBooksUseCase.execute(BookSearchRequest(key, 1, BookSearchScope(pref(SEARCH_SCOPE,"")),
 *    MatchMode.of(pref(MATCH_MODE, MatchMode.DEFAULT)), cacheSettingsGateway.currentSettings.threadCount))：
 *      Started → 忽略；Progress → upsertBooks 按 bookUrl 去重后 GSON.toJson(newBooks) 逐条 send；
 *      Finished → close(NORMAL, SEARCH_FINISH)；CancellationException 继续抛；其他 Throwable →
 *      close(INTERNAL_ERROR, exception.toString())；
 *  - finally：searchJob?.cancel()。
 *
 * 平台边界（四档登记，docs/known-deviations.md「其余逻辑根批 M-4」）：
 *  - Koin GlobalContext.get().get()（3 个 lazy 依赖）→ 静态注入 configure(useCase, cacheGateway, prefsRepository)；
 *    未注入时抛错（等同 Koin 缺绑定），被 executeSearch 的 catch 转成 INTERNAL_ERROR 关闭帧；
 *  - SettingsRepository.getPreference(SEARCH_SCOPE, "") / getPreference(MATCH_MODE, MatchMode.DEFAULT.value)
 *    → 本端 data/SettingsRepository.ets 的 getString(key, '') / getInt(key, MatchMode.DEFAULT)（同一键空间）；
 *  - SearchBooksUseCase.execute(request, control): Flow<SearchRunEvent> → 本端回调式
 *    execute(request, control, onEvent)（domain/usecase/SearchBooksUseCase.ets 唯一实现）；
 *  - launch(Dispatchers.IO) → 单线程异步执行 + SearchJob.cancel() 布尔取消位（事件回调前检查）；
 *  - sentBookUrls linkedSetOf → Set<string>（JS Set 保插入序 + has/add 去重）；
 *  - session.send/close 经写链排队，保持与上游 suspend 调用一致的先后顺序。
 * 可证范围：请求装配（键/页/scope/matchMode/concurrency）、去重、事件帧序列、关闭码/原因（case s08–s11）；
 * 失效范围：真实多线程 IO 派发与协程抢占、Ktor 背压、真实 SearchBooksUseCase 的源搜索。
 */
import type { SearchBook } from '../../data/entities/SearchBook';
import type { SettingsRepository } from '../../data/SettingsRepository';
import type { DownloadCacheSettingsGateway } from '../../domain/gateway/DownloadCacheSettingsGateway';
import { LocalPreferenceKeys } from '../../constant/LocalPreferenceKeys';
import { BookSearchScope } from '../../domain/model/BookSearchScope';
import { MatchMode } from '../../domain/model/MatchMode';
import {
  BookSearchControl, BookSearchRequest, SearchBooksUseCase, SearchRunEvent,
} from '../../domain/usecase/SearchBooksUseCase';
import { CancellationException } from '../../help/coroutine/Coroutine';
import { GSON } from '../../utils/GsonExtensions';
import { isJson } from '../../utils/StringExtensions';
import {
  asGsonStringMap, cannotEmptyText, CloseReason, CloseReasonCodes, WebSocketFrame,
} from './WebSocketSession';
import type { WebSocketServerSession } from './WebSocketSession';

/** 上游 kotlinx.coroutines.Job 的最小等价：只有 cancel()/isCancelled 语义（事件回调前检查） */
class SearchJob {
  private cancelled: boolean = false;

  cancel(): void {
    this.cancelled = true;
  }

  isCancelled(): boolean {
    return this.cancelled;
  }
}

export class BookSearchWebSocket {
  private static readonly SEARCH_FINISH: string = 'Search finish';
  private static useCase: SearchBooksUseCase | null = null;
  private static cacheSettingsGateway: DownloadCacheSettingsGateway | null = null;
  private static localPreferencesRepository: SettingsRepository | null = null;

  private readonly session: WebSocketServerSession;
  private readonly searchControl: BookSearchControl = new BookSearchControl();
  private readonly sentBookUrls: Set<string> = new Set<string>();
  private searchJob: SearchJob | null = null;
  private writeChain: Promise<void> = Promise.resolve();

  constructor(session: WebSocketServerSession) {
    this.session = session;
  }

  /** 上游 Koin GlobalContext 的注入点（产品由 WebSocket 装配方调用；未注入 = Koin 缺绑定） */
  static configure(useCase: SearchBooksUseCase | null, cacheSettingsGateway: DownloadCacheSettingsGateway | null,
    localPreferencesRepository: SettingsRepository | null): void {
    BookSearchWebSocket.useCase = useCase;
    BookSearchWebSocket.cacheSettingsGateway = cacheSettingsGateway;
    BookSearchWebSocket.localPreferencesRepository = localPreferencesRepository;
  }

  async handle(): Promise<void> {
    try {
      while (true) {
        const frame: WebSocketFrame | null = await this.session.incoming.next();
        if (frame === null) {
          break;
        }
        if (frame.isText) {
          const text: string = frame.text;
          if (!isJson(text)) {
            await this.session.send('数据必须为Json格式');
            await this.session.close(new CloseReason(CloseReasonCodes.NORMAL, BookSearchWebSocket.SEARCH_FINISH));
            break;
          }
          const searchMap: Map<string, string> | null = asGsonStringMap(GSON.fromJsonObject(text).getOrNull());
          if (searchMap !== null) {
            const rawKey: string | null = searchMap.has('key') ? searchMap.get('key') as string : null;
            const key: string = rawKey === null ? '' : rawKey.trim();
            if (key.length === 0) {
              await this.session.send(cannotEmptyText());
              await this.session.close(new CloseReason(CloseReasonCodes.NORMAL, BookSearchWebSocket.SEARCH_FINISH));
              break;
            }
            this.startSearch(key);
          }
        }
      }
    } catch (err) {
      // 上游 e.printOnDebug()：本端不向外抛
    } finally {
      if (this.searchJob !== null) {
        this.searchJob.cancel();
        this.searchJob = null;
      }
      try {
        await this.writeChain;
      } catch (err) {
        // 写链失败已由 session 侧吞掉/记录
      }
    }
  }

  private startSearch(key: string): void {
    if (this.searchJob !== null) {
      this.searchJob.cancel();
    }
    this.sentBookUrls.clear();
    this.searchControl.resume();
    const job: SearchJob = new SearchJob();
    this.searchJob = job;
    this.executeSearch(key, job);
  }

  private async executeSearch(key: string, job: SearchJob): Promise<void> {
    try {
      const useCase: SearchBooksUseCase | null = BookSearchWebSocket.useCase;
      const cacheGateway: DownloadCacheSettingsGateway | null = BookSearchWebSocket.cacheSettingsGateway;
      const prefs: SettingsRepository | null = BookSearchWebSocket.localPreferencesRepository;
      if (useCase === null) {
        throw new Error('SearchBooksUseCase 未配置');
      }
      if (cacheGateway === null) {
        throw new Error('DownloadCacheSettingsGateway 未配置');
      }
      if (prefs === null) {
        throw new Error('SettingsRepository 未配置');
      }
      // 上游参数求值顺序：scope → matchMode → concurrency
      const scopeText: string = await prefs.getString(LocalPreferenceKeys.SEARCH_SCOPE, '');
      const matchValue: number = await prefs.getInt(LocalPreferenceKeys.MATCH_MODE, MatchMode.DEFAULT);
      const request: BookSearchRequest = new BookSearchRequest(key, 1, new BookSearchScope(scopeText),
        MatchMode.of(matchValue), cacheGateway.currentSettings.threadCount);
      await useCase.execute(request, this.searchControl, (event: SearchRunEvent): void => {
        if (job.isCancelled()) {
          return;
        }
        if (event.kind === SearchRunEvent.STARTED) {
          return;
        }
        if (event.kind === SearchRunEvent.PROGRESS) {
          const newBooks: SearchBook[] = [];
          for (let i: number = 0; i < event.upsertBooks.length; i++) {
            const book: SearchBook = event.upsertBooks[i];
            if (!this.sentBookUrls.has(book.bookUrl)) {
              this.sentBookUrls.add(book.bookUrl);
              newBooks.push(book);
            }
          }
          if (newBooks.length > 0) {
            this.enqueueSend(GSON.toJson(newBooks));
          }
          return;
        }
        if (event.kind === SearchRunEvent.FINISHED) {
          this.enqueueClose(new CloseReason(CloseReasonCodes.NORMAL, BookSearchWebSocket.SEARCH_FINISH));
        }
      });
    } catch (exception) {
      if (exception instanceof CancellationException) {
        throw exception;
      }
      if (!job.isCancelled()) {
        const error: Error = exception as Error;
        const message: string = error.message.length > 0 ? error.message : String(exception);
        this.enqueueClose(new CloseReason(CloseReasonCodes.INTERNAL_ERROR, message));
      }
    }
  }

  private enqueueSend(text: string): void {
    this.writeChain = this.writeChain.then((): Promise<void> => this.session.send(text));
  }

  private enqueueClose(reason: CloseReason): void {
    this.writeChain = this.writeChain.then((): Promise<void> => this.session.close(reason));
  }
}
