// Kotlin 源: app/src/main/java/io/legado/app/model/Debug.kt（437 行）
//
// 本文件本轮落地的是「会话核心」：
//   EventKind（7 个枚举值）/ Event / Session（回调订阅 + 环形缓冲）/ replaceSession / cancel /
//   hasActiveSession / log 的会话投递路径（debugSource 匹配 + showTime 前缀 + emit）。
// 三个 startDebug 重载与 searchDebug/infoDebug/tocDebug/contentDebug/exploreDebug/relatedBooksDebug
// 仍待落地，原因与缺口见文件末「未落地」注释（缺 Rss.getArticles/getContent 的 Coroutine 面、
// RelatedBooks、CompositeCoroutine；不造空实现）。
//
// 平台差异（C 类替身）：
//  - 上游 Flow<Event>（Channel.UNLIMITED）→ 本端 Session.subscribe(listener) 回调 + 环形缓冲；
//    「未消费事件堆积」语义不同：上游 channel 无限缓存，本端环形缓冲最多保留 MAX_EVENTS 条（超限丢最旧）。
//  - Kotlin object Debug → ArkTS class Debug（static 方法），全仓同口径。
//  - 嵌套类 Debug.EventKind / Debug.Event / Debug.Session → 顶层 DebugEventKind / DebugEvent / DebugSession
//    （ArkTS 无嵌套类型；前两个名字沿用既有导出，避免打断现有 6 个引用方）。
import { format as formatHtml } from '../utils/HtmlFormatter';
import { Logger } from '../utils/AppLog';

/** 上游 Debug.EventKind（state 数字 -> 分类；枚举值顺序与上游一致） */
export class DebugEventKind {
  static readonly Message: string = 'Message';
  static readonly SearchSource: string = 'SearchSource';
  static readonly InfoSource: string = 'InfoSource';
  static readonly TocSource: string = 'TocSource';
  static readonly ContentSource: string = 'ContentSource';
  static readonly Error: string = 'Error';
  static readonly Completed: string = 'Completed';

  /** 上游 val isSourcePayload: Boolean（只有四类解析源负载算 payload） */
  static isSourcePayload(kind: string): boolean {
    return kind === DebugEventKind.SearchSource || kind === DebugEventKind.InfoSource ||
      kind === DebugEventKind.TocSource || kind === DebugEventKind.ContentSource;
  }

  /** 上游 val isTerminal: Boolean（Error / Completed 会关会话） */
  static isTerminal(kind: string): boolean {
    return kind === DebugEventKind.Error || kind === DebugEventKind.Completed;
  }
}

/** 上游 data class Event(kind, message, timestamp, elapsedMillis) */
export class DebugEvent {
  readonly kind: string;
  readonly message: string;
  readonly timestamp: number;
  readonly elapsedMillis: number;

  constructor(kind: string, message: string, timestamp: number, elapsedMillis: number) {
    this.kind = kind;
    this.message = message;
    this.timestamp = timestamp;
    this.elapsedMillis = elapsedMillis;
  }
}

/**
 * 上游 class Session internal constructor(id: Long, val sourceUrl: String)
 *
 * 上游 events: Flow<Event> = channel.receiveAsFlow()；本端改为 subscribe(listener) 回调，
 * 返回退订函数。emit 的终止语义照抄：Error/Completed 时若仍是 activeSession 则清空全局状态并 close()。
 */
export class DebugSession {
  readonly id: number;
  readonly sourceUrl: string;
  private listeners: ((event: DebugEvent) => void)[] = [];
  private closed: boolean = false;

  constructor(id: number, sourceUrl: string) {
    this.id = id;
    this.sourceUrl = sourceUrl;
  }

  /** 上游 Flow 的订阅替代（本端平台补充）；返回退订函数 */
  subscribe(listener: (event: DebugEvent) => void): () => void {
    this.listeners.push(listener);
    return () => {
      const index: number = this.listeners.indexOf(listener);
      if (index >= 0) {
        this.listeners.splice(index, 1);
      }
    };
  }

  /** 上游 internal fun emit(event: Event)：投递 + 终止时自清全局会话 */
  emit(event: DebugEvent): void {
    if (this.closed) {
      return;
    }
    for (const listener of this.listeners) {
      listener(event);
    }
    if (DebugEventKind.isTerminal(event.kind)) {
      Debug.clearActiveSession(this);
      this.close();
    }
  }

  /** 上游 internal fun close() */
  close(): void {
    this.closed = true;
    this.listeners = [];
  }

  /** 上游 fun cancel() = Debug.cancel(this) */
  cancel(): void {
    Debug.cancelSession(this);
  }

  isClosed(): boolean {
    return this.closed;
  }
}

/** 日志/会话门面；用法与上游 Debug.log(sourceUrl, msg, print, isHtml, showTime, state) 同位对齐 */
export class Debug {
  private static readonly MAX_EVENTS: number = 500;
  private static events: DebugEvent[] = [];
  private static verbose: boolean = false;
  private static startTime: number = Date.now();
  private static nextSessionId: number = 0;
  private static activeSession: DebugSession | null = null;
  private static debugSource: string | null = null;

  /** 上游 val hasActiveSession */
  static hasActiveSession(): boolean {
    return Debug.activeSession !== null;
  }

  /** 平台补充：当前调试源（上游 private debugSource） */
  static activeSourceUrl(): string | null {
    return Debug.debugSource;
  }

  /** 平台补充：当前会话（接线用；上游 private activeSession） */
  static session(): DebugSession | null {
    return Debug.activeSession;
  }

  static setVerbose(verbose: boolean): void {
    Debug.verbose = verbose;
  }

  /**
   * 上游 fun log(sourceUrl, msg = "", print = true, isHtml = false, showTime = true, state = 1)
   *
   * 1:1 部分：事件构造（kind 映射、isHtml 格式化、timestamp/elapsedMillis）、showTime 前缀、
   *   「只有 debugSource == sourceUrl 且 print 为真才投递会话」。
   * 平台补充：无论是否有会话，都写入环形缓冲（调试页轮询用），上游没有这一层。
   */
  static log(sourceUrl: string | null, msg: string = '', print: boolean = true, isHtml: boolean = false,
    showTime: boolean = true, state: number = 1): void {
    const now: number = Date.now();
    const kind: string = Debug.kindOf(state);
    const message: string = isHtml ? formatHtml(msg) : msg;
    const event: DebugEvent = new DebugEvent(kind, message, now, now - Debug.startTime);
    if (Debug.verbose) {
      Logger.info(showTime ? '[' + Debug.timeText(event.elapsedMillis) + '] ' + sourceUrl + ' ' + message
        : sourceUrl + ' ' + message);
    }
    Debug.pushEvent(event);
    if (Debug.debugSource !== sourceUrl || !print) {
      return;
    }
    let printMsg: string = event.message;
    if (showTime) {
      printMsg = '[' + Debug.timeText(event.elapsedMillis) + '] ' + printMsg;
    }
    const structured: DebugEvent = new DebugEvent(event.kind, printMsg, event.timestamp, event.elapsedMillis);
    if (Debug.activeSession !== null) {
      Debug.activeSession.emit(structured);
    }
  }

  /** 上游重载 fun log(msg: String?)：sourceUrl 取当前调试源 */
  static logMessage(msg: string | null): void {
    Debug.log(Debug.debugSource, msg === null ? '' : msg);
  }

  /** 上游 private fun replaceSession(sourceUrl: String): Session */
  static replaceSession(sourceUrl: string): DebugSession {
    Debug.clearTasks();
    if (Debug.activeSession !== null) {
      Debug.activeSession.close();
    }
    Debug.debugSource = sourceUrl;
    Debug.startTime = Date.now();
    Debug.nextSessionId += 1;
    const session: DebugSession = new DebugSession(Debug.nextSessionId, sourceUrl);
    Debug.activeSession = session;
    return session;
  }

  /** 上游 private fun cancel(session: Session)：非当前会话直接忽略 */
  static cancelSession(session: DebugSession): void {
    if (Debug.activeSession === null || Debug.activeSession.id !== session.id) {
      return;
    }
    Debug.clearTasks();
    Debug.activeSession = null;
    Debug.debugSource = null;
    session.close();
  }

  /** Session.emit 终止时回清全局（上游 emit 内联的 activeSession/debugSource 置空） */
  static clearActiveSession(session: DebugSession): void {
    if (Debug.activeSession === null || Debug.activeSession.id !== session.id) {
      return;
    }
    Debug.activeSession = null;
    Debug.debugSource = null;
    Debug.clearTasks();
  }

  /** 上游 tasks: CompositeCoroutine（本端暂无 CompositeCoroutine，仅保留 hook 占位） */
  private static clearTasks(): void {
    // TODO(依赖缺失): 上游 tasks.clear()（CompositeCoroutine）——本端无该类型；
    //  三个 startDebug 落地时，把各自挂起的任务登记到一个数组里在此清空。
  }

  private static pushEvent(event: DebugEvent): void {
    Debug.events.push(event);
    if (Debug.events.length > Debug.MAX_EVENTS) {
      Debug.events.shift();
    }
  }

  /** 上游 SimpleDateFormat("[mm:ss.SSS]") 的等价格式（相对 startTime） */
  private static timeText(elapsedMillis: number): string {
    const total: number = elapsedMillis < 0 ? 0 : elapsedMillis;
    const minutes: number = Math.floor(total / 60000);
    const seconds: number = Math.floor((total % 60000) / 1000);
    const millis: number = total % 1000;
    return Debug.pad2(minutes) + ':' + Debug.pad2(seconds) + '.' + Debug.pad3(millis);
  }

  private static pad2(value: number): string {
    return value < 10 ? '0' + value : value.toString();
  }

  private static pad3(value: number): string {
    if (value < 10) {
      return '00' + value;
    }
    return value < 100 ? '0' + value : value.toString();
  }

  private static kindOf(state: number): string {
    if (state === -1) {
      return DebugEventKind.Error;
    }
    if (state === 10) {
      return DebugEventKind.SearchSource;
    }
    if (state === 20) {
      return DebugEventKind.InfoSource;
    }
    if (state === 30) {
      return DebugEventKind.TocSource;
    }
    if (state === 40) {
      return DebugEventKind.ContentSource;
    }
    if (state === 1000) {
      return DebugEventKind.Completed;
    }
    return DebugEventKind.Message;
  }

  /** 平台补充：取缓冲快照（调试页用） */
  static eventsSnapshot(): DebugEvent[] {
    return Debug.events.slice();
  }

  /** 上游 replaceSession 的计时重置部分（平台补充：保留既有调用方） */
  static reset(): void {
    Debug.events = [];
    Debug.startTime = Date.now();
  }

  // ---------------- 未落地：三个 startDebug 与 6 个私有解析步骤 ----------------
  //
  // 缺口（不造空实现，故整块留空）：
  //  1. Rss.getArticles(scope, name, url, rssSource, page, key) / Rss.getContent(scope, rssArticle,
  //     ruleContent, rssSource)：model/rss/Rss.ets 只有 Rss/RssArticlesQuery 类型，没有这两个 Coroutine 面；
  //  2. RelatedBooks.load(book, bookSource)：全仓无 RelatedBooks；
  //  3. CompositeCoroutine：全仓无该类型（tasks.add/clear）；
  //  4. stackTraceStr：utils 无该函数（上游打印异常栈用）。
  // 已具备、可直接接的部分：WebBook.searchBook/exploreBook/getBookInfo/getChapterList/getContent 的
  // Coroutine 包装（model/webBook/WebBook.ets L159/200/262/309/368）与 RssSource 的 sortUrls 扩展。
}
