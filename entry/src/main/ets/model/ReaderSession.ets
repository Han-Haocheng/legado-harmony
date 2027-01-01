/**
 * 上游 model/ReaderSession.kt（138 行）的 ArkTS 1:1 转写。
 *
 * 对齐口径（model 层 1:1）：事件类型 / ReaderSession 接口 / LegacyReaderSession 的方法名与委托关系逐字对齐。
 * 形态差异（平台边界，登记于 cases/reader-session/README.md 与 docs/known-deviations.md 第四档）：
 *   - 上游 `val state: StateFlow<LegacyReaderSnapshot>` → 当前快照只读属性 + subscribeState 订阅回调（Flow→回调）；
 *     `val events: SharedFlow<ReaderSessionEvent>` → ReaderSessionEventFlow（subscribe 订阅 + tryEmit 投递；
 *     无订阅者即丢弃的语义对齐）。真实 SharedFlow 的缓冲/背压/挂起收集未建模。
 *   - 上游 `LegacyReaderSession : ReadBook.CallBack` 直接委托全局单例 `ReadBook`；本端 ReadBook（2,196 行，D 档）
 *     尚未移植（model 批 M-6 待裁），故把用到的委托面收成 ReaderSessionHost 端口，经构造或
 *     installReaderSessionHost 注入（上游等价物 = 全局 object ReadBook）。
 *   - `LegacyReaderSnapshot` 上游声明在 model/ReadBook.kt:112（随 ReadBook 一起移植）；本端暂随本文件承载，
 *     M-6 ReadBook 落地时从这里 import（或迁至独立文件），不得另立第二份。
 *   - 上游 `data object` / `data class` → 平铺顶层类（与 CacheDownloadModels 的 sealed interface 变体同口径）。
 */
import { Book } from '../data/entities/Book';
import { BookProgress } from '../data/entities/BookProgress';

/** 上游 model/ReadBook.kt:112 的 data class LegacyReaderSnapshot（字段名 / 顺序 / 默认值逐字对齐）。 */
export class LegacyReaderSnapshot {
  readonly bookUrl: string | null;
  readonly bookName: string | null;
  readonly chapterIndex: number;
  readonly chapterPos: number;
  readonly chapterCount: number;
  readonly simulatedChapterCount: number;
  readonly isLocalBook: boolean;

  constructor(bookUrl: string | null = null, bookName: string | null = null, chapterIndex: number = 0,
    chapterPos: number = 0, chapterCount: number = 0, simulatedChapterCount: number = 0,
    isLocalBook: boolean = true) {
    this.bookUrl = bookUrl;
    this.bookName = bookName;
    this.chapterIndex = chapterIndex;
    this.chapterPos = chapterPos;
    this.chapterCount = chapterCount;
    this.simulatedChapterCount = simulatedChapterCount;
    this.isLocalBook = isLocalBook;
  }
}

/** 上游 sealed interface ReaderSessionEvent */
export interface ReaderSessionEvent {
  readonly kind: string;
}

/** 上游 ReaderSessionEvent.StateInvalidated（data object） */
export class ReaderSessionEventStateInvalidated implements ReaderSessionEvent {
  readonly kind: string = 'StateInvalidated';
}

/** 上游 ReaderSessionEvent.ChapterListRequested(val book: Book) */
export class ReaderSessionEventChapterListRequested implements ReaderSessionEvent {
  readonly kind: string = 'ChapterListRequested';
  readonly book: Book;

  constructor(book: Book) {
    this.book = book;
  }
}

/** 上游 ReaderSessionEvent.BookChanged（data object） */
export class ReaderSessionEventBookChanged implements ReaderSessionEvent {
  readonly kind: string = 'BookChanged';
}

/** 上游 ReaderSessionEvent.NewProgressAvailable(val progress: BookProgress) */
export class ReaderSessionEventNewProgressAvailable implements ReaderSessionEvent {
  readonly kind: string = 'NewProgressAvailable';
  readonly progress: BookProgress;

  constructor(progress: BookProgress) {
    this.progress = progress;
  }
}

/** 上游 MutableSharedFlow(replay=0, extraBufferCapacity=16) 在本端事件面的替代（无订阅者即丢弃）。 */
export type ReaderSessionEventListener = (event: ReaderSessionEvent) => void;

export class ReaderSessionEventFlow {
  private subscribers: ReaderSessionEventListener[] = [];
  private dropped: number = 0;

  /** 上游 `events.subscribe` / collect：订阅后续事件，返回取消订阅函数。 */
  subscribe(listener: ReaderSessionEventListener): () => void {
    this.subscribers.push(listener);
    return (): void => {
      const index: number = this.subscribers.indexOf(listener);
      if (index >= 0) {
        this.subscribers.splice(index, 1);
      }
    };
  }

  /** 上游 `_events.tryEmit(event)`：没有订阅者时丢弃（诊断计数见 droppedCount）。 */
  tryEmit(event: ReaderSessionEvent): void {
    if (this.subscribers.length === 0) {
      this.dropped += 1;
      return;
    }
    const current: ReaderSessionEventListener[] = this.subscribers.slice();
    for (const listener of current) {
      listener(event);
    }
  }

  /** 无订阅者时被丢弃的事件数（边界诊断面，供 case 断言「订阅必须早于 attach」）。 */
  droppedCount(): number {
    return this.dropped;
  }
}

/** 上游 ReadBook.CallBack 的端口形态（CallBack 声明在 ReadBook.kt:2186，ReadBook 未移植）。 */
export interface ReaderSessionCallBack {
  upMenuView(): void;

  loadChapterList(book: Book): void;

  notifyBookChanged(): void;

  sureNewProgress(progress: BookProgress): void;
}

/** 上游 LegacyReaderSession 委托到的 ReadBook 面（model/ReadBook.kt 的子集，按调用点逐项对齐）。 */
export interface ReaderSessionHost {
  /** 上游 ReadBook.snapshot.value */
  snapshot(): LegacyReaderSnapshot;

  /** 上游 ReadBook.snapshot（StateFlow）订阅：Flow→回调承载 */
  subscribeSnapshot(listener: (snapshot: LegacyReaderSnapshot) => void): () => void;

  register(callBack: ReaderSessionCallBack): void;

  unregister(callBack: ReaderSessionCallBack): void;

  isCurrentBook(bookUrl: string): boolean;

  openChapter(index: number, position: number): void;

  moveToNextChapter(upContent: boolean): void;

  moveToPrevChapter(upContent: boolean): void;

  updateReadingPosition(position: number): void;
}

class ReaderSessionHostHolder {
  static host: ReaderSessionHost | null = null;
}

/** 组合根注入 ReadBook 端口（上游等价物为全局 object ReadBook；传 null 卸载）。 */
export function installReaderSessionHost(host: ReaderSessionHost | null): void {
  ReaderSessionHostHolder.host = host;
}

/** 上游 interface ReaderSession */
export interface ReaderSession {
  /** 权威会话快照（上游 StateFlow<LegacyReaderSnapshot> 的当前值；订阅走 subscribeState） */
  readonly state: LegacyReaderSnapshot;

  subscribeState(listener: (snapshot: LegacyReaderSnapshot) => void): () => void;

  /** 会话事件流（上游 SharedFlow<ReaderSessionEvent>） */
  readonly events: ReaderSessionEventFlow;

  attach(): void;

  detach(): void;

  isCurrentBook(bookUrl: string): boolean;

  moveToChapter(index: number, position?: number): void;

  nextChapter(): void;

  previousChapter(): void;

  updateViewport(position: number): void;
}

/** 上游 class LegacyReaderSession : ReaderSession, ReadBook.CallBack */
export class LegacyReaderSession implements ReaderSession, ReaderSessionCallBack {
  private readonly host: ReaderSessionHost;
  private readonly eventFlow: ReaderSessionEventFlow = new ReaderSessionEventFlow();

  constructor(host: ReaderSessionHost | null = null) {
    const resolved: ReaderSessionHost | null = host !== null ? host : ReaderSessionHostHolder.host;
    if (resolved === null) {
      throw new Error('ReaderSessionHost is not installed');
    }
    this.host = resolved;
  }

  get state(): LegacyReaderSnapshot {
    return this.host.snapshot();
  }

  subscribeState(listener: (snapshot: LegacyReaderSnapshot) => void): () => void {
    return this.host.subscribeSnapshot(listener);
  }

  get events(): ReaderSessionEventFlow {
    return this.eventFlow;
  }

  attach(): void {
    this.host.register(this);
  }

  detach(): void {
    this.host.unregister(this);
  }

  isCurrentBook(bookUrl: string): boolean {
    return this.host.isCurrentBook(bookUrl);
  }

  moveToChapter(index: number, position: number = 0): void {
    this.host.openChapter(index, position);
  }

  nextChapter(): void {
    this.host.moveToNextChapter(true);
  }

  previousChapter(): void {
    this.host.moveToPrevChapter(true);
  }

  updateViewport(position: number): void {
    this.host.updateReadingPosition(position);
  }

  // --- ReadBook.CallBack → 事件流 ---

  upMenuView(): void {
    this.eventFlow.tryEmit(new ReaderSessionEventStateInvalidated());
  }

  loadChapterList(book: Book): void {
    this.eventFlow.tryEmit(new ReaderSessionEventChapterListRequested(book));
  }

  notifyBookChanged(): void {
    this.eventFlow.tryEmit(new ReaderSessionEventBookChanged());
  }

  sureNewProgress(progress: BookProgress): void {
    this.eventFlow.tryEmit(new ReaderSessionEventNewProgressAvailable(progress));
  }
}
