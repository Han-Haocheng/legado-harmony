// 边界替身：CacheBookModel（与 stubs/io/legado/app/model/CacheBookModel.kt 同语义的最小可脚本化模型）。
import { record } from './probe';

export class CacheBookModel {
  bookSource: any;
  book: any;
  host: any;
  launchable: number[] = [];
  inFlight: Set<number> = new Set<number>();
  pausedSet: Set<number> = new Set<number>();
  paused: boolean = false;
  loading: boolean = false;
  waitingRetry: boolean = false;
  trackedTasks: number = 0;

  constructor(bookSource: any, book: any, host: any) {
    this.bookSource = bookSource;
    this.book = book;
    this.host = host;
    record('model.create:' + book.bookUrl);
  }

  get bookUrl(): string {
    return this.book.bookUrl;
  }

  addRequest(request: any): void {
    record('model.addRequest:' + request.bookUrl + ':' + selectionText(request.selection) + ':' + request.source);
    if (request.source !== 'ReadPreload') {
      this.host.onExplicitBookQueued(this.bookUrl);
    }
    if (this.paused && request.source !== 'ReadPreload') {
      this.paused = false;
      const restored: number[] = Array.from(this.pausedSet).sort((a: number, b: number): number => a - b);
      this.pausedSet.clear();
      for (const idx of restored) {
        this.launchable.push(idx);
      }
    }
    const sel = request.selection;
    if (sel && Array.isArray(sel.range)) {
      // 不适用于产品类；产品 selection 为 ChapterSelection* 实例，按构造字段判定
    }
    if (request.selection instanceof ChapterSelectionRangeCtor) {
      const range = request.selection;
      for (let i = range.start; i <= range.end; i++) {
        this.launchable.push(i);
      }
    } else if (request.selection instanceof ChapterSelectionIndicesCtor) {
      const values: number[] = Array.from(request.selection.values as Set<number>).sort((a: number, b: number): number => a - b);
      for (const idx of values) {
        this.launchable.push(idx);
      }
    } else {
      this.launchable.push(request.selection.index);
    }
    this.loading = false;
    this.host.cacheBookMap.set(this.bookUrl, this);
    this.notifyQueuesChanged();
  }

  private notifyQueuesChanged(): void {
    this.host.emitDownloadingIndices(this.bookUrl, new Set<number>(this.inFlight));
    this.host.stateStore.updateBookQueue(this.bookUrl, this.launchable.length,
      new Set<number>(this.inFlight), new Set<number>(this.pausedSet));
    this.host.onTaskQueuesChanged(this.bookUrl);
  }

  hasLaunchableChapters(): boolean {
    return !this.paused && (this.launchable.length > 0 || this.loading);
  }

  hasRunnableDownloads(): boolean {
    return !this.paused && (this.launchable.length > 0 || this.inFlight.size > 0 || this.loading ||
      this.trackedTasks > 0);
  }

  hasInFlightDownloads(): boolean {
    return this.waitingRetry || (!this.paused && (this.inFlight.size > 0 || this.trackedTasks > 0 || this.loading));
  }

  hasQueuedDownloads(): boolean {
    return this.launchable.length > 0 || this.inFlight.size > 0 || this.pausedSet.size > 0 || this.loading ||
      this.trackedTasks > 0;
  }

  isLoading(): boolean {
    return this.loading;
  }

  isWaitingRetry(): boolean {
    return this.waitingRetry;
  }

  isPaused(): boolean {
    return this.paused;
  }

  isPausedChapter(chapterIndex: number): boolean {
    return this.pausedSet.has(chapterIndex) || (this.paused && this.launchable.indexOf(chapterIndex) >= 0);
  }

  pausedIndices(): Set<number> {
    return new Set<number>(this.pausedSet);
  }

  pausedCount(): number {
    return this.pausedSet.size + (this.paused ? this.launchable.length + this.inFlight.size : 0);
  }

  queueCounts(): any {
    return { first: this.launchable.length, second: this.inFlight.size };
  }

  downloadingIndices(): Set<number> {
    return new Set<number>(this.inFlight);
  }

  diagnostics(): any {
    return {
      waitingChapterCount: this.launchable.length,
      runningChapterCount: this.inFlight.size,
      trackedChapterTaskCount: this.trackedTasks,
      isLoading: this.loading,
      waitingRetry: this.waitingRetry,
    };
  }

  setLoading(): void {
    this.loading = true;
    record('model.setLoading:' + this.bookUrl);
    this.host.onTaskQueuesChanged(this.bookUrl);
  }

  pause(): boolean {
    if (!this.hasQueuedDownloads()) {
      record('model.pause:' + this.bookUrl + ':false');
      return false;
    }
    this.paused = true;
    this.loading = false;
    this.waitingRetry = false;
    for (const idx of this.launchable) {
      this.pausedSet.add(idx);
    }
    this.launchable = [];
    for (const idx of this.inFlight) {
      this.pausedSet.add(idx);
    }
    this.inFlight.clear();
    record('model.pause:' + this.bookUrl + ':true');
    this.host.onTaskQueuesChanged(this.bookUrl);
    return true;
  }

  resume(): boolean {
    if (!this.paused && this.pausedSet.size === 0) {
      record('model.resume:' + this.bookUrl + ':false');
      return false;
    }
    this.paused = false;
    const restored: number[] = Array.from(this.pausedSet).sort((a: number, b: number): number => a - b);
    this.pausedSet.clear();
    for (const idx of restored) {
      this.launchable.push(idx);
    }
    record('model.resume:' + this.bookUrl + ':true');
    this.host.onTaskQueuesChanged(this.bookUrl);
    return true;
  }

  pauseDownload(chapterIndex: number): boolean {
    const pos: number = this.launchable.indexOf(chapterIndex);
    let inQueue = false;
    if (pos >= 0) {
      this.launchable.splice(pos, 1);
      inQueue = true;
    }
    const wasPaused: boolean = this.pausedSet.has(chapterIndex);
    const running: boolean = this.inFlight.delete(chapterIndex);
    if (inQueue || running || wasPaused) {
      this.pausedSet.add(chapterIndex);
      record('model.pauseDownload:' + this.bookUrl + ':' + chapterIndex + ':true');
      this.host.onTaskQueuesChanged(this.bookUrl);
      return true;
    }
    record('model.pauseDownload:' + this.bookUrl + ':' + chapterIndex + ':false');
    return false;
  }

  resumeDownload(chapterIndex: number): boolean {
    if (!this.pausedSet.delete(chapterIndex)) {
      record('model.resumeDownload:' + this.bookUrl + ':' + chapterIndex + ':false');
      return false;
    }
    this.launchable.push(chapterIndex);
    record('model.resumeDownload:' + this.bookUrl + ':' + chapterIndex + ':true');
    this.host.onTaskQueuesChanged(this.bookUrl);
    return true;
  }

  removeDownload(chapterIndex: number): boolean {
    let removed = false;
    const pos: number = this.launchable.indexOf(chapterIndex);
    if (pos >= 0) {
      this.launchable.splice(pos, 1);
      removed = true;
    }
    if (this.inFlight.delete(chapterIndex)) {
      removed = true;
    }
    if (this.pausedSet.delete(chapterIndex)) {
      removed = true;
    }
    record('model.removeDownload:' + this.bookUrl + ':' + chapterIndex + ':' + removed);
    if (removed) {
      this.host.onTaskQueuesChanged(this.bookUrl);
    }
    return removed;
  }

  stop(): void {
    this.paused = true;
    this.loading = false;
    this.waitingRetry = false;
    this.launchable = [];
    this.inFlight.clear();
    this.pausedSet.clear();
    this.trackedTasks = 0;
    record('model.stop:' + this.bookUrl);
  }

  async downloadNext(scope: any, context: any): Promise<void> {
    record('model.download:' + this.bookUrl);
    if (this.launchable.length === 0) {
      if (this.loading) {
        this.loading = false;
        this.host.onTaskQueuesChanged(this.bookUrl);
      }
      return;
    }
    const idx: number = this.launchable.shift() as number;
    this.inFlight.add(idx);
    this.host.emitDownloadingIndices(this.bookUrl, new Set<number>(this.inFlight));
    this.host.stateStore.updateBookQueue(this.bookUrl, this.launchable.length,
      new Set<number>(this.inFlight), new Set<number>(this.pausedSet));
    this.host.onTaskQueuesChanged(this.bookUrl);
    record('model.chapterDone:' + this.bookUrl + ':' + idx);
    const chapter: any = { bookUrl: this.bookUrl, index: idx, title: 'Chapter ' + idx };
    this.host.incrementSuccessCount(this.bookUrl, idx);
    this.host.emitChapterCached(chapter);
    this.inFlight.delete(idx);
    this.host.stateStore.markSuccess(this.bookUrl, idx);
    this.host.onTaskQueuesChanged(this.bookUrl);
  }
}

/** 产品 ChapterSelection 变体构造器（由 scenarios 在加载产品模块后注入） */
export let ChapterSelectionRangeCtor: any = null;
export let ChapterSelectionIndicesCtor: any = null;
export function setSelectionCtors(rangeCtor: any, indicesCtor: any, singleCtor: any): void {
  ChapterSelectionRangeCtor = rangeCtor;
  ChapterSelectionIndicesCtor = indicesCtor;
  void singleCtor;
}

function selectionText(selection: any): string {
  if (!ChapterSelectionRangeCtor) {
    // 兜底：按实例是否存在 range 字段
  }
  if (selection instanceof ChapterSelectionRangeCtor) {
    return 'Range(' + selection.start + '..' + selection.end + ')';
  }
  if (selection instanceof ChapterSelectionIndicesCtor) {
    const values: number[] = Array.from(selection.values as Set<number>).sort((a: number, b: number): number => a - b);
    return 'Indices([' + values.join(',') + '])';
  }
  return 'Single(' + selection.index + ')';
}
