/**
 * 书源四阶段调度：搜索 -> 详情 -> 目录 -> 正文。
 *
 * 上游对照：model/webBook/{BookList,BookInfo,BookChapterList,BookContent}.kt。
 * 每个阶段的形状完全一致：取规则 -> AnalyzeUrl 建请求 -> HttpFetcher 取页面 ->
 * AnalyzeRule 解析 -> 返回领域对象。
 *
 * 显式不支持（**抛错，不返回空**，#276 后余量）：
 *  - @webjs: / @XPath: / 以 '/' 开头的 XPath 规则 -> UnsupportedRuleModeException（WebView 面未移植）；
 *  - ContentRule.webJs 非空 -> UnsupportedRuleModeException（同上）。
 *  其余 JS 形态（@js: / <js> / {{js}} / preUpdateJs / formatJs / bodyJs / UrlOption.js）已真实求值；
 *  抛错仍贴住「这条规则要参与取值」的时机，不会静默返回空串。
 *
 * 与上游的已知差异（L1a 裁剪，都在文件里就地注明原因）：
 *  - 不做显示层格式化：BookHelp.formatBookName / formatBookAuthor / HtmlFormatter.format
 *    属于渲染侧，会把规则原值改成展示文本；本层保持规则原值，golden 才可逐字节比对。
 *  - 不带 nextChapterUrl：正文翻页只在 nextContentUrl 链上走，靠「已访问集合」防环。
 *  - 不做 CookieJar / 登录 / webView / concurrentRate 按源限流 / 并发翻页 > 4 的分支；
 *    翻页统一顺序请求，保证结果顺序稳定（上游 >1 个翻页地址时是并发 + 顺序收集）。
 */
import { BookChapter } from '../../../data/entities/BookChapter';
import { BookInfoRule, BookSource, ContentRule, SearchRule, TocRule } from '../../../data/entities/BookSource';
import { AnalyzeRule, SourceRule, UnsupportedRuleModeException } from '../../../model/analyzeRule/AnalyzeRule';
import { RuleData } from '../../../model/analyzeRule/RuleData';
import { getAbsoluteURL } from '../engine/Utils';
import { AnalyzeUrl, UrlRequest } from '../../../model/analyzeRule/AnalyzeUrl';
import { HttpFetcher, HttpRequestParams, HttpResult, HttpTransport } from '../../../help/http/HttpFetcher';

/** 一次搜索命中的书。字段对应上游 SearchBook（Book 子集）+ ruleSearch 的 11 个规则项。 */
export class SearchBook {
  name: string = '';
  author: string = '';
  /** 分类，多个用 ',' 连接（上游 joinToString(",")） */
  kind: string = '';
  intro: string = '';
  /** 搜索页里的封面地址，已按搜索页 URL 绝对化 */
  coverUrl: string = '';
  lastChapter: string = '';
  wordCount: string = '';
  bookUrl: string = '';
  /** 书源主键 */
  origin: string = '';
  originName: string = '';
}

/** 详情页解析结果。tocUrl 供 toc() 使用（ruleBookInfo.tocUrl 优先，空则回落详情页地址）。 */
export class BookInfo {
  bookUrl: string = '';
  name: string = '';
  author: string = '';
  kind: string = '';
  intro: string = '';
  /** 已按详情页 URL 绝对化 */
  coverUrl: string = '';
  lastChapter: string = '';
  wordCount: string = '';
  tocUrl: string = '';
}

/** HTTP 层失败（4xx/5xx 或平台请求失败）。 */
export class SourceHttpException extends Error {
  readonly code: number;
  readonly url: string;

  constructor(code: number, url: string) {
    super('http ' + code + ': ' + url);
    this.name = 'SourceHttpException';
    this.code = code;
    this.url = url;
  }
}

/** 书源没配置某个阶段的必填规则。 */
export class SourceConfigException extends Error {
  constructor(message: string) {
    super(message);
    this.name = 'SourceConfigException';
  }
}

/** 目录解析结果为空（上游 TocEmptyException 的同一语义）。 */
export class SourceTocEmptyException extends Error {
  constructor(url: string) {
    super('toc empty: ' + url);
    this.name = 'SourceTocEmptyException';
  }
}

/** 正文解析结果为空（上游 ContentEmptyException 的同一语义）。 */
export class SourceContentEmptyException extends Error {
  constructor(url: string) {
    super('content empty: ' + url);
    this.name = 'SourceContentEmptyException';
  }
}

/** 一次抓取的页面。url 是请求 URL（重定向后的最终地址拿不到，见 HttpFetcher 文件头）。 */
class FetchedPage {
  body: string = '';
  url: string = '';
}

/** 目录单页的解析结果：本章节 + 下一页目录地址。 */
class TocPageResult {
  chapters: BookChapter[] = [];
  nextUrls: string[] = [];
}

export class SourceScheduler {
  /** 目录翻页上限：防书源 nextTocUrl 规则成环（上游没有上限，靠业务侧取消） */
  static readonly MAX_TOC_PAGES: number = 20;
  /** 正文翻页上限：同上 */
  static readonly MAX_CONTENT_PAGES: number = 20;
  /** 单请求超时默认 10s（上游 OkHttp 30s 在这个量级的搜索里太贵：失效域名会挨个等满） */
  static readonly DEFAULT_TIMEOUT_MS: number = HttpFetcher.DEFAULT_TIMEOUT_MS;
  /**
   * 上游 BookSource.respondTime 的默认值 = 180s。
   * 它在上游的语义是「响应时间，用于排序」，180000 实际表示「还没测过」，当超时读会把每个源拖到 3 分钟。
   */
  static readonly RESPOND_TIME_UNSET_MS: number = 180000;
  /** respondTime 覆盖值的下限：实测响应时间可能只有几百毫秒，直接当超时会误杀正常站点 */
  static readonly MIN_TIMEOUT_MS: number = 5000;
  /** respondTime 覆盖值的上限：单个源最长等 30s，避免个别慢源拖住整批搜索 */
  static readonly MAX_TIMEOUT_MS: number = 30000;

  private readonly transport: HttpTransport;

  /**
   * transport 默认是 HttpFetcher；离线验证（.refs/source-scheduler/）注入「读本地 HTML」的实现，
   * 这样四阶段调度与规则解析可以完全脱离真机网络跑。
   */
  constructor(transport: HttpTransport = new HttpFetcher()) {
    this.transport = transport;
  }

  /**
   * 阶段一：搜索。页码从 1 开始。
   * bookList 规则以 '-' 开头表示页面顺序是反的，以 '+' 开头只是去掉前缀（上游 BookList 同义）。
   *
   * 不做的两件事（都是上游行为，不是遗漏）：
   *  - SearchRule.checkKeyWord：上游只拿它当「调试时填的搜索关键字」（BookSource.getCheckKeyword），
   *    不参与结果过滤；
   *  - BookSource.concurrentRate（按源限流）：L1a 只有全局 8 并发 + 单 host 熔断，没有按源速率。
   */
  async search(source: BookSource, key: string, page: number = 1): Promise<SearchBook[]> {
    // 先建 URL 再取规则：与上游一致（AnalyzeUrl 在调用方先构造），
    // searchUrl / header 里的 JS 规则已在 buildRequest 真实求值（#276），失败带规则原文抛出。
    const request: UrlRequest = AnalyzeUrl.forSearch(source, key, page);
    const rule: SearchRule = SourceScheduler.searchRuleOf(source);
    const fetched: FetchedPage = await this.requestPage(request, source);
    const analyzer = AnalyzeRule.withSource(new RuleData(), source, null);
    analyzer.setContent(fetched.body, fetched.url);
    analyzer.setRedirectUrl(fetched.url);
    let listRule: string = rule.bookList === null ? '' : rule.bookList.trim();
    if (listRule.length === 0) {
      throw new SourceConfigException('书源未配置 ruleSearch.bookList: ' + source.bookSourceUrl);
    }
    let reverse: boolean = false;
    if (listRule.startsWith('-')) {
      reverse = true;
      listRule = listRule.substring(1);
    } else if (listRule.startsWith('+')) {
      listRule = listRule.substring(1);
    }
    SourceScheduler.assertRuleSupported(listRule);
    const elements: Object[] = analyzer.getElements(listRule);
    const books: SearchBook[] = [];
    if (elements.length === 0) {
      // 上游：列表为空且没有 bookUrlPattern 时，把当前页当详情页解析（搜索地址本身是详情页的书源）
      if (source.bookUrlPattern === null || source.bookUrlPattern.length === 0) {
        const single: SearchBook | null = SourceScheduler.detailPageAsSearchBook(source, analyzer, fetched.url);
        if (single !== null) {
          books.push(single);
        }
      }
      return books;
    }
    const nameRule: SourceRule[] = SourceScheduler.splitRule(analyzer, rule.name);
    const authorRule: SourceRule[] = SourceScheduler.splitRule(analyzer, rule.author);
    const urlRule: SourceRule[] = SourceScheduler.splitRule(analyzer, rule.bookUrl);
    const coverRule: SourceRule[] = SourceScheduler.splitRule(analyzer, rule.coverUrl);
    const introRule: SourceRule[] = SourceScheduler.splitRule(analyzer, rule.intro);
    const kindRule: SourceRule[] = SourceScheduler.splitRule(analyzer, rule.kind);
    const lastRule: SourceRule[] = SourceScheduler.splitRule(analyzer, rule.lastChapter);
    const wordCountRule: SourceRule[] = SourceScheduler.splitRule(analyzer, rule.wordCount);
    for (const item of elements) {
      analyzer.setContent(item);
      const book = new SearchBook();
      book.origin = source.bookSourceUrl;
      book.originName = source.bookSourceName;
      book.name = analyzer.getStringOf(nameRule);
      if (book.name.length === 0) {
        // 上游 getSearchItem：书名空 = 这条列表项不要
        continue;
      }
      book.author = analyzer.getStringOf(authorRule);
      book.kind = SourceScheduler.joinListLimited(analyzer.getStringListOf(kindRule), 1000);
      book.wordCount = analyzer.getStringOf(wordCountRule);
      book.lastChapter = analyzer.getStringOf(lastRule);
      book.intro = analyzer.getStringOf(introRule);
      const cover: string = analyzer.getStringOf(coverRule);
      if (cover.length > 0) {
        book.coverUrl = getAbsoluteURL(fetched.url, cover);
      }
      // isUrl=true：相对地址绝对化，取不到时上游回落到 baseUrl
      book.bookUrl = analyzer.getStringOf(urlRule, null, true);
      books.push(book);
    }
    if (reverse) {
      books.reverse();
    }
    return books;
  }

  /**
   * 阶段二：详情。请求 book.bookUrl，按 ruleBookInfo 取值。
   * 上游 init 规则会把后续规则的求值根节点换掉，这里同样处理。
   */
  async bookInfo(source: BookSource, book: SearchBook): Promise<BookInfo> {
    const bookUrl: string = book.bookUrl;
    if (bookUrl.trim().length === 0) {
      throw new SourceConfigException('bookUrl 为空，无法请求详情页');
    }
    const request: UrlRequest = AnalyzeUrl.forUrl(source, bookUrl, bookUrl);
    const fetched: FetchedPage = await this.requestPage(request, source);
    const analyzer = AnalyzeRule.withSource(new RuleData(), source, null);
    analyzer.setContent(fetched.body, fetched.url);
    analyzer.setRedirectUrl(fetched.url);
    return SourceScheduler.analyzeBookInfo(source, analyzer, fetched.url, bookUrl);
  }

  /**
   * 阶段三：目录。含 nextTocUrl 翻页（顺序请求 + 已访问集合防环）。
   * 章节序号在去重 / 反序之后按最终顺序赋值，与上游一致。
   * #276：preUpdateJs（上游 getChapterListAwait 里跑）与 formatJs（上游列表去重后跑）
   * 均已真实求值，不再在此拦；webJs（WebView 面仍缺）在 content 阶段保留拦截。
   */
  async toc(source: BookSource, book: BookInfo): Promise<BookChapter[]> {
    const rule: TocRule = SourceScheduler.tocRuleOf(source);
    let listRule: string = rule.chapterList === null ? '' : rule.chapterList.trim();
    if (listRule.length === 0) {
      throw new SourceConfigException('书源未配置 ruleToc.chapterList: ' + source.bookSourceUrl);
    }
    let reverse: boolean = false;
    if (listRule.startsWith('-')) {
      reverse = true;
      listRule = listRule.substring(1);
    } else if (listRule.startsWith('+')) {
      listRule = listRule.substring(1);
    }
    SourceScheduler.assertRuleSupported(listRule);
    const firstUrl: string = book.tocUrl.length > 0 ? book.tocUrl : book.bookUrl;
    const first: FetchedPage = await this.fetchPage(source, firstUrl, book.bookUrl);
    const chapters: BookChapter[] = [];
    const firstResult: TocPageResult =
      SourceScheduler.parseTocPage(source, rule, first.body, first.url, book.bookUrl, listRule);
    SourceScheduler.appendChapters(chapters, firstResult.chapters);
    const queue: string[] = [];
    const visited: string[] = [first.url];
    for (const nextUrl of firstResult.nextUrls) {
      queue.push(nextUrl);
    }
    let pageCount: number = 1;
    while (queue.length > 0 && pageCount < SourceScheduler.MAX_TOC_PAGES) {
      const nextUrl: string | undefined = queue.shift();
      if (nextUrl === undefined) {
        break;
      }
      if (visited.indexOf(nextUrl) >= 0) {
        continue;
      }
      visited.push(nextUrl);
      const page: FetchedPage | null = await this.fetchOptionalPage(source, nextUrl, first.url);
      pageCount += 1;
      if (page === null || page.body.trim().length === 0) {
        continue;
      }
      const result: TocPageResult =
        SourceScheduler.parseTocPage(source, rule, page.body, page.url, book.bookUrl, listRule);
      SourceScheduler.appendChapters(chapters, result.chapters);
      for (const url of result.nextUrls) {
        queue.push(url);
      }
    }
    // 去重 -> 反序 -> 序号。
    // 上游是 LinkedHashSet<BookChapter>（data class 全字段相等），这里用「标题 + 地址」作为等价键：
    // 不能只用地址 —— 同一个地址下会有几十个不同标题的列表项（目录里 li 多于唯一链接的站点很常见），
    // 按地址去重会把它们整批吃掉（实测 02 号源 32 条只剩 17）。
    const unique: BookChapter[] = [];
    const seen: string[] = [];
    for (const chapter of chapters) {
      const key: string = chapter.title + '\u0000' + chapter.url;
      if (seen.indexOf(key) >= 0) {
        continue;
      }
      seen.push(key);
      unique.push(chapter);
    }
    if (reverse) {
      unique.reverse();
    }
    if (unique.length === 0) {
      // 上游 analyzeBookChapterList 的收尾：目录为空要抛，不能当成「同步成功 0 章」
      throw new SourceTocEmptyException(firstUrl);
    }
    for (let index = 0; index < unique.length; index++) {
      unique[index].index = index;
    }
    return unique;
  }

  /**
   * 阶段四：正文。含 nextContentUrl 翻页拼接（页间一个 '\n'，与上游 appendContent 一致）。
   * 首页失败直接抛；后续页失败（4xx/超时）只是结束翻页链，已取到的正文照常返回。
   */
  async content(source: BookSource, chapter: BookChapter): Promise<string> {
    const rule: ContentRule = SourceScheduler.contentRuleOf(source);
    // #276：webJs 属 WebView 面（BackstageWebView 未移植），继续显式抛错；
    // 正文规则里的 @js:/<js>/{{js}} 由 AnalyzeRule → JsRuleEval 真实求值。
    SourceScheduler.assertNoJsField(rule.webJs, 'WebJs');
    const contentRuleText: string = rule.content === null ? '' : rule.content.trim();
    if (contentRuleText.length === 0) {
      throw new SourceConfigException('书源未配置 ruleContent.content: ' + source.bookSourceUrl);
    }
    SourceScheduler.assertRuleSupported(contentRuleText);
    const nextContentRule: string = rule.nextContentUrl === null ? '' : rule.nextContentUrl.trim();
    const hasNextRule: boolean = nextContentRule.length > 0;
    if (hasNextRule) {
      SourceScheduler.assertRuleSupported(nextContentRule);
    }
    const baseUrl: string = chapter.baseUrl.length > 0 ? chapter.baseUrl : chapter.bookUrl;
    const firstUrl: string = getAbsoluteURL(baseUrl, chapter.url);
    if (firstUrl.trim().length === 0) {
      throw new SourceConfigException('章节地址为空，无法请求正文');
    }
    const queue: string[] = [firstUrl];
    const visited: string[] = [firstUrl];
    const parts: string[] = [];
    let pageCount: number = 0;
    while (queue.length > 0 && pageCount < SourceScheduler.MAX_CONTENT_PAGES) {
      const url: string | undefined = queue.shift();
      if (url === undefined) {
        break;
      }
      const page: FetchedPage | null = pageCount === 0
        ? await this.fetchPage(source, url, baseUrl)
        : await this.fetchOptionalPage(source, url, baseUrl);
      pageCount += 1;
      if (page === null || page.body.trim().length === 0) {
        // 空页（尾页 / 离线语料里没有的地址）直接结束这一页：
        // 引擎在空正文上会返回 ['']，isUrl 一转换就成了「当前目录」，会伪造一条翻页地址。
        continue;
      }
      const analyzer = AnalyzeRule.withSource(new RuleData(), source, null);
      analyzer.setContent(page.body, page.url);
      analyzer.setRedirectUrl(page.url);
      const text: string = analyzer.getStringUnescaped(contentRuleText, false);
      if (text.length > 0) {
        parts.push(text);
      }
      if (!hasNextRule) {
        continue;
      }
      const nextUrls: string[] | null = analyzer.getStringList(nextContentRule, null, true);
      if (nextUrls === null) {
        continue;
      }
      for (const nextUrl of nextUrls) {
        if (nextUrl.length === 0 || visited.indexOf(nextUrl) >= 0) {
          continue;
        }
        visited.push(nextUrl);
        queue.push(nextUrl);
      }
    }
    const content: string = parts.join('\n');
    if (content.trim().length === 0) {
      throw new SourceContentEmptyException(firstUrl);
    }
    return content;
  }

  // ---------------------------------------------------------------- 解析

  /** 详情页规则求值（bookInfo 与「搜索地址即详情页」两条路径共用） */
  private static analyzeBookInfo(source: BookSource, analyzer: AnalyzeRule,
    pageUrl: string, bookUrl: string): BookInfo {
    const rule: BookInfoRule = SourceScheduler.bookInfoRuleOf(source);
    const initRule: string = rule.init === null ? '' : rule.init.trim();
    if (initRule.length > 0) {
      SourceScheduler.assertRuleSupported(initRule);
      // 上游 BookInfo.kt:62：analyzeRule.setContent(analyzeRule.getElement(it))。
      // html 分支的 getElement() 返回 Elements，引擎按 jsoup 的 Elements.toString() = outerHtml()
      // 把它串成 HTML 再重新解析（多命中全部保留，空命中等价于清空内容）。
      const initContent: Object | null = analyzer.getElement(initRule);
      if (initContent === null || initContent === undefined) {
        // 上游把结果直接交给 setContent，null 会触发「内容不可空」断言
        throw new Error('内容不可空（Content cannot be null）');
      }
      analyzer.setContent(initContent);
    }
    const info = new BookInfo();
    info.bookUrl = bookUrl;
    info.name = SourceScheduler.evalString(analyzer, rule.name);
    info.author = SourceScheduler.evalString(analyzer, rule.author);
    info.kind = SourceScheduler.limit(SourceScheduler.evalStringList(analyzer, rule.kind), 1000);
    info.wordCount = SourceScheduler.evalString(analyzer, rule.wordCount);
    info.lastChapter = SourceScheduler.evalString(analyzer, rule.lastChapter);
    info.intro = SourceScheduler.evalString(analyzer, rule.intro);
    const cover: string = SourceScheduler.evalString(analyzer, rule.coverUrl);
    if (cover.length > 0) {
      info.coverUrl = getAbsoluteURL(pageUrl, cover);
    }
    // isUrl=true：ruleBookInfo.tocUrl 是地址规则，相对路径要按详情页绝对化。
    // 取不到时回落「详情页地址」——上游 getString(isUrl = true) 在结果为空时返回的正是 baseUrl。
    info.tocUrl = SourceScheduler.evalStringUrl(analyzer, rule.tocUrl);
    info.tocUrl = info.tocUrl.length > 0 ? info.tocUrl : pageUrl;
    return info;
  }

  /** 搜索页即详情页：用 ruleBookInfo 解析当前页，再折成 SearchBook（上游 getInfoItem） */
  private static detailPageAsSearchBook(source: BookSource, analyzer: AnalyzeRule,
    pageUrl: string): SearchBook | null {
    if (source.ruleBookInfo === null) {
      return null;
    }
    const info: BookInfo = SourceScheduler.analyzeBookInfo(source, analyzer, pageUrl, pageUrl);
    if (info.name.length === 0) {
      return null;
    }
    const book = new SearchBook();
    book.name = info.name;
    book.author = info.author;
    book.kind = info.kind;
    book.intro = info.intro;
    book.coverUrl = info.coverUrl;
    book.lastChapter = info.lastChapter;
    book.wordCount = info.wordCount;
    book.bookUrl = pageUrl;
    book.origin = source.bookSourceUrl;
    book.originName = source.bookSourceName;
    return book;
  }

  /** 目录单页：先取下一页地址（上游顺序），再逐项解析章节 */
  private static parseTocPage(source: BookSource, rule: TocRule, body: string,
    pageUrl: string, bookUrl: string, listRule: string): TocPageResult {
    const result = new TocPageResult();
    const analyzer = AnalyzeRule.withSource(new RuleData(), source, null);
    analyzer.setContent(body, pageUrl);
    analyzer.setRedirectUrl(pageUrl);
    const nextTocRule: string = rule.nextTocUrl === null ? '' : rule.nextTocUrl.trim();
    if (nextTocRule.length > 0) {
      SourceScheduler.assertRuleSupported(nextTocRule);
      const urls: string[] | null = analyzer.getStringList(nextTocRule, null, true);
      if (urls !== null) {
        for (const url of urls) {
          if (url.length > 0 && url !== pageUrl && result.nextUrls.indexOf(url) < 0) {
            result.nextUrls.push(url);
          }
        }
      }
    }
    const elements: Object[] = analyzer.getElements(listRule);
    const nameRule: SourceRule[] = SourceScheduler.splitRule(analyzer, rule.chapterName);
    const urlRule: SourceRule[] = SourceScheduler.splitRule(analyzer, rule.chapterUrl);
    const vipRule: SourceRule[] = SourceScheduler.splitRule(analyzer, rule.isVip);
    const payRule: SourceRule[] = SourceScheduler.splitRule(analyzer, rule.isPay);
    const volumeRule: SourceRule[] = SourceScheduler.splitRule(analyzer, rule.isVolume);
    const updateTimeRule: SourceRule[] = SourceScheduler.splitRule(analyzer, rule.updateTime);
    let position: number = 0;
    for (const item of elements) {
      analyzer.setContent(item);
      const chapter = new BookChapter();
      chapter.bookUrl = bookUrl;
      chapter.baseUrl = pageUrl;
      chapter.title = analyzer.getStringOf(nameRule);
      position += 1;
      if (chapter.title.length === 0) {
        // 上游：标题为空的列表项丢弃
        continue;
      }
      chapter.url = analyzer.getStringOf(urlRule);
      chapter.tag = analyzer.getStringOf(updateTimeRule);
      chapter.isVolume = SourceScheduler.isTrue(analyzer.getStringOf(volumeRule));
      if (chapter.url.length === 0) {
        // 上游：卷名用「标题+序号」占位，正文章节用当前页地址占位
        chapter.url = chapter.isVolume ? chapter.title + String(position) : pageUrl;
      }
      chapter.isVip = SourceScheduler.isTrue(analyzer.getStringOf(vipRule));
      chapter.isPay = SourceScheduler.isTrue(analyzer.getStringOf(payRule));
      result.chapters.push(chapter);
    }
    return result;
  }

  // ---------------------------------------------------------------- HTTP

  /** 建请求 -> 发送 -> 4xx/5xx 抛错。超时按书源 respondTime 换算，默认 10s。 */
  private async requestPage(request: UrlRequest, source: BookSource): Promise<FetchedPage> {
    const params = new HttpRequestParams();
    params.url = request.url;
    params.method = request.method;
    params.body = request.body;
    params.charset = request.charset;
    params.headers = request.headers;
    params.timeoutMs = SourceScheduler.timeoutMillisOf(source);
    const result: HttpResult = await this.transport.fetch(params);
    if (result.code >= 400) {
      throw new SourceHttpException(result.code, request.url);
    }
    const page = new FetchedPage();
    page.body = result.body;
    // 上游用 res.url 当 baseUrl / redirectUrl（重定向后的最终地址）；
    // 平台拿不到最终地址时 HttpResult.url 就是请求地址，行为退化为「请求 URL 作基准」。
    page.url = result.url.length > 0 ? result.url : request.url;
    return page;
  }

  /** 阶段首页：失败向上抛（这一页拿不到，整个阶段就没有内容） */
  private async fetchPage(source: BookSource, url: string, baseUrl: string): Promise<FetchedPage> {
    return this.requestPage(AnalyzeUrl.forUrl(source, url, baseUrl), source);
  }

  /** 翻页页：4xx/5xx 只结束翻页链，不把已经取到的章节/正文废掉 */
  private async fetchOptionalPage(source: BookSource, url: string, baseUrl: string): Promise<FetchedPage | null> {
    try {
      return await this.fetchPage(source, url, baseUrl);
    } catch (err) {
      if (err instanceof SourceHttpException) {
        return null;
      }
      throw err instanceof Error ? err : new Error(String(err));
    }
  }

  /**
   * 单请求超时换算：默认 10s；书源 respondTime 可覆盖。
   *
   * respondTime 在上游是「响应时间（用于排序）」，默认 180000 表示没测过，不能当超时读；
   * 实测值可能只有几百毫秒，直接当超时又会误杀正常站点，所以再夹到 [5s, 30s]。
   */
  static timeoutMillisOf(source: BookSource): number {
    const respondTime: number = source.respondTime;
    if (!Number.isFinite(respondTime) || respondTime < 1
      || respondTime >= SourceScheduler.RESPOND_TIME_UNSET_MS) {
      return SourceScheduler.DEFAULT_TIMEOUT_MS;
    }
    const timeout: number = Math.round(respondTime);
    if (timeout < SourceScheduler.MIN_TIMEOUT_MS) {
      return SourceScheduler.MIN_TIMEOUT_MS;
    }
    if (timeout > SourceScheduler.MAX_TIMEOUT_MS) {
      return SourceScheduler.MAX_TIMEOUT_MS;
    }
    return timeout;
  }

  // ---------------------------------------------------------------- 规则

  private static searchRuleOf(source: BookSource): SearchRule {
    if (source.ruleSearch === null) {
      throw new SourceConfigException('书源未配置搜索规则: ' + source.bookSourceUrl);
    }
    return source.ruleSearch;
  }

  private static bookInfoRuleOf(source: BookSource): BookInfoRule {
    if (source.ruleBookInfo === null) {
      throw new SourceConfigException('书源未配置详情页规则: ' + source.bookSourceUrl);
    }
    return source.ruleBookInfo;
  }

  private static tocRuleOf(source: BookSource): TocRule {
    if (source.ruleToc === null) {
      throw new SourceConfigException('书源未配置目录规则: ' + source.bookSourceUrl);
    }
    return source.ruleToc;
  }

  private static contentRuleOf(source: BookSource): ContentRule {
    if (source.ruleContent === null) {
      throw new SourceConfigException('书源未配置正文规则: ' + source.bookSourceUrl);
    }
    return source.ruleContent;
  }

  /**
   * 规则类型闸门（#276 收窄）：WebView 面（@webjs:）与 XPath 一律显式抛错；
   * @js: / <js> / {{js}} 已真实求值，不再拦。判定与 AnalyzeUrl.assertNoWebViewRule 一致
   * （@XPath: 前缀、以 '/' 开头的 XPath），错误在进入解析前带着「规则类型」出现。
   */
  static assertRuleSupported(rule: string): void {
    const text: string = rule.trim();
    if (text.length === 0) {
      return;
    }
    AnalyzeUrl.assertNoWebViewRule(text);
    if (text.startsWith('/')) {
      throw new UnsupportedRuleModeException('XPath', rule);
    }
  }

  /** 纯 JS 字段（preUpdateJs / formatJs / webJs）：非空即表示这个阶段依赖 JS 引擎 */
  private static assertNoJsField(rule: string | null, mode: string): void {
    if (rule === null || rule.trim().length === 0) {
      return;
    }
    throw new UnsupportedRuleModeException(mode, rule);
  }

  private static splitRule(analyzer: AnalyzeRule, rule: string | null): SourceRule[] {
    if (rule === null || rule.trim().length === 0) {
      return [];
    }
    SourceScheduler.assertRuleSupported(rule);
    return analyzer.splitSourceRule(rule);
  }

  private static evalString(analyzer: AnalyzeRule, rule: string | null): string {
    if (rule === null || rule.trim().length === 0) {
      return '';
    }
    SourceScheduler.assertRuleSupported(rule);
    return analyzer.getString(rule);
  }

  private static evalStringUrl(analyzer: AnalyzeRule, rule: string | null): string {
    if (rule === null || rule.trim().length === 0) {
      return '';
    }
    SourceScheduler.assertRuleSupported(rule);
    return analyzer.getString(rule, null, true);
  }

  private static evalStringList(analyzer: AnalyzeRule, rule: string | null): string {
    if (rule === null || rule.trim().length === 0) {
      return '';
    }
    SourceScheduler.assertRuleSupported(rule);
    const list: string[] | null = analyzer.getStringList(rule);
    if (list === null || list.length === 0) {
      return '';
    }
    return list.join(',');
  }

  /** 上游 String?.isTrue()：空 / "null" 为 false，false|no|not|0|0.0 为 false，其余为 true */
  private static isTrue(value: string): boolean {
    const text: string = value.trim();
    if (text.length === 0 || text === 'null') {
      return false;
    }
    return !/^(?:false|no|not|0|0\.0)$/i.test(text);
  }

  private static limit(text: string, max: number): string {
    return text.length > max ? text.substring(0, max) : text;
  }

  /** getStringListOf 的结果按上游 joinToString(",") 拼起来，再截到 1000 字 */
  private static joinListLimited(list: string[] | null, max: number): string {
    if (list === null || list.length === 0) {
      return '';
    }
    return SourceScheduler.limit(list.join(','), max);
  }

  private static appendChapters(target: BookChapter[], source: BookChapter[]): void {
    for (const chapter of source) {
      target.push(chapter);
    }
  }
}
