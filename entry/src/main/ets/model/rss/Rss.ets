/**
 * RSS 抓取与解析编排 —— 上游 model/rss/Rss.kt（160 行）逐行翻译。
 *
 * 与书源同一条网络/规则栈：
 *  - URL 构造复用 model/analyzeRule/AnalyzeUrl（模板、JSON 选项、header、绝对化都在那里），
 *    本文件只把 RssSource 适配成 AnalyzeUrl 需要的 BookSource 形状（见 buildRequest 的说明）；
 *  - 列表/正文规则复用 model/analyzeRule/AnalyzeRule；
 *  - 抓取走 help/http/HttpFetcher（HttpTransport 可注入，离线 golden 重放时换成本地 fixture 读取）。
 *
 * 上游方法 → 本端方法（ArkTS 没有协程 Scope，Coroutine 直接落成 Promise）：
 *   getArticles(scope, ...)      -> getArticles(...)  （返回 Promise<RssParseResult>）
 *   getArticlesAwait(...)        -> getArticlesAwait(...)（同一实现）
 *   getContent(scope, ...)       -> getContent(...)
 *   getContentAwait(...)         -> getContentAwait(...)
 *   checkRedirect(source, res)   -> checkRedirect(...)（上游只打调试日志，无状态变化）
 *
 * 平台边界（都显式抛错或显式退化，不静默）：
 *  1. loginCheckJs：上游用 Rhino 跑脚本并改写 StrResponse（body/url/code）后继续；本端 JS 引擎只有
 *     纯 JS（JsRuleEval，无宿主对象），拿不到可写回的 StrResponse → 抛 RssUnsupportedError。
 *  2. enabledCookieJar / loginUrl / loginUi：HttpFetcher 没有 cookie 仓与登录头机制（上游 OkHttp
 *     CookieJar + hasLoginHeader=false 请求头），本端不带 cookie、不带登录头。
 *  3. 重定向：@ohos.net.http 不回传最终地址，HttpResult.url 即请求地址；checkRedirect 只能看到
 *     「请求 URL == 响应 URL」，因此检测不到重定向（上游用 priorResponse 判定）。
 *  4. @js:/<js> 出现在 URL 或列表规则里时，AnalyzeUrl/AnalyzeRule 的 L1a 子集会抛
 *     UnsupportedRuleModeException（与书源同一口径）。
 */
import { BookSource } from '../../data/entities/BookSource';
import { RssArticle } from '../../data/entities/RssArticle';
import { RssSource } from '../../data/entities/RssSource';
import { HttpFetcher, HttpRequestParams, HttpResult, HttpTransport } from '../../help/http/HttpFetcher';
import { getAbsoluteURL } from '../../service/source/engine/Utils';
import { AnalyzeRule } from '../analyzeRule/AnalyzeRule';
import { RuleData } from '../analyzeRule/RuleData';
import { AnalyzeUrl, UrlRequest } from '../analyzeRule/AnalyzeUrl';
import { RssDebug } from './RssDebug';
import { RssParseResult } from './RssParserDefault';
import { RssParserByRule } from './RssParserByRule';
import { RssUnsupportedError } from './RssError';

/** 一次列表抓取的输入（上游是散参数；这里为了让分页状态显式化保留同名参数顺序） */
export class RssArticlesQuery {
  sortName: string = '';
  sortUrl: string = '';
  source: RssSource | null = null;
  page: number = 1;
  searchKey: string | null = null;
}

export class Rss {
  private readonly transport: HttpTransport;

  /**
   * transport 默认 HttpFetcher（与 SourceScheduler 同一注入方式）；
   * 离线 golden 重放（.refs/rss-case/replay）注入「按 URL 读本地 fixture」的实现。
   */
  constructor(transport: HttpTransport = new HttpFetcher()) {
    this.transport = transport;
  }

  /**
   * 上游 getArticles(scope, ...) / getArticlesAwait(...)。
   * 取列表页 -> loginCheckJs（边界，见文件头）-> RssParserByRule.parseXML。
   */
  async getArticles(sortName: string, sortUrl: string, rssSource: RssSource, page: number,
    searchKey: string | null = null): Promise<RssParseResult> {
    return this.getArticlesAwait(sortName, sortUrl, rssSource, page, searchKey);
  }

  async getArticlesAwait(sortName: string, sortUrl: string, rssSource: RssSource, page: number,
    searchKey: string | null = null): Promise<RssParseResult> {
    Rss.assertLoginCheckUnsupported(rssSource);
    const ruleData = new RuleData();
    if (searchKey !== null && searchKey.trim().length > 0) {
      ruleData.putVariable('searchKey', searchKey);
      ruleData.putVariable('key', searchKey);
    }
    const request: UrlRequest = Rss.buildRequest(rssSource, sortUrl, sortUrl, page, searchKey);
    const result: HttpResult = await this.fetch(request);
    Rss.checkRedirect(rssSource, request.url, result);
    RssDebug.log(rssSource.sourceUrl, '≡获取成功:' + request.url);
    return RssParserByRule.parseXML(sortName, sortUrl, result.url, result.body, rssSource, ruleData);
  }

  /** 上游 getContent(scope, ...) / getContentAwait(...)：取正文页并按 ruleContent 提正文 */
  async getContent(rssArticle: RssArticle, ruleContent: string, rssSource: RssSource): Promise<string> {
    return this.getContentAwait(rssArticle, ruleContent, rssSource);
  }

  async getContentAwait(rssArticle: RssArticle, ruleContent: string, rssSource: RssSource): Promise<string> {
    Rss.assertLoginCheckUnsupported(rssSource);
    const request: UrlRequest = Rss.buildRequest(rssSource, rssArticle.link, rssArticle.origin, 1, null);
    const result: HttpResult = await this.fetch(request);
    Rss.checkRedirect(rssSource, request.url, result);
    RssDebug.log(rssSource.sourceUrl, '≡获取成功:' + rssSource.sourceUrl);
    RssDebug.log(rssSource.sourceUrl, result.body, true, false, true, 20);
    // 上游：var analyzeRule = AnalyzeRule(rssArticle, rssSource)；第二个参数是 JS 的 source 宿主对象，
    // 本端 AnalyzeRule 只收 ruleData（rssArticle 本身），与书源正文解析同一形态。
    const analyzeRule = new AnalyzeRule(rssArticle);
    analyzeRule.setContent(result.body)
      .setBaseUrl(getAbsoluteURL(rssArticle.origin, rssArticle.link))
      .setRedirectUrl(result.url);
    return analyzeRule.getString(ruleContent);
  }

  /**
   * 上游 checkRedirect(rssSource, response)：只打两条调试日志，不改任何状态。
   * 本端 HttpFetcher 拿不到 priorResponse / 最终地址（@ohos.net.http 限制），因此只能比对
   * 「请求 URL 与结果 URL」；两者恒等（见 HttpFetcher 文件头），这里保留调用点与日志形状。
   */
  private static checkRedirect(rssSource: RssSource, requestUrl: string, result: HttpResult): void {
    if (result.url.length > 0 && result.url !== requestUrl) {
      RssDebug.log(rssSource.sourceUrl, '≡检测到重定向');
      RssDebug.log(rssSource.sourceUrl, '┌重定向后地址');
      RssDebug.log(rssSource.sourceUrl, '└' + result.url);
    }
  }

  /**
   * 上游 loginCheckJs 的能力边界：抛 RssUnsupportedError（见文件头）。
   * 上游在「拿不到响应」时还会用错误响应再跑一次 checkJs，本端没有 StrResponse，两种路径都到不了。
   */
  private static assertLoginCheckUnsupported(rssSource: RssSource): void {
    const checkJs: string | null = rssSource.loginCheckJs;
    if (checkJs !== null && checkJs.trim().length > 0) {
      throw new RssUnsupportedError('loginCheckJs',
        'RSS 源的 loginCheckJs 需要改写 StrResponse（body/url/code），L2 JS 引擎没有宿主对象，'
          + '本端暂不支持：' + rssSource.sourceUrl);
    }
  }

  /**
   * 上游 `AnalyzeUrl(url, page, key, baseUrl = sourceUrl, source = rssSource, ruleData, hasLoginHeader = false)`。
   *
   * 复用 AnalyzeUrl 的唯一公开入口 forSearch/forUrl，二者都按 BookSource 取 header 与根地址，
   * 所以这里构造一个只含 sourceUrl/header/searchUrl 的临时 BookSource（只有这两个字段被 AnalyzeUrl 读）：
   *  - bookSourceUrl = rssSource.sourceUrl（{{baseUrl}} 与相对地址基准）；
   *  - header        = rssSource.header（BaseSource.getHeaderMap 的同一列）；
   *  - searchUrl     = 本次要抓的地址（AnalyzeUrl 把 searchUrl 当模板处理 {{page}}/{{key}}/JSON 选项）。
   * 书源自定义变量（@put）在 L1a 的 forSearch 里还没有注入点，与书源搜索同一限制。
   */
  private static buildRequest(rssSource: RssSource, url: string, baseUrl: string,
    page: number, searchKey: string | null): UrlRequest {
    const adapter = new BookSource();
    adapter.bookSourceUrl = baseUrl;
    adapter.header = rssSource.header;
    adapter.searchUrl = url;
    return AnalyzeUrl.forSearch(adapter, searchKey === null ? '' : searchKey, page);
  }

  /** HttpFetcher 调用：只在传输层失败时抛错；HTTP 4xx/5xx 原样返回（上游 Rss 也不按状态码抛） */
  private async fetch(request: UrlRequest): Promise<HttpResult> {
    const params = new HttpRequestParams();
    params.url = request.url;
    params.method = request.method;
    params.body = request.body;
    params.charset = request.charset;
    params.headers = request.headers;
    return this.transport.fetch(params);
  }
}
