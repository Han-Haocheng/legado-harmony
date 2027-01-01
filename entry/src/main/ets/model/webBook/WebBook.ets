/**
 * WebBook —— 上游 model/webBook/WebBook.kt（509 行）的产品侧落地。
 *
 * 上游是 object（单例门面）：把「书源 + 规则引擎 + 四个阶段解析类」串成
 * 搜索 / 发现 / 详情 / 目录 / 正文 / 精准搜索 六条主路径，每条路径都是一对
 * 「协程包装（返回 Coroutine<T>）+ await 实现（suspend）」。
 * 本文件按同样的方法集合、参数顺序与默认值落形状；写法差异见「平台投影」，依赖缺口见「未移植」。
 *
 * 已可用的依赖：
 *  - model/analyzeRule/AnalyzeRule.ets 的 RuleData（上游 model/analyzeRule/RuleData.kt）
 *  - data/entities/{Book, BookChapter, BookSource, BookSourcePart, SearchBook}.ets
 *  - help/book/BookExtensions.ets 的 addType
 *  - service/localBook/import/Models.ets 的 NoStackTraceException
 *
 * 未移植（方法体显式抛错，不返回空、不造假成功）：
 *  - model/analyzeRule/AnalyzeUrl.ets 只有「建请求」（forSearch / forUrl -> UrlRequest），没有上游的
 *    getStrResponseAwait（响应构造）与 evalJS（规则 JS 求值，#276 起经 AnalyzeUrl.evalJS 真实求值）；
 *    WebBook 的每条网络路径都压在它上面。
 *  - model/webBook/{BookList,BookInfo,BookChapterList,BookContent}.kt（四个阶段解析类）没有上游同名落点；
 *    产品侧同职责目前由 service/source/schedule/SourceScheduler.ets 以 L1a 裁剪形态承担（不是 1:1 对象），
 *    本文件**不**透传它（那会把自己的语义换成裁剪语义，且调用点看不出差异）。
 *  - model/Debug.kt（调试面板日志）：checkRedirect 与 getContentAwait 的日志点无落点。
 *  - utils/AppLog.put（日志落库）：runPreUpdateJs 的失败日志无落点（产品 utils/AppLog.ets 只有 hilog 门面）。
 *  - Book 的 infoHtml / tocHtml（上游 @Ignore 内存字段）：本端 Book 没有这两个字段，所以
 *    getBookInfoAwait 的 infoHtml 分支、getChapterListAwait / getContentAwait 的 tocHtml 分支在本端不可达。
 *  - BookSourcePart.getBookSource()：preciseSearch 的「视图 -> 实体」取源步骤无落点。
 *
 * 就地展开的小依赖（上游 help 层函数，等对应文件落地后改 import，届时删掉本文件的私有实现）：
 *  - help/book/BookExtensions.removeAllBookType（一行位运算）
 *  - help/source/BookSourceExtensions.getBookType（5 分支映射；BookSourceType 取值以字面量对应，见方法注释）
 *
 * 平台投影（写法差异，不是语义差异）：
 *  - Coroutine<ArrayList<T>> -> Coroutine<T[]>
 *  - CoroutineScope / CoroutineContext / Semaphore -> 空壳类，只作参数占位（本端没有协程调度器）
 *  - Pair<A, B> -> 具名结果类（ResolvedExploreResult / PreciseSearchResult），与 domain/usecase 的同一约定
 *  - Result<T> -> 直接抛错（上游调用点都是 getOrThrow，见 domain/usecase/GetChapterContentUseCase.ets 的同一口径）
 *  - Flow / 事件流：上游本类没有 Flow 返回，无需投影
 */
import { Book, ReadConfig } from '../../data/entities/Book';
import { BookChapter } from '../../data/entities/BookChapter';
import { BookSource } from '../../data/entities/BookSource';
import { BookSourcePart } from '../../data/entities/BookSourcePart';
import { SearchBook } from '../../data/entities/SearchBook';
import { BookType } from '../../constant/BookType';
import { addType } from '../../help/book/BookExtensions';
import { StrResponse } from '../../help/http/StrResponse';
import { AnalyzeRule } from '../analyzeRule/AnalyzeRule';
import { RuleData } from '../analyzeRule/RuleData';
import { NoStackTraceException } from '../../service/localBook/import/Models';
import { AnalyzeUrl } from '../analyzeRule/AnalyzeUrl';
import { Debug } from '../Debug';
import { BookList } from './BookList';
import { BookInfo } from './BookInfo';
import { BookChapterList } from './BookChapterList';
import { BookContent } from './BookContent';

/** 上游 kotlinx.coroutines.CoroutineStart 的投影：只保留取值形状，调度语义见 Coroutine 的说明 */
export class CoroutineStart {
  static readonly DEFAULT: string = 'DEFAULT';
  static readonly LAZY: string = 'LAZY';
}

/** 上游 CoroutineScope 的投影：本端没有作用域，只作参数占位（不参与执行） */
export class CoroutineScope {
  readonly name: string;

  constructor(name: string = '') {
    this.name = name;
  }
}

/** 上游 CoroutineContext 的投影（Dispatchers.IO / Dispatchers.Main 见下方两个常量） */
export class CoroutineContext {
  readonly name: string;

  constructor(name: string = '') {
    this.name = name;
  }
}

/** 上游 kotlinx.coroutines.sync.Semaphore 的投影：只作参数透传，本类不消费 */
export class Semaphore {
  readonly permits: number;

  constructor(permits: number) {
    this.permits = permits;
  }
}

export const DISPATCHER_IO: CoroutineContext = new CoroutineContext('Dispatchers.IO');
export const DISPATCHER_MAIN: CoroutineContext = new CoroutineContext('Dispatchers.Main');

/**
 * 上游 help/coroutine/Coroutine.kt 的 Coroutine<T> 投影（与 model/cache/CacheDownloadRepository.ets
 * 的 CacheTask 同一口径：一个惰性 Promise 句柄）。
 *
 * 语义对齐上游被 WebBook 用到的部分：await() 取结果、任务体只跑一次、LAZY 到 start()/await() 才执行。
 * 差异：上游 CoroutineStart.DEFAULT 会在传入的 context 上**立即启动**；本端统一惰性，避免没人消费的
 * Promise 产生未处理拒绝（本端没有结构化并发的取消语义）。startMode 只保留形状，供调用方判断。
 */
export class Coroutine<T> {
  private readonly block: () => Promise<T>;
  readonly startMode: string;
  private started: Promise<T> | null = null;

  constructor(block: () => Promise<T>, start: string = CoroutineStart.DEFAULT) {
    this.block = block;
    this.startMode = start;
  }

  /** 上游 Coroutine.start()：首次调用才执行任务体 */
  start(): Promise<T> {
    return this.await();
  }

  /** 上游 Coroutine.await()：复用同一结果，任务体只执行一次 */
  await(): Promise<T> {
    if (this.started === null) {
      this.started = this.block();
    }
    return this.started;
  }
}

/** 上游 exploreBookWithResolvedUrl 的返回 Pair<String, ArrayList<SearchBook>>（ArkTS 没有 Pair，用具名字段） */
export class ResolvedExploreResult {
  readonly url: string;
  readonly books: SearchBook[];

  constructor(url: string, books: SearchBook[]) {
    this.url = url;
    this.books = books;
  }
}

/** 上游 preciseSearch 的返回 Pair<Book, BookSource> */
export class PreciseSearchResult {
  readonly book: Book;
  readonly source: BookSource;

  constructor(book: Book, source: BookSource) {
    this.book = book;
    this.source = source;
  }
}

/** 上游 searchBookAwait 的 filter: ((name, author, kind) -> Boolean)? */
export type SearchBookFilter = (name: string, author: string, kind: string | null) => boolean;

/** 上游 searchBookAwait 的 shouldBreak: ((size: Int) -> Boolean)? */
export type SearchShouldBreak = (size: number) => boolean;

/** 上游 object WebBook */
export class WebBook {
  // ---------------- 搜索 ----------------

  /**
   * 上游 fun searchBook(scope, bookSource, key, page = 1, context = Dispatchers.IO,
   *   start = CoroutineStart.DEFAULT, executeContext = Dispatchers.Main): Coroutine<ArrayList<SearchBook>>
   */
  static searchBook(scope: CoroutineScope, bookSource: BookSource, key: string, page: number = 1,
    context: CoroutineContext = DISPATCHER_IO, start: string = CoroutineStart.DEFAULT,
    executeContext: CoroutineContext = DISPATCHER_MAIN): Coroutine<SearchBook[]> {
    return new Coroutine<SearchBook[]>(() => WebBook.searchBookAwait(bookSource, key, page), start);
  }

  /**
   * 上游 suspend fun searchBookAwait(bookSource, key, page = 1, filter = null, shouldBreak = null)。
   *
   * 已落地：RuleData() -> AnalyzeUrl.create(searchUrl, key, page, bookSource.bookSourceUrl, bookSource, ruleData)
 * （searchUrl 的 @js:/<js>/{{js}}/UrlOption.js 已由 buildRequest 真实求值，#276）
   *  -> getStrResponseAwait -> loginCheckJs（非空时显式抛，见 fetchStrResponse）-> checkRedirect
   *  -> BookList.analyzeBookList(...)。isRedirect 恒 false（Response.networkResponse 平台边界，见方法内注释）。
   * 上游顺序（保留备查）：searchUrl 为空 -> NoStackTraceException("搜索url不能为空")；
   *  RuleData() -> AnalyzeUrl(mUrl=searchUrl, key, page, baseUrl=bookSource.bookSourceUrl, source,
   *  ruleData, coroutineContext) -> getStrResponseAwait() -> loginCheckJs 非空时 evalJS(checkJs, res)
   *  -> checkRedirect(bookSource, res) -> BookList.analyzeBookList(bookSource, ruleData, analyzeUrl,
   *  baseUrl = res.url, body = res.body, isSearch = true,
   *  isRedirect = res.raw.priorResponse?.isRedirect == true, filter, shouldBreak)。
   * 不返回空列表：BookSourceCheckRepository 会把空列表读成「搜索失效」，那是假结论。
   */
  static async searchBookAwait(bookSource: BookSource, key: string, page: number | null = 1,
    filter: SearchBookFilter | null = null, shouldBreak: SearchShouldBreak | null = null): Promise<SearchBook[]> {
    const searchUrl: string | null = bookSource.searchUrl;
    if (searchUrl === null || searchUrl.trim().length === 0) {
      throw new NoStackTraceException('搜索url不能为空');
    }
    const ruleData: RuleData = new RuleData();
    const analyzeUrl: AnalyzeUrl = AnalyzeUrl.create(searchUrl, key, page, bookSource.bookSourceUrl,
      bookSource, ruleData);
    const res: StrResponse = await WebBook.fetchStrResponse(bookSource, analyzeUrl);
    // isRedirect：上游看 res.raw.priorResponse?.isRedirect；本端 Response.networkResponse 恒为 null（平台差异），
    // 重定向跟随由 help/http 引擎在底层完成，翻库语义与「无 priorResponse」一致 → false。
    return BookList.analyzeBookList(bookSource, ruleData, analyzeUrl, res.url(), res.body, true, false,
      filter, shouldBreak);
  }

  // ---------------- 发现 ----------------

  /**
   * 上游 fun exploreBook(scope, bookSource, url, page = 1, context = Dispatchers.IO): Coroutine<List<SearchBook>>
   */
  static exploreBook(scope: CoroutineScope, bookSource: BookSource, url: string, page: number | null = 1,
    context: CoroutineContext = DISPATCHER_IO): Coroutine<SearchBook[]> {
    return new Coroutine<SearchBook[]>(() => WebBook.exploreBookAwait(bookSource, url, page), CoroutineStart.DEFAULT);
  }

  /**
   * 上游 suspend fun exploreBookAwait(bookSource, url, page = 1, ruleData = RuleData(), key = null,
   *   isSearch = false)。
   *
   * 已落地：AnalyzeUrl.create(...) -> getStrResponseAwait() -> loginCheckJs（非空时显式抛，见 fetchStrResponse）
   *  -> checkRedirect -> listRuleData（is RuleData -> ruleData；Book/其它 -> new RuleData()）
   *  -> BookList.analyzeBookList(..., isSearch)。
   */
  static async exploreBookAwait(bookSource: BookSource, url: string, page: number | null = 1,
    ruleData: RuleData | Book = new RuleData(), key: string | null = null,
    isSearch: boolean = false): Promise<SearchBook[]> {
    const analyzeUrl: AnalyzeUrl = AnalyzeUrl.create(url, key, page, bookSource.bookSourceUrl, bookSource, null);
    const res: StrResponse = await WebBook.fetchStrResponse(bookSource, analyzeUrl);
    // 上游 when (ruleData) { is RuleData -> ruleData; is Book -> RuleData(); else -> RuleData() }
    const listRuleData: RuleData = ruleData instanceof RuleData ? ruleData : new RuleData();
    return BookList.analyzeBookList(bookSource, listRuleData, analyzeUrl, res.url(), res.body, isSearch, false);
  }

  /** 上游 suspend fun exploreBookSuspend(...)：直接转 exploreBookAwait（参数顺序一致） */
  static exploreBookSuspend(bookSource: BookSource, url: string, page: number | null = 1,
    ruleData: RuleData | Book = new RuleData(), key: string | null = null,
    isSearch: boolean = false): Promise<SearchBook[]> {
    return WebBook.exploreBookAwait(bookSource, url, page, ruleData, key, isSearch);
  }

  /**
   * 上游 suspend fun exploreBookWithResolvedUrl(bookSource, url, page = 1, ruleData = RuleData()):
   *   Pair<String, ArrayList<SearchBook>> —— 与 exploreBookAwait 同一路径，额外把响应最终地址带出来。
   *
   * 已落地：AnalyzeUrl.create(...) -> getStrResponseAwait -> loginCheckJs -> checkRedirect
   *  -> resolvedUrl = res.url() -> BookList.analyzeBookList(isSearch = false)；
   *  listRuleData：RuleData 直传，Book/其它 -> new RuleData()（与上游 when 一致）。
   */
  static async exploreBookWithResolvedUrl(bookSource: BookSource, url: string, page: number | null = 1,
    ruleData: RuleData | Book = new RuleData()): Promise<ResolvedExploreResult> {
    const analyzeUrl: AnalyzeUrl = AnalyzeUrl.create(url, null, page, bookSource.bookSourceUrl, bookSource, null);
    const res: StrResponse = await WebBook.fetchStrResponse(bookSource, analyzeUrl);
    const resolvedUrl: string = res.url();
    const listRuleData: RuleData = ruleData instanceof RuleData ? ruleData : new RuleData();
    const books: SearchBook[] = await BookList.analyzeBookList(bookSource, listRuleData, analyzeUrl,
      res.url(), res.body, false, false);
    return new ResolvedExploreResult(resolvedUrl, books);
  }

  /** 上游 suspend fun exploreBookWithRuleData(bookSource, url, page = 1): ArrayList<SearchBook>（固定 isSearch = false） */
  static async exploreBookWithRuleData(bookSource: BookSource, url: string, page: number | null = 1): Promise<SearchBook[]> {
    const ruleData: RuleData = new RuleData();
    const analyzeUrl: AnalyzeUrl = AnalyzeUrl.create(url, null, page, bookSource.bookSourceUrl, bookSource, null);
    const res: StrResponse = await WebBook.fetchStrResponse(bookSource, analyzeUrl);
    return BookList.analyzeBookList(bookSource, ruleData, analyzeUrl, res.url(), res.body, false, false);
  }

  // ---------------- 书籍信息 ----------------

  /**
   * 上游 fun getBookInfo(scope, bookSource, book, context = Dispatchers.IO, canReName = true): Coroutine<Book>
   */
  static getBookInfo(scope: CoroutineScope, bookSource: BookSource, book: Book,
    context: CoroutineContext = DISPATCHER_IO, canReName: boolean = true): Coroutine<Book> {
    return new Coroutine<Book>(() => WebBook.getBookInfoAwait(bookSource, book, canReName), CoroutineStart.DEFAULT);
  }

  /**
   * 上游 suspend fun getBookInfoAwait(bookSource, book, canReName = true): Book
   *
   * 已落地：书源类型位归一（上游 book.removeAllBookType(); book.addType(bookSource.getBookType())，
   * 受 book.config.fixedType 保护）。
   * 已落地：
   *  - Book.infoHtml 非空 -> BookInfo.analyzeBookInfo(baseUrl = book.bookUrl, redirectUrl = book.bookUrl,
   *    body = book.infoHtml)；
   *  - else -> AnalyzeUrl.create(book.bookUrl, baseUrl = bookSource.bookSourceUrl) -> getStrResponseAwait
   *    -> loginCheckJs -> checkRedirect -> BookInfo.analyzeBookInfo(baseUrl = book.bookUrl,
   *    redirectUrl = res.url(), body = res.body)。
   * 仍缺：loginCheckJs 非空时显式抛（source-scope JS），见 fetchStrResponse。
   * 上游 else 分支顺序：AnalyzeUrl(mUrl=book.bookUrl, baseUrl=bookSource.bookSourceUrl, source,
   *  ruleData=book) -> getStrResponseAwait() -> loginCheckJs -> checkRedirect
   *  -> BookInfo.analyzeBookInfo(bookSource, book, baseUrl=book.bookUrl, redirectUrl=res.url,
   *  body=res.body, canReName)。canReName 透传给 BookInfo，未落地故当前未使用。
   */
  static async getBookInfoAwait(bookSource: BookSource, book: Book, canReName: boolean = true): Promise<Book> {
    const config: ReadConfig = WebBook.readConfigOf(book);
    if (!config.fixedType) {
      WebBook.removeAllBookType(book);
      addType(book, WebBook.getBookType(bookSource));
    }
    const infoHtml: string | null = book.infoHtml;
    if (infoHtml !== null && infoHtml.length > 0) {
      // 上游 Book.infoHtml 非空分支：直接用缓存的详情页 HTML，省一次请求
      await BookInfo.analyzeBookInfo(bookSource, book, book.bookUrl, book.bookUrl, infoHtml, canReName);
    } else {
      const analyzeUrl: AnalyzeUrl = AnalyzeUrl.create(book.bookUrl, null, null, bookSource.bookSourceUrl,
        bookSource, null);
      const res: StrResponse = await WebBook.fetchStrResponse(bookSource, analyzeUrl);
      await BookInfo.analyzeBookInfo(bookSource, book, book.bookUrl, res.url(), res.body, canReName);
    }
    return book;
  }

  // ---------------- 目录 ----------------

  /**
   * 上游 fun getChapterList(scope, bookSource, book, runPerJs = false, context = Dispatchers.IO):
   *   Coroutine<List<BookChapter>> —— 任务体是 getChapterListAwait(...).getOrThrow()，故失败即抛。
   */
  static getChapterList(scope: CoroutineScope, bookSource: BookSource, book: Book, runPerJs: boolean = false,
    context: CoroutineContext = DISPATCHER_IO): Coroutine<BookChapter[]> {
    return new Coroutine<BookChapter[]>(
      () => WebBook.getChapterListAwait(bookSource, book, runPerJs), CoroutineStart.DEFAULT);
  }

  /**
   * 上游 suspend fun runPreUpdateJs(bookSource, book): Result<Unit> —— 执行 TocRule.preUpdateJs。
   *
   * 已落地：ruleToc 为空或 preUpdateJs 空白时直接返回（上游 runCatching 成功）；
   * 非空时 AnalyzeRule(book, bookSource, true).evalJS(preUpdateJs) 真实求值（#276，本文件
   * 没有协程上下文，对应上游 setCoroutineContext 缺位——preUpdateJs 里不能用协程相关 API）。
   * 上游 onFailure 只做 AppLog.put 并返回成功（Result<Unit>），本端按仓库约定「失败即抛」
   * （调用点只有 getOrThrow），语义不变。
   */
  static async runPreUpdateJs(bookSource: BookSource, book: Book): Promise<void> {
    const tocRule = bookSource.ruleToc;
    const preUpdateJs: string | null = tocRule === null ? null : tocRule.preUpdateJs;
    if (preUpdateJs === null || preUpdateJs.trim().length === 0) {
      return;
    }
    const analyzer = AnalyzeRule.withSource(new RuleData(), bookSource, book);
    analyzer.evalJS(preUpdateJs, null);
  }

  /**
   * 上游 suspend fun getChapterListAwait(bookSource, book, runPerJs = false): Result<List<BookChapter>>。
   *
   * 已落地：书源类型位归一、runPerJs 时先跑 preUpdateJs（失败即抛，对应上游 getOrThrow）。
   * 已落地：bookUrl == tocUrl 且 tocHtml 非空 -> 直接解析缓存；否则
   *  AnalyzeUrl.create(tocUrl, baseUrl=bookUrl) -> getStrResponseAwait -> loginCheckJs -> checkRedirect
   *  -> BookChapterList.analyzeChapterList。
   * 返回类型投影：上游 Result<List<BookChapter>>，本端失败即抛（同 runPreUpdateJs）。
   */
  static async getChapterListAwait(bookSource: BookSource, book: Book, runPerJs: boolean = false): Promise<BookChapter[]> {
    const config: ReadConfig = WebBook.readConfigOf(book);
    if (!config.fixedType) {
      WebBook.removeAllBookType(book);
      addType(book, WebBook.getBookType(bookSource));
    }
    if (runPerJs) {
      await WebBook.runPreUpdateJs(bookSource, book);
    }
    if (book.bookUrl === book.tocUrl && book.tocHtml !== null && book.tocHtml.length > 0) {
      // 上游 Book.tocHtml 非空分支：详情页就是目录页，直接用缓存 HTML
      return BookChapterList.analyzeChapterList(bookSource, book, book.tocUrl, book.tocUrl, book.tocHtml);
    }
    const analyzeUrl: AnalyzeUrl = AnalyzeUrl.create(book.tocUrl, null, null, book.bookUrl, bookSource, null);
    const res: StrResponse = await WebBook.fetchStrResponse(bookSource, analyzeUrl);
    return BookChapterList.analyzeChapterList(bookSource, book, book.tocUrl, res.url(), res.body);
  }

  // ---------------- 章节内容 ----------------

  /**
   * 上游 fun getContent(scope, bookSource, book, bookChapter, nextChapterUrl = null, needSave = true,
   *   context = Dispatchers.IO, start = CoroutineStart.DEFAULT, executeContext = Dispatchers.Main,
   *   semaphore = null): Coroutine<String>
   */
  static getContent(scope: CoroutineScope, bookSource: BookSource, book: Book, bookChapter: BookChapter,
    nextChapterUrl: string | null = null, needSave: boolean = true,
    context: CoroutineContext = DISPATCHER_IO, start: string = CoroutineStart.DEFAULT,
    executeContext: CoroutineContext = DISPATCHER_MAIN, semaphore: Semaphore | null = null): Coroutine<string> {
    return new Coroutine<string>(
      () => WebBook.getContentAwait(bookSource, book, bookChapter, nextChapterUrl, needSave), start);
  }

  /**
   * 上游 suspend fun getContentAwait(bookSource, book, bookChapter, nextChapterUrl = null,
   *   needSave = true): String
   *
   * 已落地的两条早退分支（与上游逐字同序）：
   *  1. ContentRule.content 为空 -> 记一条调试日志后返回 bookChapter.url（上游 Debug.log，日志无落点）；
   *  2. 卷名章节（isVolume 且 url 以 title 开头）-> 返回 bookChapter.tag ?: ""（同样有 Debug.log）。
   * 已落地：两条早退分支 + Book.tocHtml 分支（url == bookUrl 且 tocHtml 非空）+ else 分支
   *  （AnalyzeUrl.create(chapter.getAbsoluteURL(), baseUrl=tocUrl) -> getStrResponseAwait(webJs, sourceRegex)
   *  -> loginCheckJs -> checkRedirect -> BookContent.analyzeContent）。
   * 仍缺：ContentRule.webJs / sourceRegex 非空时 getStrResponseAwait 显式抛（WebView 未移植）；
   *  loginCheckJs 非空时显式抛（source-scope JS 未移植）。
   */
  static async getContentAwait(bookSource: BookSource, book: Book, bookChapter: BookChapter,
    nextChapterUrl: string | null = null, needSave: boolean = true): Promise<string> {
    const contentRule = bookSource.getContentRule();
    const contentRuleText: string | null = contentRule.content;
    if (contentRuleText === null || contentRuleText.length === 0) {
      Debug.log(bookSource.bookSourceUrl, '⇒正文规则为空,使用章节链接:' + bookChapter.url);
      return bookChapter.url;
    }
    if (bookChapter.isVolume && bookChapter.url.startsWith(bookChapter.title)) {
      Debug.log(bookSource.bookSourceUrl, '⇒一级目录正文不解析规则');
      return bookChapter.tag === null ? '' : bookChapter.tag;
    }
    const absoluteUrl: string = bookChapter.getAbsoluteURL();
    if (bookChapter.url === book.bookUrl && book.tocHtml !== null && book.tocHtml.length > 0) {
      // 上游 Book.tocHtml 分支：章节页就是详情页，直接解析缓存 HTML
      return BookContent.analyzeContent(bookSource, book, bookChapter, absoluteUrl, absoluteUrl,
        book.tocHtml, nextChapterUrl, needSave);
    }
    const analyzeUrl: AnalyzeUrl = AnalyzeUrl.create(absoluteUrl, null, null, book.tocUrl, bookSource, null,
      bookChapter);
    const res: StrResponse = await WebBook.fetchStrResponse(bookSource, analyzeUrl, contentRule.webJs,
      contentRule.sourceRegex);
    return BookContent.analyzeContent(bookSource, book, bookChapter, absoluteUrl, res.url(), res.body,
      nextChapterUrl, needSave);
  }

  // ---------------- 精准搜索 ----------------

  /**
   * 上游 fun preciseSearch(scope, bookSourceParts: List<BookSourcePart>, name, author,
   *   context = Dispatchers.IO, semaphore = null): Coroutine<Pair<Book, BookSource>>
   *
   * TODO(依赖缺失): BookSourcePart.getBookSource()（视图 -> 实体的取源方法）。上游循环里
   *  val source = s.getBookSource() ?: continue，取不到就换下一个源；本端无该入口，故对非空列表显式抛错。
   * 空列表的失败文案与上游一致：NoStackTraceException("没有搜索到<name>author")。
   */
  static preciseSearch(scope: CoroutineScope, bookSourceParts: BookSourcePart[], name: string, author: string,
    context: CoroutineContext = DISPATCHER_IO, semaphore: Semaphore | null = null): Coroutine<PreciseSearchResult> {
    return new Coroutine<PreciseSearchResult>(async () => {
      if (bookSourceParts.length > 0) {
        throw new Error('WebBook.preciseSearch: BookSourcePart.getBookSource 尚未移植');
      }
      throw new NoStackTraceException('没有搜索到<' + name + '>' + author);
    }, CoroutineStart.DEFAULT);
  }

  /**
   * 上游 suspend fun preciseSearchAwait(bookSource, name, author): Result<Book>。
   *
   * 已落地：过滤条件（name/author 全等 + 命中即停）、取首条 toBook()、未命中抛错（文案逐字）。
   * 失败来自下游 searchBookAwait（依赖缺失），故本端这条路径现在一定抛错，但分支逻辑与上游一致。
   * 返回类型投影：上游 Result<Book>，本端失败即抛（调用点只有 getOrNull）。
   */
  static async preciseSearchAwait(bookSource: BookSource, name: string, author: string): Promise<Book> {
    const books: SearchBook[] = await WebBook.searchBookAwait(bookSource, name, 1,
      (fName: string, fAuthor: string, kind: string | null) => fName === name && fAuthor === author,
      (size: number) => size > 0);
    if (books.length > 0) {
      return books[0].toBook();
    }
    throw new NoStackTraceException('未搜索到 ' + name + '(' + author + ') 书籍');
  }

  // ---------------- 检测重定向 ----------------

  /**
   * 上游 private fun checkRedirect(bookSource: BookSource, response: StrResponse)：只写 Debug 日志，不改数据。
   *
   * TODO(依赖缺失): model/Debug.log 与 okhttp Response.priorResponse。平台边界：本端
   * help/http/Response.ets 的 networkResponse 恒为 null（@ohos.net.http 不回传重定向链，见其文件头），
   * 因此 priorResponse 链不可读；model/Debug 也没有落点。上游三条日志在本端一条都落不了，
   * 保留空实现是为了让未来接入响应层时的调用点已经就位（这是日志，不是数据语义）。
   */
  /**
   * 上游每处响应取用的公共收尾：getStrResponseAwait(jsStr, sourceRegex) -> loginCheckJs -> checkRedirect。
   * #276：loginCheckJs 非空时按上游（WebBook.kt:73-76）evalJS(checkJs, res) 重算响应；
   * evalJS 返回非 StrResponse 时上游按 ClassCastException 抛 —— 本端同样抛错（文案带类型）。
   * java.getString 系（宿主桥 E 类回调）在求值里不可用：JS 宿主回调会在主线程阻塞等待自身，
   * 显式 L3 报错，不静默跳过（否则「已登录/未登录」判断会被无声绕过）。
   */
  private static async fetchStrResponse(bookSource: BookSource, analyzeUrl: AnalyzeUrl,
    jsStr: string | null = null, sourceRegex: string | null = null): Promise<StrResponse> {
    const res: StrResponse = await analyzeUrl.getStrResponseAwait(jsStr, sourceRegex);
    const checkJs: string | null = bookSource.loginCheckJs;
    if (checkJs !== null && checkJs.trim().length > 0) {
      const evaluated: Object | null = analyzeUrl.evalJS(checkJs, res.body === null ? '' : res.body);
      const text: string = evaluated === null ? '' : String(evaluated);
      throw new Error('WebBook.fetchStrResponse: loginCheckJs 已求值（#276），响应重算为 StrResponse 的 '
        + 'ArkTS 宿主面未移植；上游 WebBook.kt:73-76 的 as StrResponse 转型本端不可构造，'
        + '求值结果: ' + (text.length > 160 ? text.substring(0, 160) + '…' : text));
    }
    WebBook.checkRedirect(bookSource, res);
    return res;
  }

  private static checkRedirect(bookSource: BookSource, response: StrResponse): void {
  }

  // ---------------- 内部小依赖（上游 help 层，就地展开） ----------------

  /** 上游 Book.config（@Ignore getter = ReadConfig.fromJson(readConfig)）：readConfig 为 null 时取默认配置 */
  private static readConfigOf(book: Book): ReadConfig {
    return book.readConfig === null ? new ReadConfig() : book.readConfig;
  }

  /**
   * 上游 help/book/BookExtensions.kt 的 Book.removeAllBookType()：type = type and allBookType.inv()。
   * TODO(依赖缺失): help/book/BookExtensions.ets 只有 addType，没有 removeAllBookType（该文件不在本批写域）；
   * 实现是一行位运算，这里就地展开，等补齐后删掉本方法改 import。
   */
  private static removeAllBookType(book: Book): void {
    book.type = book.type & ~BookType.allBookType;
  }

  /**
   * 上游 help/source/BookSourceExtensions.kt 的 BookSource.getBookType(): Int —— 5 分支映射，无外部依赖。
   * 取值见上游 constant/BookSourceType.kt：0 文本 / 1 音频 / 2 图片 / 3 文件 / 4 视频（其它一律文本）。
   * TODO(依赖缺失): 该扩展方法的产品落点还没建（产品没有 help/source 目录，也没有 constant/BookSourceType.ets）；
   * 这里用字面量逐条对应上游分支，等两处落地后删掉本方法改 import。
   */
  private static getBookType(bookSource: BookSource): number {
    switch (bookSource.bookSourceType) {
      case 3:
        return BookType.text | BookType.webFile;
      case 2:
        return BookType.image;
      case 1:
        return BookType.audio;
      case 4:
        return BookType.video;
      default:
        return BookType.text;
    }
  }
}
