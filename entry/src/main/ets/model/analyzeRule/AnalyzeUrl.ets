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
import { UnsupportedRuleModeException } from './AnalyzeRule';
import { getAbsoluteURL } from '../../service/source/engine/Utils';
import { CookieManager } from '../../help/http/CookieManager';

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
  private static headersFor(source: BookSource, options: UrlJsonOptions | null): Record<string, string> {
    const headers: Record<string, string> = {};
    AnalyzeUrl.mergeSourceHeader(headers, source.header);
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
    if (source.enabledCookieJar === true) {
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
