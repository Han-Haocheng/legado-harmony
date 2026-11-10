/**
 * 书源网络层：@kit.NetworkKit(http) 的 Promise 封装。
 *
 * 职责边界：
 *  - 只做「发请求 + 拿字节 + 按字符集解码」；不构造 URL、不解析 HTML（那是 AnalyzeUrl / 规则引擎的事）。
 *  - 全部 async/Promise（@ohos.net.http 只有 Promise / callback 形态，没有同步 API）。
 *  - 并发上限默认 4：书源搜索会同时打多个源、一个源的目录/正文翻页也会并发，直接裸发会打爆
 *    连接池与站点限流；上限放在这一层，调用方不用各自节流。
 *  - 网络错误重试 1 次（连接失败 / 超时 / DNS 失败等 Promise reject）；HTTP 4xx / 5xx 是**协议结果**，
 *    不重试，原样返回 code 让上层按书源统计失败率。
 *
 * 字符集（上游 AnalyzeUrl 的对应点）：
 *  - 请求方显式指定（书源 URL JSON 选项 "charset"，或 HTTP 头）优先；
 *  - 其次响应头 content-type: charset=...；
 *  - 其次页面开头的 BOM / <meta charset> / <?xml encoding=?>（GBK 站点大量在 meta 里声明）；
 *  - 都没有则 UTF-8。
 *  解码走 util.TextDecoder（支持 gbk / gb18030 / gb2312 / big5 …），不引第三方 iconv。
 *  用 ARRAY_BUFFER 拿原始字节再自己解码 —— http 模块的 STRING 形态由系统按 UTF-8 猜，GBK 必然乱码。
 *
 * 已知平台差异（相对上游 AnalyzeUrl）：
 *  - @ohos.net.http 不回传重定向后的最终 URL，HttpResult.url 只能是请求 URL；重定向链由系统跟随，
 *    书源规则里的 {{baseUrl}} / 相对地址仍以请求 URL 为基准（上游用 HttpURLConnection.getURL()）。
 *  - 上游的 CookieJar（enabledCookieJar）、登录头、webView 抓取、@js:/@webjs: 规则都不在 L1a 范围。
 */
import { http } from '@kit.NetworkKit';
import { util } from '@kit.ArkTS';
import { Logger } from '../../../common/Logger';

/** 一次抓取请求。charset 为空串表示「按响应头 / 页面 meta 探测」。 */
export class HttpRequestParams {
  url: string = '';
  /** 'GET' / 'POST' / ...（大小写不敏感，未知方法按 GET 处理） */
  method: string = 'GET';
  headers: Record<string, string> | null = null;
  body: string | null = null;
  /** 显式字符集（如 'gbk'）；空串 = 自动探测 */
  charset: string = '';
  /** 连接 + 读取超时，默认 30s（上游 OkHttp 默认 10s connect / 30s read，这里合成一个值） */
  timeoutMs: number = 30000;
}

/** 抓取结果。code 是 HTTP 状态码；body 已按字符集解码。 */
export class HttpResult {
  code: number = 0;
  /** 响应头，键统一小写 */
  headers: Record<string, string> = {};
  body: string = '';
  /** 请求 URL（见文件头：拿不到重定向后的最终地址） */
  url: string = '';
}

/**
 * 传输契约。SourceScheduler 只依赖这三个成员，不直接碰 @ohos.net.http；
 * 离线验证（.refs/source-scheduler/）用读本地 HTML 的实现替换它。
 */
export interface HttpTransport {
  fetch(params: HttpRequestParams): Promise<HttpResult>;
}

/** 传输层失败（网络错误重试后仍失败，或请求参数不合法）。 */
export class HttpError extends Error {
  readonly url: string;

  constructor(message: string, url: string) {
    super(message);
    this.name = 'HttpError';
    this.url = url;
  }
}

/**
 * 计数信号量：限制同时进行的请求数。
 * 槽位在 release 时直接转交给等待者（active 不变），没有等待者才真正归还。
 */
export class AsyncSemaphore {
  private readonly capacity: number;
  private active: number = 0;
  private readonly waiters: Array<() => void> = [];

  constructor(capacity: number) {
    this.capacity = capacity < 1 ? 1 : capacity;
  }

  acquire(): Promise<void> {
    if (this.active < this.capacity) {
      this.active += 1;
      return Promise.resolve();
    }
    return new Promise<void>((resolve: () => void) => {
      this.waiters.push(resolve);
    });
  }

  release(): void {
    const next: (() => void) | undefined = this.waiters.shift();
    if (next !== undefined) {
      next();
      return;
    }
    if (this.active > 0) {
      this.active -= 1;
    }
  }
}

/** 字符集别名归一：只处理真实书源里出现的写法，其余原样交给 TextDecoder 校验。 */
function normalizeCharset(name: string): string {
  let value: string = name.trim().toLowerCase();
  if (value.length >= 2 && value.startsWith('"') && value.endsWith('"')) {
    value = value.substring(1, value.length - 1);
  }
  if (value.length >= 2 && value.startsWith("'") && value.endsWith("'")) {
    value = value.substring(1, value.length - 1);
  }
  if (value === 'utf8') return 'utf-8';
  if (value === 'gbk' || value === 'gb2312' || value === 'gb18030' || value === 'cp936') return 'gbk';
  return value;
}

/** content-type: text/html; charset=gbk */
const CONTENT_TYPE_CHARSET: RegExp = /charset\s*=\s*["']?\s*([a-zA-Z0-9_:.\-]+)/i;
/** <meta charset="gbk"> / <meta http-equiv="Content-Type" content="text/html; charset=gbk"> */
const META_CHARSET: RegExp = /<meta[^>]+charset\s*=\s*["']?\s*([a-zA-Z0-9_:.\-]+)/i;
/** <?xml version="1.0" encoding="gbk"?> */
const XML_ENCODING: RegExp = /<\?xml[^>]+encoding\s*=\s*["']([a-zA-Z0-9_:.\-]+)["']/i;

export class HttpFetcher implements HttpTransport {
  /** 书源并发上限（也用作七猫/起点这类限流站点的保护值） */
  static readonly MAX_CONCURRENCY: number = 4;
  /** 默认超时 30s */
  static readonly DEFAULT_TIMEOUT_MS: number = 30000;
  /** meta 只在页面开头找，避免整页正则扫描 */
  private static readonly META_SNIFF_BYTES: number = 4096;

  private readonly limiter: AsyncSemaphore;
  private readonly defaultTimeoutMs: number;

  constructor(maxConcurrency: number = HttpFetcher.MAX_CONCURRENCY,
    defaultTimeoutMs: number = HttpFetcher.DEFAULT_TIMEOUT_MS) {
    this.limiter = new AsyncSemaphore(maxConcurrency);
    this.defaultTimeoutMs = defaultTimeoutMs < 1 ? HttpFetcher.DEFAULT_TIMEOUT_MS : defaultTimeoutMs;
  }

  async get(url: string, headers: Record<string, string> | null = null,
    charset: string = ''): Promise<HttpResult> {
    return this.fetch(HttpFetcher.getRequest(url, headers, charset));
  }

  async post(url: string, body: string, headers: Record<string, string> | null = null,
    charset: string = ''): Promise<HttpResult> {
    return this.fetch(HttpFetcher.postRequest(url, body, headers, charset));
  }

  /** 便捷构造：GET 请求参数（SourceScheduler 也用它拼 AnalyzeUrl 的结果） */
  static getRequest(url: string, headers: Record<string, string> | null = null,
    charset: string = ''): HttpRequestParams {
    const params = new HttpRequestParams();
    params.url = url;
    params.method = 'GET';
    params.headers = headers;
    params.charset = charset;
    return params;
  }

  /** 便捷构造：POST 请求参数 */
  static postRequest(url: string, body: string, headers: Record<string, string> | null = null,
    charset: string = ''): HttpRequestParams {
    const params = new HttpRequestParams();
    params.url = url;
    params.method = 'POST';
    params.body = body;
    params.headers = headers;
    params.charset = charset;
    return params;
  }

  /**
   * 抓取：并发槽 -> 请求（网络错误重试一次）-> 解码。
   * 槽位包住重试，避免重试绕过并发上限。
   */
  async fetch(params: HttpRequestParams): Promise<HttpResult> {
    if (params.url.trim().length === 0) {
      throw new HttpError('empty url', params.url);
    }
    await this.limiter.acquire();
    try {
      return await this.requestWithRetry(params);
    } finally {
      this.limiter.release();
    }
  }

  private async requestWithRetry(params: HttpRequestParams): Promise<HttpResult> {
    try {
      return await this.requestOnce(params);
    } catch (err) {
      const message: string = err instanceof Error ? err.message : String(err);
      Logger.warn('http retry once: ' + params.url + ' <- ' + message);
      return await this.requestOnce(params);
    }
  }

  private async requestOnce(params: HttpRequestParams): Promise<HttpResult> {
    const timeout: number = params.timeoutMs < 1 ? this.defaultTimeoutMs : params.timeoutMs;
    const options: http.HttpRequestOptions = {
      method: HttpFetcher.toRequestMethod(params.method),
      header: HttpFetcher.toHeaderObject(params.headers),
      connectTimeout: timeout,
      readTimeout: timeout,
      expectDataType: http.HttpDataType.ARRAY_BUFFER,
      usingCache: false
    };
    if (params.body !== null && params.body.length > 0) {
      options.extraData = params.body;
    }
    const client: http.HttpRequest = http.createHttp();
    try {
      const response: http.HttpResponse = await client.request(params.url, options);
      return HttpFetcher.toResult(params, response);
    } finally {
      // 每个请求独立句柄，必须销毁，否则连接与内存都不回收
      client.destroy();
    }
  }

  private static toRequestMethod(method: string): http.RequestMethod {
    switch (method.trim().toUpperCase()) {
      case 'POST':
        return http.RequestMethod.POST;
      case 'PUT':
        return http.RequestMethod.PUT;
      case 'DELETE':
        return http.RequestMethod.DELETE;
      case 'HEAD':
        return http.RequestMethod.HEAD;
      case 'OPTIONS':
        return http.RequestMethod.OPTIONS;
      case 'TRACE':
        return http.RequestMethod.TRACE;
      case 'CONNECT':
        return http.RequestMethod.CONNECT;
      default:
        return http.RequestMethod.GET;
    }
  }

  private static toHeaderObject(headers: Record<string, string> | null): Object {
    const out: Record<string, string> = {};
    if (headers !== null) {
      const keys: string[] = Object.keys(headers);
      for (const key of keys) {
        out[key] = headers[key];
      }
    }
    return out;
  }

  private static toResult(params: HttpRequestParams, response: http.HttpResponse): HttpResult {
    const result = new HttpResult();
    result.code = Number(response.responseCode);
    result.headers = HttpFetcher.toHeaderRecord(response.header);
    result.url = params.url;
    result.body = HttpFetcher.decodeBody(params, result.headers, response.result);
    return result;
  }

  /** http 的 header 字段是 Object（键大小写与站点一致），统一折成小写 Record 便于查 charset。 */
  private static toHeaderRecord(header: Object): Record<string, string> {
    const record: Record<string, string> = {};
    if (header === null || header === undefined) {
      return record;
    }
    let parsed: Record<string, Object> | null = null;
    try {
      parsed = JSON.parse(JSON.stringify(header)) as Record<string, Object>;
    } catch (e) {
      parsed = null;
    }
    if (parsed === null) {
      return record;
    }
    const keys: string[] = Object.keys(parsed);
    for (const key of keys) {
      record[key.toLowerCase()] = String(parsed[key]);
    }
    return record;
  }

  private static decodeBody(params: HttpRequestParams, headers: Record<string, string>, raw: Object): string {
    if (raw === null || raw === undefined) {
      return '';
    }
    if (typeof raw === 'string') {
      return raw as string;
    }
    const bytes: Uint8Array = new Uint8Array(raw as ArrayBuffer);
    const charset: string = HttpFetcher.pickCharset(params.charset, headers, bytes);
    return HttpFetcher.decode(bytes, charset);
  }

  /**
   * 字符集优先级：调用方显式 > 响应头 > BOM > 页面 meta / xml encoding > utf-8。
   * 上游的同一决策在 AnalyzeUrl.getStrResponseAwait 里（显式 charset 优先，其次由 OKHttp 的
   * content-type 决定）；meta 探测是本端为 GBK 站点补的一步，不比上游差。
   */
  private static pickCharset(explicit: string, headers: Record<string, string>, bytes: Uint8Array): string {
    if (explicit.trim().length > 0) {
      return normalizeCharset(explicit);
    }
    const contentType: string = headers['content-type'] === undefined ? '' : headers['content-type'];
    const fromHeader: RegExpExecArray | null = CONTENT_TYPE_CHARSET.exec(contentType);
    if (fromHeader !== null) {
      return normalizeCharset(fromHeader[1]);
    }
    const fromBom: string = HttpFetcher.bomCharset(bytes);
    if (fromBom.length > 0) {
      return fromBom;
    }
    const fromMeta: string = HttpFetcher.metaCharset(bytes);
    if (fromMeta.length > 0) {
      return normalizeCharset(fromMeta);
    }
    return 'utf-8';
  }

  private static bomCharset(bytes: Uint8Array): string {
    if (bytes.length >= 3 && bytes[0] === 0xef && bytes[1] === 0xbb && bytes[2] === 0xbf) {
      return 'utf-8';
    }
    if (bytes.length >= 2 && bytes[0] === 0xff && bytes[1] === 0xfe) {
      return 'utf-16le';
    }
    if (bytes.length >= 2 && bytes[0] === 0xfe && bytes[1] === 0xff) {
      return 'utf-16be';
    }
    return '';
  }

  private static metaCharset(bytes: Uint8Array): string {
    const limit: number = bytes.length < HttpFetcher.META_SNIFF_BYTES
      ? bytes.length : HttpFetcher.META_SNIFF_BYTES;
    if (limit === 0) {
      return '';
    }
    const slice: Uint8Array = bytes.subarray(0, limit);
    // ASCII 兼容解码足够读声明（iso-8859-1 对任意字节都是一对一映射，不会因非法序列抛错）
    let head: string = '';
    try {
      head = util.TextDecoder.create('iso-8859-1').decodeToString(slice);
    } catch (e) {
      return '';
    }
    const xml: RegExpExecArray | null = XML_ENCODING.exec(head);
    if (xml !== null) {
      return xml[1];
    }
    const meta: RegExpExecArray | null = META_CHARSET.exec(head);
    if (meta !== null) {
      return meta[1];
    }
    return '';
  }

  private static decode(bytes: Uint8Array, charset: string): string {
    try {
      const decoder: util.TextDecoder = util.TextDecoder.create(charset);
      return decoder.decodeToString(bytes);
    } catch (err) {
      // 未知字符集（书源写了 'gb2312-ext' 之类）：回落 UTF-8，不因为编码名把整页丢掉
      const message: string = err instanceof Error ? err.message : String(err);
      Logger.warn('unknown charset ' + charset + ', fallback utf-8: ' + message);
      return util.TextDecoder.create('utf-8').decodeToString(bytes);
    }
  }
}
