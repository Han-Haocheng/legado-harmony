/**
 * 上游 model/cache/CacheDownloadStateStore.kt（162 行）的 ArkTS 1:1 转写。
 *
 * 对齐口径：方法名 / 字段名 / 判定顺序逐行对齐。形态差异只有：
 *   - 上游 kotlinx.coroutines.flow.MutableStateFlow/StateFlow →「当前值 + 订阅回调」口径（同 model/audio/ReadAloudSessionStore）：
 *     asStateFlow 的当前值 → get state()；collect{ } → subscribe(listener)（返回退订函数）；_stateFlow.update/value= → 每次更新后 emit；
 *   - Kotlin data class copy → 显式 new CacheBookDownloadState / new CacheDownloadState（集合字段按上游 copy 口径浅共享 / 新集合）；
 *   - Kotlin 高阶函数 copy 内的 lambda → 显式入参构造（不保留 transform 语义差异）；
 *   - 差异边界：真实 StateFlow 的「相等值不重发」「collector 挂起」并发语义不在本端模拟（见 case README 证据边界）。
 */
import {
  CacheBookDownloadState,
  CacheChapterProgress,
  CacheDownloadState,
} from './CacheDownloadModels';

export type CacheDownloadStateListener = (state: CacheDownloadState) => void;

function setWithout(source: Set<number>, value: number): Set<number> {
  const copy: Set<number> = new Set<number>(source);
  copy.delete(value);
  return copy;
}

function setWith(source: Set<number>, value: number): Set<number> {
  const copy: Set<number> = new Set<number>(source);
  copy.add(value);
  return copy;
}

function progressWithout(source: Map<number, CacheChapterProgress>, key: number): Map<number, CacheChapterProgress> {
  const copy: Map<number, CacheChapterProgress> = new Map<number, CacheChapterProgress>(source);
  copy.delete(key);
  return copy;
}

export class CacheDownloadStateStore {
  private stateValue: CacheDownloadState = new CacheDownloadState();
  private listeners: CacheDownloadStateListener[] = [];

  /** 上游 stateFlow.asStateFlow() 的当前值（StateFlow → 当前值 + 订阅回调口径）。 */
  get state(): CacheDownloadState {
    return this.stateValue;
  }

  /** 上游 stateFlow.collect{ }：订阅后续变化，返回取消订阅函数。 */
  subscribe(listener: CacheDownloadStateListener): () => void {
    this.listeners.push(listener);
    return () => {
      const index: number = this.listeners.indexOf(listener);
      if (index >= 0) {
        this.listeners.splice(index, 1);
      }
    };
  }

  updateBookQueue(bookUrl: string, waitingCount: number, runningIndices: Set<number>,
    pausedIndices: Set<number> = new Set<number>()): void {
    this.updateBook(bookUrl, (current: CacheBookDownloadState): CacheBookDownloadState => {
      const failureMessage: string | null =
        (waitingCount > 0 || runningIndices.size > 0 || pausedIndices.size > 0) ? null : current.failureMessage;
      return this.copyBook(current, waitingCount, runningIndices, pausedIndices, current.failedIndices,
        current.successCount, failureMessage, current.chapterProgress);
    });
  }

  markSuccess(bookUrl: string, chapterIndex: number): void {
    this.updateBook(bookUrl, (current: CacheBookDownloadState): CacheBookDownloadState => {
      return this.copyBook(current, current.waitingCount,
        setWithout(current.runningIndices, chapterIndex),
        setWithout(current.pausedIndices, chapterIndex),
        setWithout(current.failedIndices, chapterIndex),
        current.successCount + 1, null,
        progressWithout(current.chapterProgress, chapterIndex));
    });
  }

  markFailed(bookUrl: string, chapterIndex: number): void {
    this.updateBook(bookUrl, (current: CacheBookDownloadState): CacheBookDownloadState => {
      return this.copyBook(current, current.waitingCount,
        setWithout(current.runningIndices, chapterIndex),
        setWithout(current.pausedIndices, chapterIndex),
        setWith(current.failedIndices, chapterIndex),
        current.successCount, current.failureMessage,
        progressWithout(current.chapterProgress, chapterIndex));
    });
  }

  updateChapterProgress(bookUrl: string, chapterIndex: number, progress: CacheChapterProgress): void {
    this.updateBook(bookUrl, (current: CacheBookDownloadState): CacheBookDownloadState => {
      const chapterProgress: Map<number, CacheChapterProgress> =
        new Map<number, CacheChapterProgress>(current.chapterProgress);
      chapterProgress.set(chapterIndex, progress);
      return this.copyBook(current, current.waitingCount, current.runningIndices, current.pausedIndices,
        current.failedIndices, current.successCount, current.failureMessage, chapterProgress);
    });
  }

  clearChapterProgress(bookUrl: string, chapterIndex: number): void {
    this.updateBook(bookUrl, (current: CacheBookDownloadState): CacheBookDownloadState => {
      return this.copyBook(current, current.waitingCount, current.runningIndices, current.pausedIndices,
        current.failedIndices, current.successCount, current.failureMessage,
        progressWithout(current.chapterProgress, chapterIndex));
    });
  }

  markBookFailed(bookUrl: string, message: string): void {
    this.updateBook(bookUrl, (current: CacheBookDownloadState): CacheBookDownloadState => {
      return this.copyBook(current, 0, new Set<number>(), new Set<number>(), new Set<number>(),
        current.successCount, message, current.chapterProgress);
    });
  }

  clearFailure(bookUrl: string, chapterIndex: number): void {
    this.updateBook(bookUrl, (current: CacheBookDownloadState): CacheBookDownloadState => {
      return this.copyBook(current, current.waitingCount, current.runningIndices, current.pausedIndices,
        setWithout(current.failedIndices, chapterIndex), current.successCount, current.failureMessage,
        current.chapterProgress);
    });
  }

  removeBook(bookUrl: string): void {
    const books: Map<string, CacheBookDownloadState> =
      new Map<string, CacheBookDownloadState>(this.stateValue.books);
    books.delete(bookUrl);
    this.stateValue = this.recalculate(new CacheDownloadState(false, this.stateValue.totalWaiting,
      this.stateValue.totalRunning, this.stateValue.totalPaused, this.stateValue.totalSuccess,
      this.stateValue.totalFailure, books));
    this.emit();
  }

  clear(): void {
    this.stateValue = new CacheDownloadState();
    this.emit();
  }

  clearRuntimeState(): void {
    const failureBooks: Map<string, CacheBookDownloadState> = new Map<string, CacheBookDownloadState>();
    this.stateValue.books.forEach((bookState: CacheBookDownloadState, bookUrl: string) => {
      const cleared: CacheBookDownloadState = this.copyBook(bookState, 0, new Set<number>(),
        bookState.pausedIndices, bookState.failedIndices, 0, bookState.failureMessage,
        new Map<number, CacheChapterProgress>());
      if (cleared.pausedIndices.size > 0 || cleared.failedIndices.size > 0 || cleared.failureMessage !== null) {
        failureBooks.set(bookUrl, cleared);
      }
    });
    this.stateValue = this.recalculate(new CacheDownloadState(false, this.stateValue.totalWaiting,
      this.stateValue.totalRunning, this.stateValue.totalPaused, this.stateValue.totalSuccess,
      this.stateValue.totalFailure, failureBooks));
    this.emit();
  }

  bookState(bookUrl: string): CacheBookDownloadState | null {
    const book: CacheBookDownloadState | undefined = this.stateValue.books.get(bookUrl);
    return book === undefined ? null : book;
  }

  private updateBook(bookUrl: string,
    transform: (current: CacheBookDownloadState) => CacheBookDownloadState): void {
    const current: CacheBookDownloadState =
      this.stateValue.books.get(bookUrl) ?? new CacheBookDownloadState(bookUrl);
    const books: Map<string, CacheBookDownloadState> =
      new Map<string, CacheBookDownloadState>(this.stateValue.books);
    books.set(bookUrl, transform(current));
    this.stateValue = this.recalculate(new CacheDownloadState(false, this.stateValue.totalWaiting,
      this.stateValue.totalRunning, this.stateValue.totalPaused, this.stateValue.totalSuccess,
      this.stateValue.totalFailure, books));
    this.emit();
  }

  private copyBook(current: CacheBookDownloadState, waitingCount: number, runningIndices: Set<number>,
    pausedIndices: Set<number>, failedIndices: Set<number>, successCount: number,
    failureMessage: string | null, chapterProgress: Map<number, CacheChapterProgress>): CacheBookDownloadState {
    return new CacheBookDownloadState(current.bookUrl, waitingCount, runningIndices, pausedIndices,
      failedIndices, successCount, failureMessage, chapterProgress);
  }

  private emit(): void {
    for (const listener of this.listeners) {
      listener(this.stateValue);
    }
  }

  private recalculate(state: CacheDownloadState): CacheDownloadState {
    let totalWaiting: number = 0;
    let totalRunning: number = 0;
    let totalPaused: number = 0;
    let totalFailure: number = 0;
    let totalSuccess: number = 0;
    state.books.forEach((bookState: CacheBookDownloadState) => {
      totalWaiting += bookState.waitingCount;
      totalRunning += bookState.runningIndices.size;
      totalPaused += bookState.pausedIndices.size;
      totalFailure += bookState.failedIndices.size;
      if (bookState.failureMessage !== null) {
        totalFailure++;
      }
      totalSuccess += bookState.successCount;
    });
    return new CacheDownloadState(totalWaiting > totalPaused || totalRunning > 0, totalWaiting,
      totalRunning, totalPaused, totalSuccess, totalFailure, state.books);
  }
}
