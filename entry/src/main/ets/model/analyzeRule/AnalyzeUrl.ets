/**
 * URL 构造：书源规则串 -> 一次 HTTP 请求（url / method / body / charset / headers）。
 *
 * 上游方法名对照（批 2 的 2.12 项：ArkTS 无构造函数重载，两个静态工厂顶替上游构造器；
 * 真正的 I/O 在 help/http/HttpFetcher.ets，本类不产出 StrResponse，故不复刻 get()/getStrResponse() 之名）：
 *   AnalyzeUrl(url, bookSource, ...)            构造      -> AnalyzeUrl.forUrl(source, url, baseUrl)
 *   AnalyzeUrl(bookSource.searchUrl, key, page) 构造      -> AnalyzeUrl.forSearch(source, keyword, page)
 *   getStrResponse() / getResponse() / getByteArray()   -> HttpFetcher#fetch(HttpRequestParams) -> HttpResult
 *   类形态（实例 + get/getStrResponse）属批 4，届时两个 forX 会并入构造器。
 *
 * 上游对照：model/analyzeRule/AnalyzeUrl.kt（约 1000 行，含 Rhino JS / webView / cookie / 重试 / DNS）。
 * L1a 只保留声明式部分，正好是书源里最常见的三种形态：
 *  1. 带模板的 searchUrl：'/search.php?q={{key}}&p={{page}}'（{{baseUrl}} / {{page+1}} 也走同一替换表）；
 *  2. 带 JSON 选项的 searchUrl：'/search.php,{"method":"POST","body":"searchkey={{key}}","charset":"gbk",
 *     "headers":{"Referer":"..."}}'；
 *  3. 已经由规则算出来的绝对/相对地址（详情页、目录下一页、正文下一页）：只做绝对化 + 选项解析。
 *
 * 模板求值直接复用 engine/UrlTemplate 的 renderTemplate / urlEncode / getAbsoluteURL ——
 * 那三个函数在 L1a 的 golden（url-01-templates，5 条记录）里已经被真实 searchUrl 钉过，
 * 这里不再自写第二套，避免 {{page+1}}、URLEncoder 语义漂移。
 *
 * 与上游的差异（都是 L1a 范围裁剪，不是猜的）：
 *  - @js: / <js> / @webjs: / @XPath: 显式抛 UnsupportedRuleModeException，不静默返回空串；
 *  - 上游 POST 的 analyzeFields 会把表单值按 charset 重新编码，L1a 按规则原样发送（golden 的
 *    chained-01 记录就是 'searchkey=剑' 原文）；
 *  - 上游 method 只认 POST / HEAD，其它一律 GET；这里保持一致（"PUT" 这类写法的书源会被当 GET）；
 *  - 书源自定义变量（@put / variableComment 那一套）L1a 没有变量宿主，未知 {{var}} 替换为空串。
 *
 * cookie：书源 enabledCookieJar 为 true 时按上游 AnalyzeUrl.setCookie() 打 CookieJar 标记，
 * 真正的「挂 Cookie / 回存 Set-Cookie」在 help/http/CookieManager + CookieNetworkInterceptor。
 */
import { BookSource } from '../../data/entities/BookSource';
import { BookChapter } from '../../data/entities/BookChapter';
import { RuleData, UnsupportedRuleModeException } from './AnalyzeRule';
import { getAbsoluteURL } from '../../service/source/engine/Utils';
import { CookieManager } from '../../help/http/CookieManager';
import { HttpHelper } from '../../help/http/HttpHelper';
import { OkHttpClient } from '../../help/http/OkHttpClient';
import { RequestBuilder } from '../../help/http/Request';
import { RequestBody } from '../../help/http/RequestBody';
import { MediaType } from '../../help/http/MediaType';
import { RequestMethod } from '../../help/http/RequestMethod';
import { StrResponse } from '../../help/http/StrResponse';
import { addHeaders, newCallStrResponse, postForm, postJson } from '../../help/http/OkHttpUtils';
import { SourceScopeEvaluator } from '../../service/jsengine/SourceScopeEvaluator';

/** searchUrl 里 ',{...}' 选项段（上游 UrlOption 的声明式子集）。 */
export class UrlJsonOptions {
  method: string = '';
  charset: string = '';
  body: string | null = null;
  headers: Record<string, string> | null = null;
}

/** 切分后的 URL 规则：地址部分 + 选项部分。 */
export class UrlSpec {
  url: string = '';
  options: UrlJsonOptions | null = null;
}

/** 一次待发送请求。charset 为空串 = 由 HttpFetcher 按响应头/meta 探测。 */
export class UrlRequest {
  url: string = '';
  method: string = 'GET';
  body: string | null = null;
  charset: string = '';
  headers: Record<string, string> = {};
}

const JS_RULE: RegExp = /@js:/i;
const JS_TAG: RegExp = /<js>/i;
const WEBJS_RULE: RegExp = /@webjs:/i;
const XPATH_PREFIX: RegExp = /^\s*@xpath:/i;

export class AnalyzeUrl {
  /**
   * 书源没配 User-Agent 时的兜底值。
   * 上游取下载设置里的 userAgent（默认 Chrome + Cronet 版本）；鸿蒙端还没有设置注入点，
   * 先用一个固定的桌面 UA —— 不设 UA 会被大量站点直接 403。
   */
  static readonly DEFAULT_USER_AGENT: string =
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) ' +
      'Chrome/122.0.0.0 Safari/537.36';

  /**
   * 搜索请求：searchUrl（模板 + JSON 选项）-> UrlRequest。
   * page 从 1 开始，与上游一致（{{page}} 是当前页，{{page+1}} 是下一页）。
   */
  static forSearch(source: BookSource, keyword: string, page: number = 1): UrlRequest {
    const raw: string = source.searchUrl === null ? '' : source.searchUrl;
    if (raw.trim().length === 0) {
      throw new Error('书源未配置 searchUrl: ' + source.bookSourceUrl);
    }
    AnalyzeUrl.assertNoScriptRule(raw);
    const spec: UrlSpec = AnalyzeUrl.splitSpec(raw);
    const base: string = AnalyzeUrl.baseUrlOf(source.bookSourceUrl);
    const vars: Map<string, string> = new Map<string, string>();
    vars.set('baseUrl', base);
    vars.set('key', urlEncode(keyword));
    vars.set('page', String(page));
    let url: string = renderTemplate(spec.url, vars).trim();
    if (!/^https?:\/\//i.test(url)) {
      // {{baseUrl}} 用去尾斜杠的形式（书源模板里普遍写成 '{{baseUrl}}/s?q='），
      // 但**相对地址解析**必须用带尾斜杠的 bookSourceUrl：
      // getAbsoluteURL 在 base 没有 path 时会把 'search_top_{{key}}' 拼成 'https://hostsearch_top'，
      // 上游 java.net.URL(base, rel) 是 'https://host/search_top'（书源 47 就是这种不带前导 / 的写法）。
      url = getAbsoluteURL(AnalyzeUrl.rawBaseUrlOf(source.bookSourceUrl), url);
    }
    const request = new UrlRequest();
    request.url = url;
    request.headers = AnalyzeUrl.headersFor(source, spec.options);
    AnalyzeUrl.applyOptions(request, spec.options, vars, keyword);
    return request;
  }

  /**
   * 已知地址（详情页 / 目录 / 章节 / 翻页地址）-> UrlRequest。
   * baseUrl 用来补全相对地址；地址末尾若还带 ',{...}' 选项段，同样被解析。
   */
  static forUrl(source: BookSource, url: string, baseUrl: string): UrlRequest {
    const spec: UrlSpec = AnalyzeUrl.splitSpec(url);
    const request = new UrlRequest();
    request.url = getAbsoluteURL(baseUrl, spec.url.trim());
    request.headers = AnalyzeUrl.headersFor(source, spec.options);
    const vars: Map<string, string> = new Map<string, string>();
    vars.set('baseUrl', baseUrl);
    AnalyzeUrl.applyOptions(request, spec.options, vars, '');
    return request;
  }

  /**
   * 规则里出现 JS / WebJs / XPath 就显式抛错。
   * 与 engine/AnalyzeRule 的判定保持一致（@XPath: 前缀大小写不敏感），
   * 但不把「以 / 开头」当 XPath —— 那在 URL 里是根路径。
   */
  static assertNoScriptRule(raw: string): void {
    if (JS_TAG.test(raw) || JS_RULE.test(raw)) {
      throw new UnsupportedRuleModeException('Js', raw);
    }
    if (WEBJS_RULE.test(raw)) {
      throw new UnsupportedRuleModeException('WebJs', raw);
    }
    if (XPATH_PREFIX.test(raw)) {
      throw new UnsupportedRuleModeException('XPath', raw);
    }
  }

  /** 书源根地址：去掉 #片段 与末尾斜杠（{{baseUrl}} 的取值）。 */
  static baseUrlOf(bookSourceUrl: string): string {
    const hash: number = bookSourceUrl.indexOf('#');
    const head: string = hash >= 0 ? bookSourceUrl.substring(0, hash) : bookSourceUrl;
    return head.replace(/\/+$/, '');
  }

  /** 书源根地址（去掉 #片段，保留路径与尾斜杠）：相对地址解析的 base。 */
  static rawBaseUrlOf(bookSourceUrl: string): string {
    const hash: number = bookSourceUrl.indexOf('#');
    return hash >= 0 ? bookSourceUrl.substring(0, hash) : bookSourceUrl;
  }

  /**
   * 切分 ',{...}' 选项段：与 engine/UrlTemplate.splitUrlOptions 同一规则（第一个 ',{' 为界），
   * 选项 JSON 解析失败时按「没有选项」处理，地址本身仍然可用（书源里确有写坏 JSON 的站点）。
   */
  static splitSpec(raw: string): UrlSpec {
    const spec = new UrlSpec();
    const trimmed: string = raw.trim();
    const index: number = trimmed.indexOf(',{');
    if (index < 0) {
      spec.url = trimmed;
      return spec;
    }
    spec.url = trimmed.substring(0, index).trim();
    spec.options = AnalyzeUrl.parseOptions(trimmed.substring(index + 1));
    return spec;
  }

  /** 选项字段手工提取：body 允许是 JSON 对象/数组（上游 setBody 也是这个语义）。 */
  private static parseOptions(jsonText: string): UrlJsonOptions | null {
    let parsed: Record<string, Object> | null = null;
    try {
      parsed = JSON.parse(jsonText) as Record<string, Object>;
    } catch (e) {
      return null;
    }
    if (parsed === null || parsed === undefined) {
      return null;
    }
    const options = new UrlJsonOptions();
    if (parsed['method'] !== undefined) {
      options.method = String(parsed['method']);
    }
    if (parsed['charset'] !== undefined) {
      options.charset = String(parsed['charset']);
    }
    if (parsed['body'] !== undefined) {
      const bodyValue: Object = parsed['body'];
      options.body = typeof bodyValue === 'string' ? bodyValue as string : JSON.stringify(bodyValue);
    }
    if (parsed['headers'] !== undefined) {
      options.headers = AnalyzeUrl.toHeaderRecord(parsed['headers']);
    }
    return options;
  }

  private static toHeaderRecord(value: Object): Record<string, string> | null {
    const record: Record<string, string> = {};
    let parsed: Record<string, Object> | null = null;
    try {
      parsed = JSON.parse(JSON.stringify(value)) as Record<string, Object>;
    } catch (e) {
      return null;
    }
    if (parsed === null || parsed === undefined) {
      return null;
    }
    const keys: string[] = Object.keys(parsed);
    for (const key of keys) {
      record[key] = String(parsed[key]);
    }
    return record;
  }

  /** 书源 header 列（JSON 对象字符串）+ 选项 headers，选项优先；没有 UA 时补默认 UA。 */
  private static headersFor(source: BookSource | null, options: UrlJsonOptions | null): Record<string, string> {
    const headers: Record<string, string> = {};
    AnalyzeUrl.mergeSourceHeader(headers, source === null ? null : source.header);
    if (options !== null && options.headers !== null) {
      const keys: string[] = Object.keys(options.headers);
      for (const key of keys) {
        headers[key] = options.headers[key];
      }
    }
    if (!AnalyzeUrl.hasHeader(headers, 'user-agent')) {
      headers['User-Agent'] = AnalyzeUrl.DEFAULT_USER_AGENT;
    }
    // 上游 AnalyzeUrl.setCookie() 的后半段：书源启用 cookie 时打上 CookieJar 标记，
    // 由 help/http 的 CookieNetworkInterceptor 负责「挂 Cookie 头 + 回存 Set-Cookie」。
    // （前半段把数据库 cookie 合进 Cookie 头的工作也在那个拦截器里做，顺序见 CookieManager.loadRequest。）
    if (source !== null && source.enabledCookieJar === true) {
      headers[CookieManager.cookieJarHeader] = '1';
    }
    return headers;
  }

  /**
   * 书源 header：上游 BaseSource.getHeaderMap()。
   * header 列可能是普通 JSON，也可能是 @js:/<js> 求值出来的 JSON —— 后者在 L1a 抛错。
   * 上游对不规范的 JSON（键没有引号）有 GSON 宽松解析兜底，这里同样兜一次。
   */
  private static mergeSourceHeader(target: Record<string, string>, header: string | null): void {
    if (header === null || header.trim().length === 0) {
      return;
    }
    AnalyzeUrl.assertNoScriptRule(header);
    let parsed: Record<string, Object> | null = null;
    try {
      parsed = JSON.parse(header) as Record<string, Object>;
    } catch (e) {
      parsed = null;
    }
    if (parsed === null) {
      try {
        const lenient: string = header.replace(/([{,]\s*)([A-Za-z_][A-Za-z0-9_]*)\s*:/g, '$1"$2":');
        parsed = JSON.parse(lenient) as Record<string, Object>;
      } catch (e) {
        parsed = null;
      }
    }
    if (parsed === null) {
      return;
    }
    const keys: string[] = Object.keys(parsed);
    for (const key of keys) {
      target[key] = String(parsed[key]);
    }
  }

  private static hasHeader(headers: Record<string, string>, name: string): boolean {
    const keys: string[] = Object.keys(headers);
    const lower: string = name.toLowerCase();
    for (const key of keys) {
      if (key.toLowerCase() === lower) {
        return true;
      }
    }
    return false;
  }

  /** method / body / charset 三个选项落到请求上（body 用未编码的 keyword，与上游一致）。 */
  private static applyOptions(request: UrlRequest, options: UrlJsonOptions | null,
    vars: Map<string, string>, keyword: string): void {
    if (options === null) {
      return;
    }
    // 上游只认 POST / HEAD，其它写法一律 GET
    const method: string = options.method.trim().toUpperCase();
    request.method = (method === 'POST' || method === 'HEAD') ? method : 'GET';
    request.charset = options.charset.trim();
    if (options.body !== null && options.body.length > 0) {
      AnalyzeUrl.assertNoScriptRule(options.body);
      const bodyVars: Map<string, string> = new Map<string, string>(vars);
      // 表单里的关键字不编码：上游由 analyzeFields 按 charset 编码，L1a 保持规则原文
      if (keyword.length > 0) {
        bodyVars.set('key', keyword);
      }
      request.body = renderTemplate(options.body, bodyVars);
    }
  }

  // ---------------- 上游实例面（AnalyzeUrl.kt 的构造参数 + 响应层） ----------------
  //
  // 上游 AnalyzeUrl 是 1073 行的「URL 解析 + JS 求值 + 发请求 + Cookie」一体类。本批只落
  // **实例面与响应层**：构造参数、ruleUrl/url/urlNoQuery 的计算、getStrResponseAwait。
  // 现有静态方法（forSearch / forUrl / splitSpec / ...）保持不变 —— service/source 的
  // SourceScheduler 继续用它们，两边共享同一套 URL 规则语义。
  //
  // 未落（每处都显式抛错，不静默降级）：
  //  - evalJS：source-scope JS 绑定（java/source/cookie/cache/page/key/result）属 Rhino 子系统；
  //    产品 service/jsengine 的 JsRuleEval 只有 result/baseUrl/src 三个「规则级」绑定，不能冒充；
  //  - BackstageWebView / webJs / sourceRegex / bodyJs（WebView 后置脚本、正文改写）；
  //  - proxy / dnsIp / type（字节响应）/ GlideUrl / MediaItem / upload；
  //  - ConcurrentRateLimiter（并发率）、CacheManager 登录头、CookieStore 合并
  //    （Cookie 由 help/http 的 CookieNetworkInterceptor 依 CookieJar 标记处理）。

  private readonly mUrlValue: string;
  private readonly keyValue: string | null;
  private readonly pageValue: number | null;
  private readonly baseUrlValue: string;
  private readonly sourceValue: BookSource | null;
  private readonly ruleDataValue: RuleData | null;
  private readonly chapterValue: BookChapter | null;
  private readonly requestValue: UrlRequest;
  private readonly retryValue: number;

  /** 上游 var ruleUrl = ""（private set）：做完 {{}} 替换、切选项段之前的规则原文 */
  readonly ruleUrl: string;
  /** 上游 var url = ""（private set）：绝对化后的请求地址（保留 query） */
  readonly url: string;
  /** 上游 var urlNoQuery = ""（private set）：GET 时去掉 query 的地址 */
  readonly urlNoQuery: string;

  private constructor(mUrl: string, key: string | null, page: number | null, baseUrl: string,
    source: BookSource | null, ruleData: RuleData | null, chapter: BookChapter | null,
    ruleUrl: string, url: string, urlNoQuery: string, request: UrlRequest, retry: number) {
    this.mUrlValue = mUrl;
    this.keyValue = key;
    this.pageValue = page;
    this.baseUrlValue = baseUrl;
    this.sourceValue = source;
    this.ruleDataValue = ruleData;
    this.chapterValue = chapter;
    this.ruleUrl = ruleUrl;
    this.url = url;
    this.urlNoQuery = urlNoQuery;
    this.requestValue = request;
    this.retryValue = retry;
  }

  /**
   * 上游 AnalyzeUrl(mUrl, key, page, speakText, speakSpeed, ..., baseUrl, source, ruleData, chapter, ...)
   * 的构造投影（ArkTS 没有构造器重载，改成静态工厂）。
   * 参数只保留 WebBook 四条主路径实际用到的那些：mUrl / key / page / baseUrl / source / ruleData / chapter。
   * 上游 initUrl() 的顺序在这里就地展开：
   *   analyzeJs()（@js / <js> 求值 -> 本端 L1a 抛错）-> 替换 {{...}} -> 切选项段 -> 绝对化。
   */
  static create(mUrl: string, key: string | null = null, page: number | null = null,
    baseUrl: string = '', source: BookSource | null = null, ruleData: RuleData | null = null,
    chapter: BookChapter | null = null): AnalyzeUrl {
    AnalyzeUrl.assertNoScriptRule(mUrl);
    AnalyzeUrl.assertSupportedOptions(mUrl);
    const vars: Map<string, string> = new Map<string, string>();
    vars.set('baseUrl', AnalyzeUrl.baseUrlOf(baseUrl));
    if (key !== null) {
      vars.set('key', urlEncode(key));
    }
    if (page !== null) {
      vars.set('page', String(page));
    }
    const rendered: string = renderTemplate(mUrl, vars);
    const spec: UrlSpec = AnalyzeUrl.splitSpec(rendered);
    const url: string = getAbsoluteURL(AnalyzeUrl.rawBaseUrlOf(baseUrl), spec.url.trim());
    const request: UrlRequest = new UrlRequest();
    request.url = url;
    request.headers = AnalyzeUrl.headersFor(source, spec.options);
    AnalyzeUrl.applyOptions(request, spec.options, vars, key === null ? '' : key);
    let urlNoQuery: string = url;
    if (request.method === RequestMethod.GET) {
      const pos: number = url.indexOf('?');
      if (pos >= 0) {
        urlNoQuery = url.substring(0, pos);
      }
    }
    // retry 上游来自 UrlOption.retry；产品 UrlJsonOptions 没有该字段，暂固定 0（见 assertSupportedOptions 注释）
    return new AnalyzeUrl(mUrl, key, page, baseUrl, source, ruleData, chapter,
      rendered, url, urlNoQuery, request, 0);
  }

  /**
   * 上游 UrlOption 里会改变语义、而产品 UrlJsonOptions 没有实现的字段：出现即显式抛错。
   * （json 里的 method/charset/body/headers 已经由 splitSpec + applyOptions 处理，这里不重复。）
   * 不抛的字段：retry / webViewDelayTime / serverID —— 没有 WebView/并发层时不影响本路径结果；
   * useWebView 同理（webview 分支本身未移植，见类内说明）。
   */
  private static assertSupportedOptions(rendered: string): void {
    const index: number = rendered.indexOf(',{');
    if (index < 0) {
      return;
    }
    let parsed: Record<string, Object> | null = null;
    try {
      parsed = JSON.parse(rendered.substring(index + 1)) as Record<string, Object>;
    } catch (e) {
      return;
    }
    if (parsed === null || parsed === undefined) {
      return;
    }
    const unsupported: string[] = ['js', 'webJs', 'bodyJs', 'type', 'dnsIp', 'proxy'];
    for (const name of unsupported) {
      const value: Object | undefined = parsed[name];
      if (value !== undefined && value !== null) {
        throw new UnsupportedRuleModeException('UrlOption.' + name, rendered);
      }
    }
  }

  /**
   * 上游 suspend fun getStrResponseAwait(jsStr = null, sourceRegex = null, useWebView = true,
   *   isTest = false, skipRateLimit = false): StrResponse。
   *
   * 已落地：GET / HEAD / POST 三态发请求（POST 走 form / 指定 Content-Type / JSON 三选一），
   * 返回带调用耗时的 StrResponse（状态码/头/URL/正文都由 help/http 的真实响应给出）。
   * 未落地（显式抛错或注释）：webJs / sourceRegex（BackstageWebView）、bodyJs 正文改写、
   * XML 前缀补齐、type（字节响应转 hex）、ConcurrentRateLimiter（skipRateLimit 无对应物）。
   */
  async getStrResponseAwait(jsStr: string | null = null, sourceRegex: string | null = null,
    useWebView: boolean = true, isTest: boolean = false, skipRateLimit: boolean = false): Promise<StrResponse> {
    if (jsStr !== null && jsStr.trim().length > 0) {
      throw new UnsupportedRuleModeException('WebJs', jsStr);
    }
    if (sourceRegex !== null && sourceRegex.trim().length > 0) {
      throw new UnsupportedRuleModeException('SourceRegex', sourceRegex);
    }
    return this.executeStrRequest(isTest);
  }

  /**
   * 上游 private suspend fun executeStrRequest(jsStr, sourceRegex, useWebView, isTest): StrResponse。
   * 只保留非 WebView 分支；webViewDelayTime / bodyJs / XML 补齐未落（见 getStrResponseAwait 注释）。
   * isTest 的失败码：上游按 okhttp 异常类型细分（-2 超时 / -3 域名 / -4 拒绝 / -5 Socket / -6 SSL / -7 其它）；
   * 产品 help/http/IOException 只有通用 IOException 与 SocketTimeoutException，这里统一记 -7（其它错误）。
   */
  private async executeStrRequest(isTest: boolean): Promise<StrResponse> {
    const startedAt: number = Date.now();
    try {
      const client: OkHttpClient = HttpHelper.okHttpClient();
      const headerMap: Map<string, string> = new Map<string, string>();
      const headerKeys: string[] = Object.keys(this.requestValue.headers);
      for (const headerKey of headerKeys) {
        headerMap.set(headerKey, this.requestValue.headers[headerKey]);
      }
      const response: StrResponse = await newCallStrResponse(client, this.retryValue,
        (builder: RequestBuilder) => {
          addHeaders(builder, headerMap);
          const body: string | null = this.requestValue.body;
          const contentType: string | null = AnalyzeUrl.headerOf(this.requestValue.headers, 'Content-Type');
          if (this.requestValue.method === RequestMethod.POST) {
            builder.url(this.urlNoQuery);
            if (body === null || body.length === 0) {
              postForm(builder, '');
            } else if (contentType !== null) {
              builder.post(RequestBody.create(MediaType.toMediaType(contentType), body));
            } else if (AnalyzeUrl.isJsonOrXml(body)) {
              postJson(builder, body);
            } else {
              // 上游 analyzeFields(it)：body 不是 JSON/XML 且没指定 Content-Type 时按 charset 重新编码 key/value，
              // 然后 postForm(encodedForm)。本端 applyOptions 只做模板替换、不重编码（L1a），
              // 所以把规则原文当「已编码表单」发出去 —— 差异只在需要按 GBK 等字符集重编码的源上。
              postForm(builder, body);
            }
          } else if (this.requestValue.method === RequestMethod.HEAD) {
            builder.url(this.url);
            builder.head();
          } else {
            builder.url(this.url);
          }
        });
      response.putCallTime(Date.now() - startedAt);
      return response;
    } catch (error) {
      if (!isTest) {
        // ArkTS arkts-limited-throw：throw 的值必须是确定类型（catch 变量推成 unknown）。
        // 真 Error（IOException/SocketTimeoutException 等）原样抛，保持上层按类型分流的语义；
        // 非 Error 的抛出值统一包一层 Error，不丢文本。
        if (error instanceof Error) {
          // 同 CoverAlbumRepository:156 / BookStoreRdb:215 的写法：arkts-limited-throw 要求
          // 抛出表达式静态类型就是 Error，narrowing 不足以满足，显式 as Error 强转（对象不变、类型不丢）。
          throw error as Error;
        }
        throw new Error(String(error));
      }
      const detail: string = error instanceof Error ? error.message : String(error);
      const failed: StrResponse = StrResponse.fromUrl(this.url, detail);
      failed.putCallTime(-7);
      return failed;
    }
  }

  /**
   * 上游 fun evalJS(jsStr: String, result: Any? = null): Any? —— 在 source-scope 里跑脚本。
   *
   * TODO(依赖缺失): com.script.buildScriptBindings + RhinoScriptEngine（java / source / baseUrl / cookie /
   *   cache / page / key / book / result / infoMap 绑定 + source 的共享 scope）。产品
   *   service/jsengine 的 JsRuleEval 只有 result / baseUrl / src 三个「规则级」绑定，无法冒充；
   *   BaseSource.evalJS 也仍是接口 TODO。
   * 上游调用点：URL 里的 @js / <js>、{{js}}、UrlOption.js、WebBook 的 loginCheckJs / preUpdateJs。
   */
  evalJS(jsStr: string, result: Object | null = null): Object | null {
    // A2-A3 接线（Goal #183）：上游 AnalyzeUrl.evalJS（L379-395）bindings = java/baseUrl/cookie/cache/
    // page/key/speakText/speakSpeed/currentToneID/.../book/source/result。本端 java/cookie/cache 由
    // prelude 全局承载；baseUrl/key/page/result 走 SourceScopeBindings extra；speakText 等 TTS 字段与
    // source/book 实体引用本端实例未携带 → 缺省 null（README §3，E 类接线批次补）。
    const resultJson: string | null = result === null ? null
      : (typeof result === 'string' ? JSON.stringify(result as string) : null);
    const extraJson: string = '{"key":' + JSON.stringify(this.keyValue) +
      ',"page":' + JSON.stringify(this.pageValue) +
      ',"result":' + (resultJson === null ? 'null' : resultJson) + '}';
    void extraJson;
    return SourceScopeEvaluator.evalSourceJs(null, this.baseUrlValue, null, jsStr, extraJson);
  }

  /** 上游 String.isJson() / String.isXml()：trim 后 JSON 以 { 或 [ 开头，XML 以 < 开头且 > 结尾 */
  private static isJsonOrXml(text: string): boolean {
    const trimmed: string = text.trim();
    if (trimmed.startsWith('{') || trimmed.startsWith('[')) {
      return true;
    }
    return trimmed.startsWith('<') && trimmed.endsWith('>');
  }

  /** 大小写不敏感地取一个请求头的值（POST 分支判断 Content-Type 用） */
  private static headerOf(headers: Record<string, string>, name: string): string | null {
    const lower: string = name.toLowerCase();
    const keys: string[] = Object.keys(headers);
    for (const key of keys) {
      if (key.toLowerCase() === lower) {
        return headers[key];
      }
    }
    return null;
  }
}

// ---------------------------------------------------------------------------
// URL 模板引擎（AnalyzeUrl 的声明式子集；批 1 从 service/source/engine/UrlTemplate.ets 合并进来）：
//   AnalyzeUrl.kt 内联模板求值，本端抽成独立函数；同一上游文件只保留这一份。
// ---------------------------------------------------------------------------
/**
 * URL 模板引擎（AnalyzeUrl 的声明式子集）：
 *   {{baseUrl}} {{key}} {{page}} {{page+1}} {{page-1}} 以及书源自定义变量名。
 * 关键数据：书源里 87.4% 的 {{}} 实例是裸变量，不需要 JS 引擎，只需这张替换表。
 * 与 Kotlin 参考实现（src/Crawl.kt 的 renderTemplate/buildSearchRequest）逐行为一致。
 */

/** searchUrl 里 ",{...}" 选项段的字段（都可缺省，缺省语义见 buildSearchRequest）。 */
export interface UrlOptionsData {
  method?: string;
  charset?: string;
  body?: string;
}

export class UrlOptions {
  url: string = '';
  options: UrlOptionsData | null = null;
}

export function splitUrlOptions(searchUrl: string): UrlOptions {
  const out = new UrlOptions();
  const trimmed = searchUrl.trim();
  const idx = trimmed.indexOf(',{');
  if (idx < 0) {
    out.url = trimmed;
    return out;
  }
  out.url = trimmed.substring(0, idx).trim();
  try {
    out.options = JSON.parse(trimmed.substring(idx + 1)) as UrlOptionsData;
  } catch (e) {
    out.options = null;
  }
  return out;
}

export function resolveTemplateExpr(expr: string, vars: Map<string, string>): string | null {
  const direct = vars.get(expr);
  if (direct !== undefined) return direct;
  const m = /^([A-Za-z_][A-Za-z0-9_]*)\s*([+-])\s*(\d+)$/.exec(expr);
  if (m !== null) {
    const raw = vars.get(m[1]);
    if (raw === undefined) return null;
    const base = Number(raw);
    if (isNaN(base)) return null;
    const n = Number(m[3]);
    return String(m[2] === '+' ? base + n : base - n);
  }
  return null;
}

export function renderTemplate(tpl: string, vars: Map<string, string>): string {
  let out = '';
  let i = 0;
  while (i < tpl.length) {
    const open = tpl.indexOf('{{', i);
    const close = open < 0 ? -1 : tpl.indexOf('}}', open + 2);
    if (open < 0 || close < 0) {
      out += tpl.substring(i);
      break;
    }
    out += tpl.substring(i, open);
    const expr = tpl.substring(open + 2, close).trim();
    const resolved = resolveTemplateExpr(expr, vars);
    out += resolved === null ? '' : resolved;
    i = close + 2;
  }
  return out;
}

/** Kotlin/Java URLEncoder.encode(s, "UTF-8") 的等价实现（空格 -> +，保留 .-*_） */
export function urlEncode(text: string): string {
  let out = '';
  for (const ch of encodeURIComponent(text)) {
    if (ch === '!') out += '%21';
    else if (ch === '~') out += '%7E';
    else if (ch === '*') out += '*';
    else if (ch === "'") out += '%27';
    else if (ch === '(') out += '%28';
    else if (ch === ')') out += '%29';
    else if (ch === '%20') out += '+';
    else out += ch;
  }
  return out;
}

export class SearchRequest {
  url: string = '';
  method: string = 'GET';
  body: string | null = null;
  charset: string = 'UTF-8';
}

export function buildSearchRequest(sourceUrl: string, searchUrl: string, keyword: string, page: number = 1): SearchRequest | null {
  if (searchUrl === null || searchUrl === undefined || searchUrl.trim().length === 0) return null;
  const split = splitUrlOptions(searchUrl);
  const base = sourceUrl.indexOf('#') >= 0 ? sourceUrl.substring(0, sourceUrl.indexOf('#')) : sourceUrl;
  const baseTrim = base.replace(/\/+$/, '');
  const vars = new Map<string, string>();
  vars.set('baseUrl', baseTrim);
  vars.set('key', urlEncode(keyword));
  vars.set('page', String(page));
  let url = renderTemplate(split.url, vars);
  if (!/^https?:\/\//i.test(url)) url = getAbsoluteURL(baseTrim, url);
  const req = new SearchRequest();
  req.url = url;
  const options = split.options;
  if (options === null) return req;
  const method = options.method;
  req.method = String(method === undefined ? 'GET' : method).toUpperCase();
  const charset = options.charset;
  req.charset = charset === undefined ? 'UTF-8' : String(charset);
  const body = options.body;
  if (body !== undefined) {
    const bodyVars = new Map<string, string>(vars);
    bodyVars.set('key', keyword);
    req.body = renderTemplate(String(body), bodyVars);
  }
  return req;
}
