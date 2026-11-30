import {
  MangaBookPresentation, MangaChapterContent, MangaChapterState, MangaChapterStateEmpty,
  MangaBookState, MangaChapterStateFailed, MangaChapterStateLoading, MangaChapterStateReady, MangaLoadToken,
  MangaProgressState, MangaSessionCommand, MangaSessionCommandApplyProgress,
  MangaSessionCommandBookPresentationObserved, MangaSessionCommandChapterLoaded,
  MangaSessionCommandClose, MangaSessionCommandNetworkAvailable, MangaSessionCommandNextChapter,
  MangaSessionCommandOpen, MangaSessionCommandOpenChapter, MangaSessionCommandPause,
  MangaSessionCommandPersistVisibleProgress, MangaSessionCommandPrefetchCountChanged,
  MangaSessionCommandPreviousChapter, MangaSessionCommandPromoteVisibleChapter,
  MangaSessionCommandRequestAdjacentChapter, MangaSessionCommandResume,
  MangaSessionCommandRetryChapter, MangaSessionCommandVisiblePageChanged, MangaSessionEvent,
  MangaSessionEventConfirmProgress, MangaSessionEventMessage, MangaSessionId, MangaSessionState,
  OpenedMangaBook
} from '../../../domain/model/manga/MangaReaderSessionModels';
import { MangaReaderDataGateway } from '../../../domain/gateway/MangaReaderDataGateway';
import { MangaReaderSession } from '../../../domain/gateway/MangaReaderSession';

/**
 * DefaultMangaReaderSession —— 上游 data/repository/manga/DefaultMangaReaderSession.kt（447 行）逐项复刻。
 *
 * 形态映射（上游协程原语 → 本端，全部写在这里，实现里不再重复解释）：
 *   1. Channel<Command>(UNLIMITED) + init 里的 for(command in commands) 单消费者循环
 *      → 串行 Promise 链 commandChain：execute() 把 reduce 追加到链尾，保证「一次一条、按序」。
 *        失败隔离保留：单条命令抛错只发 Message 事件，不终止链（上游注释同样强调这点）。
 *   2. StateFlow<MangaSessionState> → 内部 _state 字段 + getState() 快照（state 字段全部 readonly，
 *      快照不会再被内部修改）。
 *   3. MutableSharedFlow<Event>(extraBufferCapacity = 16) + tryEmit
 *      → 事件数组 + 容量 16；满了丢弃新事件（等价 tryEmit 返回 false）。
 *      events() 一次取走并清空（流语义 → 拉取语义，见 MangaReaderSession 端口说明）。
 *   4. Job / CoroutineScope 取消（sessionJob、loadJob、presentationJob、prefetchJob、定时持久化）
 *      → 代际计数 loadGeneration / prefetchGeneration + 定时器句柄；取消即自增代际，异步续段醒来先比对代际。
 *   5. withContext(ioDispatcher) → 单线程运行时无需切线程，保留 await 顺序。
 *   6. delay + PROGRESS_PERSIST_INTERVAL_MS → setTimeout 定时器（cancel 即 clearTimeout）。
 *
 * 与上游的**已知行为差异**（不是遗漏，是端口形态决定的）：
 *   - presentationJob：上游 dataGateway.observeBookPresentation(bookUrl) 是持续的 Flow，collect 后每次变化都
 *     投递 BookPresentationObserved；本端 MangaReaderDataGateway 只提供快照 Promise，因此打开书时取一次并投递一条。
 *     若后续网关补上监听接口，这里改成订阅即可（已留 TODO）。
 *   - events() 是拉取而不是订阅；上游是 SharedFlow。
 */
export class DefaultMangaReaderSession implements MangaReaderSession {
  private static readonly ADJACENT_LOAD_DISTANCE: number = 5;
  private static readonly PROGRESS_PERSIST_INTERVAL_MS: number = 3000;
  /** 事件缓冲容量，对齐上游 MutableSharedFlow(extraBufferCapacity = 16) */
  private static readonly EVENT_BUFFER_CAPACITY: number = 16;
  /**
   * TODO(资源缺口)：上游用 appCtx.getString(R.string.manga_reader_action_failed)。
   * 本端没有 R 表，先inline 中文串；接入资源后替换。
   */
  private static readonly ACTION_FAILED_MESSAGE: string = '阅读器操作失败';

  private readonly dataGateway: MangaReaderDataGateway;
  /** 串行命令链：等价「Channel + 单消费者循环」 */
  private commandChain: Promise<void>;
  private closed: boolean = false;
  private _state: MangaSessionState;
  /** 事件缓冲（最多 EVENT_BUFFER_CAPACITY 条，满了丢新） */
  private eventsBuffer: MangaSessionEvent[] = [];
  /** loadScope 的代际：resetLoadScope() 自增，旧的加载任务醒来后据此放弃 */
  private loadGeneration: number = 0;
  /** prefetchJob 的代际 */
  private prefetchGeneration: number = 0;
  private presentationGeneration: number = 0;
  private progressPersistTimer: number = -1;
  private lastProgressPersistAt: number = 0;
  private prefetchNextCount: number = 0;
  private prefetchPrevCount: number = 0;
  private autoOfflineCache: boolean = false;

  constructor(dataGateway: MangaReaderDataGateway) {
    this.dataGateway = dataGateway;
    this.commandChain = Promise.resolve();
    this._state = new MangaSessionState(MangaSessionId.create());
  }

  /** 上游 override val state: StateFlow<MangaSessionState> → 快照 */
  getState(): MangaSessionState {
    return this._state;
  }

  /** 上游 override val events: Flow<MangaSessionEvent> → 一次取走并清空 */
  events(): MangaSessionEvent[] {
    const out: MangaSessionEvent[] = this.eventsBuffer;
    this.eventsBuffer = [];
    return out;
  }

  /** 上游 override suspend fun execute(command: MangaSessionCommand) */
  async execute(command: MangaSessionCommand): Promise<void> {
    if (this.closed) return;
    // 上游 commands.send() 是入队即返回、不等待处理完成；这里同样只入队
    this.commandChain = this.commandChain.then(async (): Promise<void> => {
      if (this.closed && !(command instanceof MangaSessionCommandClose)) return;
      try {
        await this.reduce(command);
      } catch (err) {
        // 单条命令失败不能终止命令循环，否则后续命令永久排队、阅读器失去响应
        const error: Error = err as Error;
        const message: string = error.message.length > 0
          ? error.message
          : DefaultMangaReaderSession.ACTION_FAILED_MESSAGE;
        this.tryEmit(new MangaSessionEventMessage(message));
      }
    });
  }

  private async reduce(command: MangaSessionCommand): Promise<void> {
    if (command instanceof MangaSessionCommandOpen) {
      await this.open(command);
    } else if (command instanceof MangaSessionCommandOpenChapter) {
      await this.moveTo(command.chapterIndex, command.pageIndex, true);
    } else if (command instanceof MangaSessionCommandPreviousChapter) {
      await this.moveTo(this._state.chapterIndex - 1, 0, true);
    } else if (command instanceof MangaSessionCommandNextChapter) {
      await this.moveTo(this._state.chapterIndex + 1, 0, true);
    } else if (command instanceof MangaSessionCommandPromoteVisibleChapter) {
      await this.promoteVisibleChapter(command);
    } else if (command instanceof MangaSessionCommandVisiblePageChanged) {
      await this.visiblePageChanged(command);
    } else if (command instanceof MangaSessionCommandPersistVisibleProgress) {
      await this.persistProgress();
    } else if (command instanceof MangaSessionCommandRetryChapter) {
      this.retryChapter(command.chapterIndex);
    } else if (command instanceof MangaSessionCommandRequestAdjacentChapter) {
      const state: MangaSessionState = this._state;
      const distance: number = command.chapterIndex - state.chapterIndex;
      if ((distance === -1 || distance === 1)
        && DefaultMangaReaderSession.chapterStateAt(state, command.chapterIndex) instanceof MangaChapterStateEmpty) {
        this.loadChapter(command.chapterIndex);
      }
    } else if (command instanceof MangaSessionCommandPrefetchCountChanged) {
      this.prefetchNextCount = Math.max(command.nextCount, 0);
      this.prefetchPrevCount = Math.max(command.prevCount, 0);
      this.autoOfflineCache = command.autoOfflineCache;
      this.prefetch(this._state.chapterIndex);
    } else if (command instanceof MangaSessionCommandBookPresentationObserved) {
      const state: MangaSessionState = this._state;
      const book = state.book;
      if (book === null) return;
      if (book.bookUrl !== command.bookUrl) return;
      this._state = DefaultMangaReaderSession.withState(state, {
        book: DefaultMangaReaderSession.withBook(book, command.presentation.scrollMode,
          command.presentation.sidePaddingDp)
      });
    } else if (command instanceof MangaSessionCommandApplyProgress) {
      await this.applyProgress(command);
    } else if (command instanceof MangaSessionCommandChapterLoaded) {
      this.chapterLoaded(command);
    } else if (command instanceof MangaSessionCommandResume) {
      const book = this._state.book;
      if (book !== null) await this.dataGateway.resume(book.bookUrl);
      this._state = DefaultMangaReaderSession.withState(this._state, { resumed: true });
    } else if (command instanceof MangaSessionCommandPause) {
      this.cancelScheduledProgressPersist();
      await this.persistProgress();
      const book = this._state.book;
      if (book !== null) await this.dataGateway.pause(book.bookUrl, book.inBookshelf);
      this._state = DefaultMangaReaderSession.withState(this._state, { resumed: false });
    } else if (command instanceof MangaSessionCommandNetworkAvailable) {
      await this.syncProgress();
    } else if (command instanceof MangaSessionCommandClose) {
      await this.shutdown();
    }
  }

  private async open(command: MangaSessionCommandOpen): Promise<void> {
    this.resetLoadScope();
    this.presentationGeneration = this.presentationGeneration + 1;
    this.cancelScheduledProgressPersist();
    const old: MangaSessionState = this._state;
    if (old.book !== null) {
      // An external TOC selection has already persisted the requested chapter. Saving this
      // retained session now would overwrite that authoritative target with the last page
      // that happened to be visible before navigation returned to the reader.
      const externallySelectedSameBook: boolean = command.chapterChanged
        && command.bookUrl === old.book.bookUrl;
      if (!externallySelectedSameBook) await this.persistProgress();
      if (old.resumed) await this.dataGateway.pause(old.book.bookUrl, old.book.inBookshelf);
    }
    this._state = new MangaSessionState(old.sessionId, old.revision + 1, null, 0, 0, 0,
      new MangaChapterStateEmpty(), new MangaChapterStateEmpty(), new MangaChapterStateEmpty(),
      old.resumed, null);
    let opened: OpenedMangaBook | null = null;
    try {
      opened = await this.dataGateway.openBook(command.bookUrl, command.inBookshelf, command.chapterChanged);
    } catch (err) {
      const message: string = (err as Error).message;
      this._state = DefaultMangaReaderSession.withState(this._state, { openError: message });
      this.tryEmit(new MangaSessionEventMessage(message));
      return;
    }
    const bookState = opened.book;
    this._state = DefaultMangaReaderSession.withState(this._state, {
      book: bookState,
      chapterIndex: opened.chapterIndex,
      pageIndex: opened.pageIndex,
      chapterCount: opened.chapterCount
    });
    // TODO(流接口缺口)：上游在这里 collect observeBookPresentation 的持续变化；本端网关只有快照 Promise，
    // 因此只投递一次，后续变化需要网关补监听接口后再订阅。
    const presentationGen: number = this.presentationGeneration;
    this.dataGateway.observeBookPresentation(bookState.bookUrl).then((presentation: MangaBookPresentation): void => {
      if (presentationGen !== this.presentationGeneration) return;
      // 上游这里 commands.send(BookPresentationObserved(...))：走同一条命令队列
      this.execute(new MangaSessionCommandBookPresentationObserved(bookState.bookUrl, presentation))
        .catch((): void => {});
    }).catch((): void => {});
    const newer = opened.newerProgress;
    if (newer !== null) this.tryEmit(new MangaSessionEventConfirmProgress(newer));
    if (this._state.resumed) await this.dataGateway.resume(bookState.bookUrl);
    this.loadWindow(opened.chapterIndex);
  }

  private async moveTo(chapterIndex: number, pageIndex: number, persist: boolean): Promise<void> {
    const state: MangaSessionState = this._state;
    if (chapterIndex < 0 || chapterIndex >= state.chapterCount) return;
    this.resetLoadScope();
    this.cancelScheduledProgressPersist();
    this._state = DefaultMangaReaderSession.withState(state, {
      revision: state.revision + 1,
      chapterIndex: chapterIndex,
      pageIndex: Math.max(pageIndex, 0),
      previousChapter: new MangaChapterStateEmpty(),
      currentChapter: new MangaChapterStateEmpty(),
      nextChapter: new MangaChapterStateEmpty()
    });
    if (persist) await this.persistProgress();
    this.loadWindow(chapterIndex);
  }

  private loadWindow(chapterIndex: number): void {
    this.retainChapterResources(chapterIndex);
    this.loadChapter(chapterIndex);
    this.prefetch(chapterIndex);
  }

  /**
   * Makes an already visible adjacent chapter current without replacing the reader window.
   * The UI has already crossed its transition page, so resetting the list here would cause a
   * jump back to the chapter start.
   */
  private async promoteVisibleChapter(command: MangaSessionCommandPromoteVisibleChapter): Promise<void> {
    const state: MangaSessionState = this._state;
    if (command.chapterIndex < 0 || command.chapterIndex >= state.chapterCount
      || command.chapterIndex === state.chapterIndex) return;
    const movingForward: boolean = command.chapterIndex > state.chapterIndex;
    const target: MangaChapterState = movingForward ? state.nextChapter : state.previousChapter;
    if (!(target instanceof MangaChapterStateReady)) {
      // 该方向预下载关闭时相邻章未预加载，用户真滑到时按需补加载，避免卡在过渡页。
      if (target instanceof MangaChapterStateEmpty) this.loadChapter(command.chapterIndex);
      return;
    }
    this._state = DefaultMangaReaderSession.withState(state, {
      revision: state.revision + 1,
      chapterIndex: command.chapterIndex,
      pageIndex: Math.max(command.pageIndex, 0),
      previousChapter: movingForward ? state.currentChapter : new MangaChapterStateEmpty(),
      currentChapter: target,
      nextChapter: movingForward ? new MangaChapterStateEmpty() : state.currentChapter
    });
    if (movingForward && this.prefetchNextCount > 0) {
      this.loadChapter(command.chapterIndex + 1);
    } else if (!movingForward && this.prefetchPrevCount > 0) {
      this.loadChapter(command.chapterIndex - 1);
    }
    this.retainChapterResources(command.chapterIndex);
    this.prefetch(command.chapterIndex);
  }

  private prefetch(chapterIndex: number): void {
    this.prefetchGeneration = this.prefetchGeneration + 1;
    if (!this.autoOfflineCache) return;
    const state: MangaSessionState = this._state;
    const book = state.book;
    if (book === null) return;
    const indexes: number[] = [];
    for (let i = chapterIndex + 1; i <= chapterIndex + this.prefetchNextCount; i++) {
      if (i >= 0 && i < state.chapterCount) indexes.push(i);
    }
    for (let i = chapterIndex - 1; i >= chapterIndex - this.prefetchPrevCount; i--) {
      if (i >= 0 && i < state.chapterCount) indexes.push(i);
    }
    const gen: number = this.prefetchGeneration;
    const bookUrl: string = book.bookUrl;
    // 上游预取跑在 loadScope（不占用命令循环）；这里同样脱离命令链，只用代际判断是否作废
    const run = async (): Promise<void> => {
      for (const index of indexes) {
        if (gen !== this.prefetchGeneration) return;
        const token = state.tokenFor(index);
        if (token === null) continue;
        if (this._state.accepts(token)) {
          try {
            await this.dataGateway.prefetchChapter(bookUrl, index);
          } catch (err) {
            // 上游 runCatching：预取失败不冒泡
          }
        }
      }
    };
    run().catch((): void => {});
  }

  private loadChapter(chapterIndex: number): void {
    const state: MangaSessionState = this._state;
    if (chapterIndex < 0 || chapterIndex >= state.chapterCount) return;
    const existing = DefaultMangaReaderSession.chapterStateAt(state, chapterIndex);
    if (existing === null) return;
    if (existing instanceof MangaChapterStateLoading || existing instanceof MangaChapterStateReady) return;
    const token = state.tokenFor(chapterIndex);
    if (token === null) return;
    this.setChapterState(chapterIndex, new MangaChapterStateLoading(token));
    const gen: number = this.loadGeneration;
    // 结果回投也走同一条队列（上游是 commands.send(ChapterLoaded(...))），但**不能**在队列任务里再
    // 调 execute()——那会把新任务追加到自己后面，形成自等待死锁。
    this.commandChain = this.commandChain.then(async (): Promise<void> => {
      let content: MangaChapterContent | null = null;
      let errorMessage: string | null = null;
      try {
        content = await this.dataGateway.loadChapter(token.bookUrl, token.chapterIndex);
      } catch (err) {
        errorMessage = (err as Error).message;
      }
      // loadScope 已被 reset（换章/换书）时丢弃过期结果，避免旧章节覆盖新状态
      if (gen !== this.loadGeneration) return;
      this.chapterLoaded(new MangaSessionCommandChapterLoaded(token, content, errorMessage));
    });
  }

  private chapterLoaded(command: MangaSessionCommandChapterLoaded): void {
    if (!this._state.accepts(command.token)) return;
    const content = command.content;
    const chapterState: MangaChapterState = content !== null
      ? new MangaChapterStateReady(command.token, content)
      : new MangaChapterStateFailed(command.token,
        command.errorMessage === null ? '' : command.errorMessage);
    this.setChapterState(command.token.chapterIndex, chapterState);
    if (chapterState instanceof MangaChapterStateReady
      && command.token.chapterIndex === this._state.chapterIndex) {
      const lastPageIndex: number = Math.max(chapterState.chapter.pages.length - 1, 0);
      this._state = DefaultMangaReaderSession.withState(this._state, {
        pageIndex: Math.min(Math.max(this._state.pageIndex, 0), lastPageIndex)
      });
    }
  }

  private setChapterState(chapterIndex: number, chapter: MangaChapterState): void {
    const state: MangaSessionState = this._state;
    const distance: number = chapterIndex - state.chapterIndex;
    if (distance === -1) {
      this._state = DefaultMangaReaderSession.withState(state, { previousChapter: chapter });
    } else if (distance === 0) {
      this._state = DefaultMangaReaderSession.withState(state, { currentChapter: chapter });
    } else if (distance === 1) {
      this._state = DefaultMangaReaderSession.withState(state, { nextChapter: chapter });
    }
  }

  private retryChapter(chapterIndex: number): void {
    const state: MangaSessionState = this._state;
    const existing = DefaultMangaReaderSession.chapterStateAt(state, chapterIndex);
    if (existing === null) return;
    if (existing instanceof MangaChapterStateLoading) return;
    this.loadChapter(chapterIndex);
  }

  private async visiblePageChanged(command: MangaSessionCommandVisiblePageChanged): Promise<void> {
    const state: MangaSessionState = this._state;
    if (command.chapterIndex !== state.chapterIndex) return;
    const pageIndex: number = Math.max(command.pageIndex, 0);
    this._state = DefaultMangaReaderSession.withState(state, { pageIndex: pageIndex });
    const chapter = state.currentChapter;
    if (!(chapter instanceof MangaChapterStateReady)) return;
    const lastPageIndex: number = chapter.chapter.pages.length - 1;
    // 相邻章跟随「向前/向后预下载」设置：对应方向为 0 就不预加载该方向。
    if (this.prefetchPrevCount > 0 && pageIndex < DefaultMangaReaderSession.ADJACENT_LOAD_DISTANCE) {
      this.loadChapter(state.chapterIndex - 1);
    }
    if (this.prefetchNextCount > 0
      && pageIndex >= lastPageIndex - DefaultMangaReaderSession.ADJACENT_LOAD_DISTANCE + 1) {
      this.loadChapter(state.chapterIndex + 1);
    }
    this.scheduleProgressPersist();
  }

  private async applyProgress(command: MangaSessionCommandApplyProgress): Promise<void> {
    const book = this._state.book;
    if (book === null) return;
    await this.dataGateway.applyProgress(book.bookUrl, command.progress);
    const chapterCount: number = this._state.chapterCount;
    if (chapterCount === 0) return;
    const target: number = Math.min(Math.max(command.progress.chapterIndex, 0), chapterCount - 1);
    await this.moveTo(target, command.progress.pageIndex, false);
  }

  private async persistProgress(): Promise<void> {
    const state: MangaSessionState = this._state;
    const book = state.book;
    if (book === null) return;
    await this.dataGateway.persistProgress(book.bookUrl, state.chapterIndex, state.pageIndex);
    this.lastProgressPersistAt = Date.now();
  }

  private scheduleProgressPersist(): void {
    if (this.progressPersistTimer >= 0) return;
    const remainingDelay: number = Math.max(
      this.lastProgressPersistAt + DefaultMangaReaderSession.PROGRESS_PERSIST_INTERVAL_MS - Date.now(), 0);
    if (remainingDelay === 0) {
      this.execute(new MangaSessionCommandPersistVisibleProgress()).catch((): void => {});
      return;
    }
    const timer: number = setTimeout((): void => {
      this.progressPersistTimer = -1;
      this.execute(new MangaSessionCommandPersistVisibleProgress()).catch((): void => {});
    }, remainingDelay);
    this.progressPersistTimer = timer;
  }

  private cancelScheduledProgressPersist(): void {
    if (this.progressPersistTimer >= 0) {
      clearTimeout(this.progressPersistTimer);
      this.progressPersistTimer = -1;
    }
  }

  private resetLoadScope(): void {
    this.loadGeneration = this.loadGeneration + 1;
  }

  private retainChapterResources(chapterIndex: number): void {
    const state: MangaSessionState = this._state;
    const book = state.book;
    if (book === null) return;
    const retained: Set<number> = new Set<number>();
    for (let i = chapterIndex - 1; i <= chapterIndex + 1; i++) {
      if (i >= 0 && i < state.chapterCount) retained.add(i);
    }
    const bookUrl: string = book.bookUrl;
    this.dataGateway.retainChapterResources(bookUrl, retained).catch((): void => {});
  }

  private async syncProgress(): Promise<void> {
    const book = this._state.book;
    if (book === null) return;
    const progress: MangaProgressState | null = await this.dataGateway.syncProgress(book.bookUrl);
    if (progress !== null) this.tryEmit(new MangaSessionEventConfirmProgress(progress));
  }

  /** 上游 AutoCloseable.close()：投递 Close 命令，命令循环处理完即停 */
  close(): void {
    if (this.closed) return;
    this.execute(new MangaSessionCommandClose()).catch((): void => {});
  }

  private async shutdown(): Promise<void> {
    this.presentationGeneration = this.presentationGeneration + 1;
    this.cancelScheduledProgressPersist();
    this.prefetchGeneration = this.prefetchGeneration + 1;
    await this.persistProgress();
    const book = this._state.book;
    if (book !== null) await this.dataGateway.pause(book.bookUrl, book.inBookshelf);
    await this.dataGateway.releaseAllChapterResources();
    this.closed = true;
  }

  /** 上游 MutableSharedFlow.tryEmit：容量满返回 false 并丢弃（不阻塞命令循环） */
  private tryEmit(event: MangaSessionEvent): boolean {
    if (this.eventsBuffer.length >= DefaultMangaReaderSession.EVENT_BUFFER_CAPACITY) return false;
    this.eventsBuffer.push(event);
    return true;
  }

  /** 上游 MangaSessionState.chapterStateAt 扩展 */
  private static chapterStateAt(state: MangaSessionState, chapterIndex: number): MangaChapterState | null {
    const distance: number = chapterIndex - state.chapterIndex;
    if (distance === -1) return state.previousChapter;
    if (distance === 0) return state.currentChapter;
    if (distance === 1) return state.nextChapter;
    return null;
  }

  /** 上游 state.copy(...)：本端 state 全 readonly，用私有重建助手（不改上游模型类） */
  private static withState(state: MangaSessionState, patch: StatePatch): MangaSessionState {
    return new MangaSessionState(
      state.sessionId,
      patch.revision !== undefined ? patch.revision : state.revision,
      patch.book !== undefined ? patch.book : state.book,
      patch.chapterIndex !== undefined ? patch.chapterIndex : state.chapterIndex,
      patch.pageIndex !== undefined ? patch.pageIndex : state.pageIndex,
      patch.chapterCount !== undefined ? patch.chapterCount : state.chapterCount,
      patch.previousChapter !== undefined ? patch.previousChapter : state.previousChapter,
      patch.currentChapter !== undefined ? patch.currentChapter : state.currentChapter,
      patch.nextChapter !== undefined ? patch.nextChapter : state.nextChapter,
      patch.resumed !== undefined ? patch.resumed : state.resumed,
      patch.openError !== undefined ? patch.openError : state.openError);
  }

  /** 上游 book.copy(scrollMode = ..., sidePaddingDp = ...)：MangaBookState 全 readonly，重建 */
  private static withBook(book: MangaBookState, scrollMode: number | null,
    sidePaddingDp: number | null): MangaBookState {
    const copy = new MangaBookState(book.bookUrl, book.name, book.author, book.coverUrl,
      book.customCoverUrl, book.sourceOrigin, book.sourceName, book.sourceType, book.inBookshelf,
      scrollMode, sidePaddingDp, book.isLocal, book.chapterTitles);
    return copy;
  }
}

/** withState 的补丁载体（对应 Kotlin 的 copy(named = value)；undefined 表示保留原值，故放在类前） */
class StatePatch {
  revision?: number;
  book?: MangaBookState | null;
  chapterIndex?: number;
  pageIndex?: number;
  chapterCount?: number;
  previousChapter?: MangaChapterState;
  currentChapter?: MangaChapterState;
  nextChapter?: MangaChapterState;
  resumed?: boolean;
  openError?: string | null;
}
