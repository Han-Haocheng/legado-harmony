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
 *  - @js: / <js> / {{js}} / UrlOption.js / bodyJs 已支持真实求值（#276：evalUrlJs 走
 *    service/jsengine QuickJS + prelude 宿主对象 java/cookie/cache/source）；@webjs: / @XPath: /
 *    UrlOption.type|dnsIp|proxy 仍显式抛 UnsupportedRuleModeException，不静默返回空串；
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
import { UnsupportedRuleModeException } from './AnalyzeRule';
import { RuleData } from './RuleData';
import { getAbsoluteURL } from '../../utils/NetworkUtils';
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
import { evalBindingsJson } from '../../service/jsengine/SourceScopeBindings';
import { Logger } from '../../utils/AppLog';

/** searchUrl 里 ',{...}' 选项段（上游 UrlOption 的声明式子集）。 */
export class UrlJsonOptions {
  method: string = '';
  charset: string = '';
  body: string | null = null;
  headers: Record<string, string> | null = null;
  /** UrlOption.js：url 组装完后再 evalJS(js, url) 覆写 url（上游 AnalyzeUrl.kt:278-280）。 */
  js: string = '';
  /** UrlOption.bodyJs：响应正文 evalJS(bodyJs, body) 改写（上游 AnalyzeUrl.kt:523-525）。 */
  bodyJs: string = '';
  /** UrlOption.serverID：服务器 id（上游 AnalyzeUrl.kt:918,1037-1043；字符串/数字 -> number，空/非法 -> null）。 */
  serverID: number | null = null;
}

/** 切分后的 URL 规则：地址部分 + 选项部分。 */
export class UrlSpec {
  url: string = '';
  options: UrlJsonOptions | null = null;
}

/** buildRequest 的产出（ArkTS 禁多返回值，用具名小类承载）。 */
class BuiltUrlRequest {
  request: UrlRequest = new UrlRequest();
  ruleUrl: string = '';
}

/** 一次待发送请求。charset 为空串 = 由 HttpFetcher 按响应头/meta 探测。 */
export class UrlRequest {
  url: string = '';
  method: string = 'GET';
  body: string | null = null;
  charset: string = '';
  headers: Record<string, string> = {};
  /** UrlOption.bodyJs：响应正文 JS 重算（getStrResponseAwait / SourceScheduler.requestPage 应用）。 */
  bodyJs: string | null = null;
  /** UrlOption.serverID（上游 AnalyzeUrl.kt:141,279）：请求携带的服务器 id，AnalyzeUrl.serverID 从此读取。 */
  serverID: number | null = null;
}

const WEBJS_RULE: RegExp = /@webjs:/i;
const XPATH_PREFIX: RegExp = /^\s*@xpath:/i;
/** 上游 AppPattern.JS_PATTERN（IGNORE_CASE）：<js>…</js> 或 @js:… 的 URL 级 JS 段。 */
const URL_JS_PATTERN: RegExp = /<js>([\w\W]*?)<\/js>|@js:([\w\W]*)/gi;
/** 上游 AnalyzeUrl.pagePattern（AnalyzeUrl.kt:800）：<(.*?)> 页号列表。 */
const URL_PAGE_PATTERN: RegExp = /<(.*?)>/g;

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
   * 搜索请求：searchUrl（JS 段 + 模板 + JSON 选项）-> UrlRequest。
   * page 从 1 开始，与上游一致（{{page}} 是当前页，{{page+1}} 是下一页）。
   * #276：上游 initUrl 顺序（analyzeJs -> replaceKeyPageJs -> analyzeUrl）由 buildRequest 统一承载。
   */
  static forSearch(source: BookSource, keyword: string, page: number = 1): UrlRequest {
    const raw: string = source.searchUrl === null ? '' : source.searchUrl;
    if (raw.trim().length === 0) {
      throw new Error('书源未配置 searchUrl: ' + source.bookSourceUrl);
    }
    return AnalyzeUrl.buildRequest(raw, keyword, page, source.bookSourceUrl, source).request;
  }

  /**
   * 已知地址（详情页 / 目录 / 章节 / 翻页地址）-> UrlRequest。
   * baseUrl 用来补全相对地址；地址末尾若还带 ',{...}' 选项段，同样被解析。
   * #276：与 forSearch/create 共用 buildRequest 管线（@js:/<js>/{{js}}/UrlOption.js/bodyJs 一致生效）。
   */
  static forUrl(source: BookSource, url: string, baseUrl: string): UrlRequest {
    return AnalyzeUrl.buildRequest(url, null, null, baseUrl, source).request;
  }

  /**
   * 上游 initUrl()（AnalyzeUrl.kt L160-296）的就地展开：analyzeJs()（@js:/<js> 求值）->
   * replaceKeyPageJs()（{{js}} / <pages>）-> assertSupportedOptions -> 切选项段 ->
   * 普通变量渲染 -> 绝对化 -> header -> applyOptions（UrlOption.js 重算 url）。
   */
  private static buildRequest(mUrl: string, key: string | null, page: number | null,
    baseUrl: string, source: BookSource | null): BuiltUrlRequest {
    AnalyzeUrl.assertNoWebViewRule(mUrl);
    const base: string = AnalyzeUrl.baseUrlOf(baseUrl);
    let text: string = AnalyzeUrl.analyzeJsInText(mUrl, source, base, key, page);
    const vars: Map<string, string> = AnalyzeUrl.templateVars(base, key, page);
    text = AnalyzeUrl.replaceKeyPageJsInText(text, source, base, key, page, vars);
    AnalyzeUrl.assertSupportedOptions(text);
    // 先切选项段再渲染普通变量：body 里的 {{key}} 由 applyOptions 用未编码 keyword 渲染
    // （上游 analyzeFields 语义，golden chained-01 的 'searchkey=剑' 原文口径）。
    const spec: UrlSpec = AnalyzeUrl.splitSpec(text);
    const url: string = getAbsoluteURL(AnalyzeUrl.rawBaseUrlOf(baseUrl), renderTemplate(spec.url, vars).trim());
    const request: UrlRequest = new UrlRequest();
    request.url = url;
    request.headers = AnalyzeUrl.headersFor(source, spec.options);
    AnalyzeUrl.applyOptions(request, spec.options, vars, key === null ? '' : key, page, source, base);
    const built: BuiltUrlRequest = new BuiltUrlRequest();
    built.request = request;
    built.ruleUrl = text;
    return built;
  }

  /** baseUrl/key/page 渲染表（{{}} 普通变量；urlEncode 时机与既有 golden 一致）。 */
  private static templateVars(baseUrl: string, key: string | null, page: number | null): Map<string, string> {
    const vars: Map<string, string> = new Map<string, string>();
    vars.set('baseUrl', baseUrl);
    if (key !== null) {
      vars.set('key', urlEncode(key));
    }
    if (page !== null) {
      vars.set('page', String(page));
    }
    return vars;
  }

  /**
   * URL 级 WebView 面（@webjs:）与 XPath 前缀显式抛错（WebView 未移植，known-deviations）。
   * @js: / <js> 不再拦：forSearch/forUrl/create 走 analyzeJsInText 真实求值（#276）。
   * 与 engine/AnalyzeRule 的判定保持一致（@XPath: 前缀大小写不敏感），
   * 但不把「以 / 开头」当 XPath —— 那在 URL 里是根路径。
   */
  static assertNoWebViewRule(raw: string): void {
    if (WEBJS_RULE.test(raw)) {
      throw new UnsupportedRuleModeException('WebJs', raw);
    }
    if (XPATH_PREFIX.test(raw)) {
      throw new UnsupportedRuleModeException('XPath', raw);
    }
  }

  /**
   * URL 级 JS 求值门面（#276）：上游 AnalyzeUrl.evalJS（L379-395）的宿主面。
   * bindings：baseUrl（evalSourceJs 注入）+ key/page/result（evalBindingsJson）+
   * source 上下文（sourceCtxJson，prelude source 对象读）+ java/cookie/cache（prelude 宿主对象）。
   * book/chapter 实体位与 speakText 等 TTS 字段本端不绑（缺省 null/''，known-deviations）。
   */
  static evalUrlJs(jsStr: string, result: Object | null, source: BookSource | null,
    baseUrl: string, key: string | null, page: number | null): string | null {
    const evaluated: Object | null = SourceScopeEvaluator.evalSourceJs(
      source === null ? null : source.jsLib, baseUrl, null, jsStr,
      evalBindingsJson(source === null ? '' : source.bookSourceName,
        source === null ? '' : source.bookSourceUrl,
        source === null ? '' : source.getVariable(), key, page, result));
    return evaluated === null || evaluated === undefined ? null : String(evaluated);
  }

  /** 上游 Any?.toString() 的容错形态：null/undefined → ''。 */
  private static toStr(value: Object | null): string {
    return value === null || value === undefined ? '' : String(value);
  }

  /**
   * 上游 private fun analyzeJs()（AnalyzeUrl.kt L176-198）的端口：扫描 <js>…</js> / @js:… 段，
   * 段间非空文本把当前 result 以 @result 占位代入，再 evalJS(js, result).toString()；result 初始 = 原文。
   * 上游 evalJS 结果为 null 时此处是 .toString() 的 NPE —— 本端显式报错（同一失败语义、错误可读）。
   */
  static analyzeJsInText(text: string, source: BookSource | null, baseUrl: string,
    key: string | null, page: number | null): string {
    const pattern: RegExp = new RegExp(URL_JS_PATTERN.source, 'gi');
    let start: number = 0;
    let result: string = text;
    let match: RegExpExecArray | null = pattern.exec(text);
    while (match !== null) {
      if (match.index > start) {
        const prefix: string = text.substring(start, match.index).trim();
        if (prefix.length > 0) {
          result = AnalyzeUrl.replaceResultToken(prefix, result);
        }
      }
      const script: string = (match[2] !== undefined && match[2].length > 0)
        ? match[2]
        : (match[1] === undefined ? '' : match[1]);
      const evaluated: string | null = AnalyzeUrl.evalUrlJs(script, result, source, baseUrl, key, page);
      if (evaluated === null) {
        throw new Error('analyzeJs: URL 级 JS 规则求值为 null（上游 AnalyzeUrl.kt:186 同位置抛 NPE）: '
          + script.substring(0, 80));
      }
      result = evaluated;
      start = match.index + match[0].length;
      match = pattern.exec(text);
    }
    if (text.length > start) {
      const tail: string = text.substring(start).trim();
      if (tail.length > 0) {
        result = AnalyzeUrl.replaceResultToken(tail, result);
      }
    }
    return result;
  }

  /** 上游 String.replace("@result", result)：字面量全量替换（JS replace 只换首个，split/join 等价）。 */
  private static replaceResultToken(segment: string, result: string): string {
    return segment.split('@result').join(result);
  }

  /**
   * 上游 private fun replaceKeyPageJs()（AnalyzeUrl.kt L200-232）：非 renderTemplate 可解析的 {{…}}
   * 内嵌表达式走 evalJS（?: ''）；<(.*?)> 页号列表按 page 取第 page 项（越界取末项，同上游）。
   * baseUrl/key/page 普通变量留给 renderTemplate（urlEncode 时机与 golden 一致）。
   */
  static replaceKeyPageJsInText(text: string, source: BookSource | null, baseUrl: string,
    key: string | null, page: number | null, vars: Map<string, string>): string {
    let out: string = text;
    if (out.indexOf('{{') >= 0 && out.indexOf('}}') >= 0) {
      const inline: RegExp = new RegExp('\\{\\{([\\w\\W]*?)\\}\\}', 'g');
      const tokens: string[] = [];
      let scan: RegExpExecArray | null = inline.exec(out);
      while (scan !== null) {
        if (resolveTemplateExpr(scan[1], vars) === null && tokens.indexOf(scan[0]) < 0) {
          tokens.push(scan[0]);
        }
        scan = inline.exec(out);
      }
      for (const token of tokens) {
        const expr: string = token.substring(2, token.length - 2);
        const evaluated: Object | null = SourceScopeEvaluator.evalSourceJs(
          source === null ? null : source.jsLib, baseUrl, null, expr,
          evalBindingsJson(source === null ? '' : source.bookSourceName,
            source === null ? '' : source.bookSourceUrl,
            source === null ? '' : source.getVariable(), key, page, null));
        out = out.split(token).join(AnalyzeUrl.toStr(evaluated));
      }
    }
    if (page !== null) {
      const pagePattern: RegExp = new RegExp(URL_PAGE_PATTERN.source, 'g');
      let pageMatch: RegExpExecArray | null = pagePattern.exec(out);
      let rebuilt: string = '';
      let last: number = 0;
      while (pageMatch !== null) {
        const pages: string[] = pageMatch[1].split(',');
        const index: number = page < pages.length ? page - 1 : pages.length - 1;
        const chosen: string = index >= 0 && index < pages.length ? pages[index].trim() : '';
        rebuilt += out.substring(last, pageMatch.index) + chosen;
        last = pageMatch.index + pageMatch[0].length;
        pageMatch = pagePattern.exec(out);
      }
      rebuilt += out.substring(last);
      out = rebuilt;
    }
    return out;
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
    if (parsed['js'] !== undefined) {
      options.js = String(parsed['js']);
    }
    if (parsed['bodyJs'] !== undefined) {
      options.bodyJs = String(parsed['bodyJs']);
    }
    if (parsed['serverID'] !== undefined) {
      options.serverID = AnalyzeUrl.parseServerId(parsed['serverID']);
    }
    return options;
  }

  /**
   * 上游 UrlOption.setServerID(value: String?)（AnalyzeUrl.kt:1037-1043）：
   *   serverID = if (value.isNullOrBlank()) null else value.toLong()
   * 本端同时接受 JSON 数字（GSON 把数字/数字串都绑到 Long?）与整数字符串；空串/非法 -> null。
   */
  private static parseServerId(value: Object | null): number | null {
    if (value === null || value === undefined) {
      return null;
    }
    if (typeof value === 'number') {
      return Math.trunc(value as number);
    }
    if (typeof value === 'string') {
      const text: string = (value as string).trim();
      if (text.length === 0) {
        return null;
      }
      const parsed: number = Number(text);
      return Number.isFinite(parsed) ? Math.trunc(parsed) : null;
    }
    return null;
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

  /** 书源 header 列（JSON 对象字符串 / @js: 规则）+ 选项 headers，选项优先；没有 UA 时补默认 UA。 */
  private static headersFor(source: BookSource | null, options: UrlJsonOptions | null): Record<string, string> {
    const headers: Record<string, string> = {};
    AnalyzeUrl.mergeSourceHeader(headers, source === null ? null : source.header, source,
      AnalyzeUrl.baseUrlOf(source === null ? '' : source.bookSourceUrl));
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
   * 书源 header：上游 BaseSource.getHeaderMap()（BaseSource.kt L102-124）。
   * header 列可能是普通 JSON，也可能是 @js:/<js> 求值出来的 JSON —— 后者本端走 evalUrlJs 真实求值（#276）；
   * 求值/解析失败 → 记日志并跳过 header 规则（上游 catch { AppLog.put("执行请求头规则出错") }，不抛）。
   * 上游对不规范的 JSON（键没有引号）有 GSON 宽松解析兜底，这里同样兜一次。
   */
  private static mergeSourceHeader(target: Record<string, string>, header: string | null,
    source: BookSource | null, baseUrl: string): void {
    if (header === null || header.trim().length === 0) {
      return;
    }
    let headerText: string = header;
    const trimmed: string = header.trim();
    if (/^@js:/i.test(trimmed) || /^<js>/i.test(trimmed)) {
      if (source === null) {
        // 上游入口是 source.getHeaderMap()（source-scope evalJS）；无 source 时上游根本不取 header。
        return;
      }
      const jsStr: string = /^@js:/i.test(trimmed)
        ? trimmed.substring(4)
        : trimmed.substring(4, trimmed.lastIndexOf('<'));
      try {
        const evaluated: string | null = AnalyzeUrl.evalUrlJs(jsStr, null, source, baseUrl, null, null);
        headerText = evaluated === null ? '' : evaluated;
      } catch (error) {
        Logger.warn('执行请求头规则出错: ' + (error instanceof Error ? error.message : String(error)));
        return;
      }
    }
    let parsed: Record<string, Object> | null = null;
    try {
      parsed = JSON.parse(headerText) as Record<string, Object>;
    } catch (e) {
      parsed = null;
    }
    if (parsed === null) {
      try {
        const lenient: string = headerText.replace(/([{,]\s*)([A-Za-z_][A-Za-z0-9_]*)\s*:/g, '$1"$2":');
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

  /** method / body / charset / js / bodyJs 落到请求上（body 用未编码的 keyword，与上游一致）。 */
  private static applyOptions(request: UrlRequest, options: UrlJsonOptions | null,
    vars: Map<string, string>, keyword: string, page: number | null,
    source: BookSource | null, baseUrl: string): void {
    if (options === null) {
      return;
    }
    // 上游只认 POST / HEAD，其它写法一律 GET
    const method: string = options.method.trim().toUpperCase();
    request.method = (method === 'POST' || method === 'HEAD') ? method : 'GET';
    request.serverID = options.serverID;
    request.charset = options.charset.trim();
    if (options.body !== null && options.body.length > 0) {
      const bodyVars: Map<string, string> = new Map<string, string>(vars);
      // 表单里的关键字不编码：上游由 analyzeFields 按 charset 编码，本端保持规则原文
      if (keyword.length > 0) {
        bodyVars.set('key', keyword);
      }
      request.body = renderTemplate(options.body, bodyVars);
    }
    if (options.bodyJs !== null && options.bodyJs.length > 0) {
      // 上游 option.getBodyJs()：响应正文 evalJS(bodyJs, body) 改写（getStrResponseAwait 尾部应用）
      request.bodyJs = options.bodyJs;
    }
    if (options.js !== null && options.js.length > 0) {
      // 上游 analyzeUrl()：option.getJs()?.let { evalJS(it, url)?.toString()?.let { url = it } }
      // （AnalyzeUrl.kt:278-280；evalJS 结果非 null 就覆写 url，含空串 —— 上游语义照抄）
      const rewritten: string | null = AnalyzeUrl.evalUrlJs(options.js, request.url, source, baseUrl,
        keyword.length > 0 ? keyword : null, page);
      if (rewritten !== null) {
        request.url = rewritten;
      }
    }
  }

  // ---------------- 上游实例面（AnalyzeUrl.kt 的构造参数 + 响应层） ----------------
  //
  // 上游 AnalyzeUrl 是 1073 行的「URL 解析 + JS 求值 + 发请求 + Cookie」一体类。本端已落
  // 实例面、响应层与 URL 级 JS 管线（analyzeJs / {{js}} / <pages> / UrlOption.js / bodyJs，#276）；
  // 静态面（forSearch / forUrl）与实例面共用 buildRequest 同一条管线。
  //
  // 仍未落（每处都显式抛错，不静默降级）：
  //  - @webjs: / webJs / sourceRegex（BackstageWebView / WebView 后置脚本）；
  //  - proxy / dnsIp / type（字节响应）/ GlideUrl / MediaItem / upload；
  //  - ConcurrentRateLimiter（并发率）、CacheManager 登录头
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
  /** 上游 var serverID: Long?（AnalyzeUrl.kt:141，private set）：从 UrlOption.serverID 解析（:279）。 */
  readonly serverID: number | null;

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
    this.serverID = request.serverID;
  }

  /**
   * 上游 AnalyzeUrl(mUrl, key, page, speakText, speakSpeed, ..., baseUrl, source, ruleData, chapter, ...)
   * 的构造投影（ArkTS 没有构造器重载，改成静态工厂）。
   * 参数只保留 WebBook 四条主路径实际用到的那些：mUrl / key / page / baseUrl / source / ruleData / chapter。
   * 上游 initUrl() 顺序由 buildRequest 统一承载：
   *   analyzeJs()（@js / <js> 求值，#276）-> {{js}}/<pages> -> 切选项段 -> 绝对化 -> UrlOption.js/bodyJs。
   */
  static create(mUrl: string, key: string | null = null, page: number | null = null,
    baseUrl: string = '', source: BookSource | null = null, ruleData: RuleData | null = null,
    chapter: BookChapter | null = null): AnalyzeUrl {
    const built: BuiltUrlRequest = AnalyzeUrl.buildRequest(mUrl, key, page, baseUrl, source);
    const request: UrlRequest = built.request;
    let urlNoQuery: string = request.url;
    if (request.method === RequestMethod.GET) {
      const pos: number = request.url.indexOf('?');
      if (pos >= 0) {
        urlNoQuery = request.url.substring(0, pos);
      }
    }
    // retry 上游来自 UrlOption.retry；产品 UrlJsonOptions 没有该字段，暂固定 0（见 assertSupportedOptions 注释）
    return new AnalyzeUrl(mUrl, key, page, baseUrl, source, ruleData, chapter,
      built.ruleUrl, request.url, urlNoQuery, request, 0);
  }

  /**
   * 上游 UrlOption 里会改变语义、而产品 UrlJsonOptions 没有实现的字段：出现即显式抛错。
   * （method/charset/body/headers/js/bodyJs 已由 splitSpec + applyOptions + 响应层处理，这里不重复；
   * #276：'js'（url 重算）与 'bodyJs'（正文重算）从抛错清单移除。）
   * 不抛的字段：retry / webViewDelayTime —— 没有 WebView/并发层时不影响本路径结果；
   * serverID 已在 parseOptions 解析为 UrlJsonOptions.serverID 并经请求落到 AnalyzeUrl.serverID（上游 :141/:279）；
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
    const unsupported: string[] = ['webJs', 'type', 'dnsIp', 'proxy'];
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
    const response: StrResponse = await this.executeStrRequest(isTest);
    if (this.requestValue.bodyJs === null || this.requestValue.bodyJs.length === 0) {
      return response;
    }
    // 上游 executeStrRequest 尾部（AnalyzeUrl.kt:520-526）：bodyJs 非空 -> body = evalJS(bodyJs, it.body)
    const evaluated: string | null = AnalyzeUrl.evalUrlJs(this.requestValue.bodyJs, response.body,
      this.sourceValue, this.baseUrlValue, this.keyValue, this.pageValue);
    if (evaluated === null) {
      return response;
    }
    return StrResponse.fromRaw(response.rawResponse(), evaluated);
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
   * 上游 fun evalJS(jsStr: String, result: Any? = null): Any? —— 在 source-scope 里跑脚本（#276 已接线）。
   * bindings：java/cookie/cache（prelude 宿主对象）+ baseUrl（evalSourceJs 注入）+ key/page/result +
   * source 上下文（sourceCtxJson：name/sourceUrl/variable，prelude source 对象读）。
   * 未绑定（显式缺口，known-deviations）：book/chapter 实体引用、speakText 等 TTS 字段、infoMap。
   * 上游调用点：URL 里的 @js / <js>、{{js}}、UrlOption.js、WebBook 的 loginCheckJs / preUpdateJs。
   */
  evalJS(jsStr: string, result: Object | null = null): Object | null {
    const source: BookSource | null = this.sourceValue;
    return SourceScopeEvaluator.evalSourceJs(
      source === null ? null : source.jsLib, this.baseUrlValue, null, jsStr,
      evalBindingsJson(source === null ? '' : source.bookSourceName,
        source === null ? '' : source.bookSourceUrl,
        source === null ? '' : source.getVariable(),
        this.keyValue, this.pageValue, result));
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
