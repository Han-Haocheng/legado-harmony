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
import { Book } from '../data/entities/Book';
import { BookChapter } from '../data/entities/BookChapter';
import { BookSource } from '../data/entities/BookSource';
import { RssArticle } from '../data/entities/RssArticle';
import { RssSource } from '../data/entities/RssSource';
import { SearchBook } from '../data/entities/SearchBook';
import { CoroutineScope } from './webBook/WebBook';
import { WebBook } from './webBook/WebBook';
import { RelatedBooks } from './webBook/RelatedBooks';
import { Rss } from './rss/Rss';
import { RssParseResult } from './rss/RssParserDefault';
import { RssSortUrl, sortUrls } from './rss/RssSourceExtensions';
import { isWebFile } from '../help/book/BookExtensions';
import { stackTraceStrOf } from '../utils/ThrowableExtensions';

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
    // 上游 tasks.clear()（CompositeCoroutine）：本端用代号失活代替取消（见文件末「C 类」说明）
    Debug.taskGeneration += 1;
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

  // ---------------- 三个 startDebug + 6 个私有解析步骤 ----------------
  //
  // 上游签名 -> 本端方法（ArkTS 不支持同名重载，按参数形态分名，调用点一一对应）：
  //   startDebug(scope, rssSource)        -> startDebugRss(scope, rssSource)
  //   startDebug(scope, rssSource, key)   -> startDebugRssWithKey(scope, rssSource, key)
  //   startDebug(scope, bookSource, key)  -> startDebugBook(scope, bookSource, key)
  //
  // 平台差异（C 类，登记口径）：
  //  - CompositeCoroutine（tasks.add/clear，可 cancel）-> 「代号 generation + 任务自检」：
  //    replaceSession / cancelSession 递增代号，运行中的旧任务在每次写日志前 isAlive 自检并静默退出。
  //    可证范围：会话切换后旧任务不再投递任何事件；失效范围：旧任务不能被真正中断（Promise 无 cancel）。
  //  - 上游 Coroutine.onSuccess/onError -> 直接 await 对应 *Await 实现（同一实现路径，见 WebBook）。
  //  - Rss 无 scope 参数（model/rss/Rss.ets 用构造注入 transport），RSS 两路照当前签名调用。
  //  - 导入方向：上游 Debug <-> WebBook 也是循环依赖，本端同形态（调用时才解引用，模块初始化不触达）。

  private static taskGeneration: number = 0;

  /** 上游 fun startDebug(scope, rssSource): Session（列表页整页解析） */
  static startDebugRss(scope: CoroutineScope, rssSource: RssSource): DebugSession {
    const session: DebugSession = Debug.replaceSession(rssSource.sourceUrl);
    const generation: number = Debug.taskGeneration;
    Debug.log(Debug.debugSource, '︾开始解析');
    Debug.runTask(generation, Debug.rssListDebug(rssSource, generation));
    return session;
  }

  /** 上游 fun startDebug(scope, rssSource, key): Session */
  static startDebugRssWithKey(scope: CoroutineScope, rssSource: RssSource, key: string): DebugSession {
    const session: DebugSession = Debug.replaceSession(rssSource.sourceUrl);
    const generation: number = Debug.taskGeneration;
    Debug.runTask(generation, Debug.rssKeyDebug(rssSource, key, generation));
    return session;
  }

  /** 上游 fun startDebug(scope, bookSource, key): Session */
  static startDebugBook(scope: CoroutineScope, bookSource: BookSource, key: string): DebugSession {
    const session: DebugSession = Debug.replaceSession(bookSource.bookSourceUrl);
    const generation: number = Debug.taskGeneration;
    const sourceUrl: string = bookSource.bookSourceUrl;
    if (Debug.absUrl(key)) {
      const book: Book = new Book();
      book.origin = sourceUrl;
      book.bookUrl = key;
      Debug.log(sourceUrl, '⇒开始访问详情页:' + key);
      Debug.runTask(generation, Debug.infoDebug(scope, bookSource, book, generation));
    } else if (key.indexOf('::') >= 0) {
      const url: string = key.substring(key.indexOf('::') + 2);
      Debug.log(sourceUrl, '⇒开始访问发现页:' + url);
      Debug.runTask(generation, Debug.exploreDebug(scope, bookSource, url, generation));
    } else if (key.startsWith('++')) {
      const url: string = key.substring(2);
      const book: Book = new Book();
      book.origin = sourceUrl;
      book.tocUrl = url;
      Debug.log(sourceUrl, '⇒开始访目录页:' + url);
      Debug.runTask(generation, Debug.tocDebug(scope, bookSource, book, generation));
    } else if (key.startsWith('--')) {
      const url: string = key.substring(2);
      const book: Book = new Book();
      book.origin = sourceUrl;
      Debug.log(sourceUrl, '⇒开始访正文页:' + url);
      const chapter: BookChapter = new BookChapter();
      chapter.title = '调试';
      chapter.url = url;
      Debug.runTask(generation, Debug.contentDebug(scope, bookSource, book, chapter, null, generation));
    } else {
      Debug.log(sourceUrl, '⇒开始搜索关键字:' + key);
      Debug.runTask(generation, Debug.searchDebug(scope, bookSource, key, generation));
    }
    return session;
  }

  // ---------------- RSS 私有步骤 ----------------

  private static async rssListDebug(rssSource: RssSource, generation: number): Promise<void> {
    const log = (msg: string, state: number = 1, showTime: boolean = true): void =>
      Debug.taskLog(generation, msg, state, showTime);
    let sort: RssSortUrl | null = null;
    try {
      const sorts: RssSortUrl[] = sortUrls(rssSource);
      sort = sorts.length > 0 ? sorts[0] : null;
    } catch (error) {
      log(stackTraceStrOf(error), -1);
      return;
    }
    if (sort === null) {
      log('⇒没有可用的分类链接', -1);
      return;
    }
    log('⇒开始解析列表页:' + sort.url);
    try {
      const rss: Rss = new Rss();
      const result: RssParseResult = await rss.getArticles(sort.name, sort.url, rssSource, 1, null);
      await Debug.afterArticles(log, rssSource, result, generation);
    } catch (error) {
      log(stackTraceStrOf(error), -1);
    }
  }

  private static async rssKeyDebug(rssSource: RssSource, key: string, generation: number): Promise<void> {
    const log = (msg: string, state: number = 1, showTime: boolean = true): void =>
      Debug.taskLog(generation, msg, state, showTime);
    const ruleContent: string | null = rssSource.ruleContent;
    if (key.indexOf('@js:') >= 0) {
      if (ruleContent === null || ruleContent.length === 0) {
        log('⇒内容规则为空，默认获取整个网页', 1000);
      } else {
        const article: RssArticle = new RssArticle();
        article.origin = rssSource.sourceUrl;
        article.link = key;
        log('⇒开始解析@js:链接:' + key);
        await Debug.rssContentDebug(article, ruleContent, rssSource, generation);
      }
      return;
    }
    if (key.indexOf('::') >= 0) {
      const name: string = key.substring(0, key.indexOf('::'));
      const url: string = key.substring(key.indexOf('::') + 2);
      log('⇒开始访问分类页:' + url);
      log('︾开始解析分类页');
      await Debug.rssSortDebug(rssSource, name, url, null, generation);
      return;
    }
    if (Debug.absUrl(key)) {
      const articlesRule: string | null = rssSource.ruleArticles;
      const descriptionRule: string | null = rssSource.ruleDescription;
      if (articlesRule !== null && articlesRule.trim().length > 0 &&
        (descriptionRule === null || descriptionRule.trim().length === 0)) {
        if (ruleContent === null || ruleContent.length === 0) {
          log('⇒内容规则为空，默认获取整个网页', 1000);
        } else {
          const article: RssArticle = new RssArticle();
          article.origin = rssSource.sourceUrl;
          article.link = key;
          log('⇒开始访问内容页:' + key);
          await Debug.rssContentDebug(article, ruleContent, rssSource, generation);
        }
      } else {
        log('⇒存在描述规则，不解析内容页');
        log('︽解析完成', 1000);
      }
      return;
    }
    const searchUrl: string | null = rssSource.searchUrl;
    if (searchUrl === null || searchUrl.length === 0) {
      log('⇒搜索URL为空', -1);
      return;
    }
    log('⇒开始搜索关键字:' + key);
    log('︾开始解析搜索页');
    await Debug.rssSortDebug(rssSource, '搜索', searchUrl, key, generation);
  }

  private static async rssSortDebug(rssSource: RssSource, name: string, url: string, key: string | null,
    generation: number): Promise<void> {
    const log = (msg: string, state: number = 1, showTime: boolean = true): void =>
      Debug.taskLog(generation, msg, state, showTime);
    try {
      const rss: Rss = new Rss();
      const result: RssParseResult = await rss.getArticles(name, url, rssSource, 1, key);
      await Debug.afterArticles(log, rssSource, result, generation);
    } catch (error) {
      log(stackTraceStrOf(error), -1);
    }
  }

  private static async afterArticles(log: (msg: string, state?: number, showTime?: boolean) => void,
    rssSource: RssSource,
    result: RssParseResult, generation: number): Promise<void> {
    if (result.articles.length === 0) {
      log('⇒列表页解析成功，为空');
      log('︽解析完成', 1000);
      return;
    }
    const ruleContent: string | null = rssSource.ruleContent;
    const articlesRule: string | null = rssSource.ruleArticles;
    const descriptionRule: string | null = rssSource.ruleDescription;
    if (articlesRule !== null && articlesRule.trim().length > 0 &&
      (descriptionRule === null || descriptionRule.trim().length === 0)) {
      log('︽列表页解析完成');
      log('', 1, false);
      if (ruleContent === null || ruleContent.length === 0) {
        log('⇒内容规则为空，默认获取整个网页', 1000);
      } else {
        await Debug.rssContentDebug(result.articles[0], ruleContent, rssSource, generation);
      }
    } else {
      log('⇒存在描述规则，不解析内容页');
      log('︽解析完成', 1000);
    }
  }

  private static async rssContentDebug(article: RssArticle, ruleContent: string, rssSource: RssSource,
    generation: number): Promise<void> {
    const log = (msg: string, state: number = 1, showTime: boolean = true): void =>
      Debug.taskLog(generation, msg, state, showTime);
    log('︾开始解析内容页');
    try {
      const rss: Rss = new Rss();
      const content: string = await rss.getContent(article, ruleContent, rssSource);
      log(content);
      log('︽内容页解析完成', 1000);
    } catch (error) {
      log(stackTraceStrOf(error), -1);
    }
  }

  // ---------------- 书源私有步骤 ----------------

  private static async exploreDebug(scope: CoroutineScope, bookSource: BookSource, url: string,
    generation: number): Promise<void> {
    const log = (msg: string, state: number = 1, showTime: boolean = true): void =>
      Debug.taskLog(generation, msg, state, showTime);
    log('︾开始解析发现页');
    try {
      const books: SearchBook[] = await WebBook.exploreBookAwait(bookSource, url, 1);
      if (books.length > 0) {
        log('︽发现页解析完成');
        log('', 1, false);
        await Debug.infoDebug(scope, bookSource, books[0].toBook(), generation);
      } else {
        log('︽未获取到书籍', -1);
      }
    } catch (error) {
      log(stackTraceStrOf(error), -1);
    }
  }

  private static async searchDebug(scope: CoroutineScope, bookSource: BookSource, key: string,
    generation: number): Promise<void> {
    const log = (msg: string, state: number = 1, showTime: boolean = true): void =>
      Debug.taskLog(generation, msg, state, showTime);
    log('︾开始解析搜索页');
    try {
      const books: SearchBook[] = await WebBook.searchBookAwait(bookSource, key, 1);
      if (books.length > 0) {
        log('︽搜索页解析完成');
        log('', 1, false);
        await Debug.infoDebug(scope, bookSource, books[0].toBook(), generation);
      } else {
        log('︽未获取到书籍', -1);
      }
    } catch (error) {
      log(stackTraceStrOf(error), -1);
    }
  }

  private static async infoDebug(scope: CoroutineScope, bookSource: BookSource, book: Book,
    generation: number): Promise<void> {
    const log = (msg: string, state: number = 1, showTime: boolean = true): void =>
      Debug.taskLog(generation, msg, state, showTime);
    if (book.tocUrl.trim().length > 0) {
      log('≡已获取目录链接,跳过详情页');
      log('', 1, false);
      await Debug.relatedBooksDebug(scope, bookSource, book, generation);
      return;
    }
    log('︾开始解析详情页');
    try {
      await WebBook.getBookInfoAwait(bookSource, book);
      log('︽详情页解析完成');
      log('', 1, false);
      await Debug.relatedBooksDebug(scope, bookSource, book, generation);
    } catch (error) {
      log(stackTraceStrOf(error), -1);
    }
  }

  private static async relatedBooksDebug(scope: CoroutineScope, bookSource: BookSource, book: Book,
    generation: number): Promise<void> {
    try {
      await RelatedBooks.load(book, bookSource);
    } catch (error) {
      Debug.taskLog(generation, stackTraceStrOf(error), -1, true);
    }
    if (!isWebFile(book)) {
      await Debug.tocDebug(scope, bookSource, book, generation);
    } else {
      Debug.taskLog(generation, '≡文件类书源跳过解析目录', 1000, true);
    }
  }

  private static async tocDebug(scope: CoroutineScope, bookSource: BookSource, book: Book,
    generation: number): Promise<void> {
    const log = (msg: string, state: number = 1, showTime: boolean = true): void =>
      Debug.taskLog(generation, msg, state, showTime);
    log('︾开始解析目录页');
    try {
      const chapters: BookChapter[] = await WebBook.getChapterListAwait(bookSource, book);
      log('︽目录页解析完成');
      log('', 1, false);
      const toc: BookChapter[] = [];
      for (const chapter of chapters) {
        if (!(chapter.isVolume && chapter.url.startsWith(chapter.title))) {
          toc.push(chapter);
        }
      }
      if (toc.length === 0) {
        log('≡没有正文章节', -1);
        return;
      }
      const secondChapter: BookChapter | null = toc.length > 1 ? toc[1] : null;
      const nextChapterUrl: string = secondChapter === null ? toc[0].url : secondChapter.url;
      await Debug.contentDebug(scope, bookSource, book, toc[0], nextChapterUrl, generation);
    } catch (error) {
      log(stackTraceStrOf(error), -1);
    }
  }

  private static async contentDebug(scope: CoroutineScope, bookSource: BookSource, book: Book,
    bookChapter: BookChapter, nextChapterUrl: string | null, generation: number): Promise<void> {
    const log = (msg: string, state: number = 1, showTime: boolean = true): void =>
      Debug.taskLog(generation, msg, state, showTime);
    log('︾开始解析正文页');
    try {
      await WebBook.getContentAwait(bookSource, book, bookChapter, nextChapterUrl, false);
      log('︽正文页解析完成', 1000);
    } catch (error) {
      log(stackTraceStrOf(error), -1);
    }
  }

  // ---------------- 任务登记（CompositeCoroutine 的 C 类替身） ----------------

  private static taskLog(generation: number, msg: string, state: number = 1, showTime: boolean = true): void {
    if (!Debug.isAlive(generation)) {
      return;
    }
    Debug.log(Debug.debugSource, msg, true, false, showTime, state);
  }

  private static isAlive(generation: number): boolean {
    return Debug.taskGeneration === generation && Debug.activeSession !== null;
  }

  private static runTask(generation: number, task: Promise<void>): void {
    task.then(() => {
      // 任务体自己负责写日志；这里只吞掉未捕获异常，避免 unhandled rejection
    }).catch((error: Object) => {
      Debug.taskLog(generation, stackTraceStrOf(error), -1, true);
    });
  }

  /** 上游 isAbsUrl：startsWith("http") */
  private static absUrl(url: string): boolean {
    return url.startsWith('http');
  }
}
