/**
 * 书源网络层：**上游 help/http 的同一条链**在书源调度里的薄传输层。
 *
 * 职责边界（保持不变）：
 *  - 只做「发请求 + 拿文本」；不构造 URL、不解析 HTML（那是 AnalyzeUrl / 规则引擎的事）。
 *  - 并发上限默认 8：书源搜索会同时打多个源、一个源的目录/正文翻页也会并发，直接裸发会打爆
 *    连接池与站点限流；上限放在这一层，调用方不用各自节流。
 *  - 默认超时 10s：大量启用书源域名已失效，30s 超时会把整次搜索拖成几十分钟；
 *    需要给单个源更长时间时由书源 respondTime 覆盖（换算见 SourceScheduler.timeoutMillisOf）。
 *  - 网络错误重试 1 次；HTTP 4xx / 5xx 是**协议结果**，不重试，原样返回 code 让上层统计失败率。
 *  - 单 host 熔断：同一 host 连续失败 3 次（重试也算一次）后直接跳过，不再等超时。
 *
 * 发请求那一层（本文件在 W5 之后的变化）：
 *  - 不再直接调 @ohos.net.http，改为 **HttpHelper.okHttpClient() + newCallResponse**，
 *    因此自动获得上游 help/http 的全部语义：CookieJar 登录态（CookieNetworkInterceptor）、
 *    gzip/deflate 解压（DecompressInterceptor）、UA/Keep-Alive（UaInterceptor）、
 *    异常包装成 IOException（OkHttpExceptionInterceptor）、代理/TLS 配置；
 *  - 字符集解码走 OkHttpUtils.text()，与上游 ResponseBody.text() 同一套优先级：
 *    显式 charset > content-type charset > EncodingDetect（meta 扫描 + lib/icu4j 统计探测）；
 *  - 本层保留的是**调度策略**（并发槽 / 熔断 / 重试 / 按 respondTime 的超时），与上游不同：
 *    上游这些策略在 OkHttpClient 的连接池与 Dispatcher 里，书源调度没有对应物。
 *
 * 已知平台差异（相对上游）：
 *  - @ohos.net.http 不回传重定向后的最终 URL，HttpResult.url 只能是请求 URL；
 *    书源规则里的 {{baseUrl}} / 相对地址仍以请求 URL 为基准。
 *  - 平台请求不可中断：callTimeout 只能标记取消，已发出的请求会跑完（结果丢弃）。
 */
import { Logger } from '../../utils/AppLog';
import { Headers } from './Headers';
import { MediaType } from './MediaType';
import { OkHttpClient, OkHttpClientBuilder } from './OkHttpClient';
import { RequestBody } from './RequestBody';
import { RequestBuilder } from './Request';
import { Response } from './Response';
import { HttpHelper } from './HttpHelper';
import { newCallResponse, text } from './OkHttpUtils';

/** 一次抓取请求。charset 为空串表示「按响应头 / 页面 meta 探测」。 */
export class HttpRequestParams {
  url: string = '';
  /** 'GET' / 'POST' / ...（大小写不敏感，未知方法按 GET 处理） */
  method: string = 'GET';
  headers: Record<string, string> | null = null;
  body: string | null = null;
  /** 显式字符集（如 'gbk'）；空串 = 自动探测 */
  charset: string = '';
  /**
   * 连接 + 读取超时；0 = 用 HttpFetcher 的默认值（10s）。
   * SourceScheduler 会按书源 respondTime 换算后写进来（见 SourceScheduler.timeoutMillisOf）。
   */
  timeoutMs: number = 0;
}

/** 抓取结果。code 是 HTTP 状态码；body 已按字符集解码。 */
export class HttpResult {
  code: number = 0;
  /** 响应头，键统一小写（同名多值只留最后一个，见 headers 字段说明） */
  headers: Record<string, string> = {};
  /**
   * Set-Cookie 的**原始多值**。上游 okhttp 的 Headers 是多值的，CookieManager.saveResponse
   * 依赖每一行都拿到；headers 的 Record 形态会把多值压成一个，所以单独留一份。
   */
  setCookieValues: string[] = [];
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
  /** 平台错误码（如 BusinessError.code = 2300999）；取不到时为空串 */
  readonly code: string;

  constructor(message: string, url: string, code: string = '') {
    super(message);
    this.name = 'HttpError';
    this.url = url;
    this.code = code;
  }
}

/** host 已被熔断：不再发请求，直接失败（上层按失败源统计）。 */
export class HttpCircuitOpenError extends HttpError {
  readonly host: string;
  readonly failures: number;

  constructor(url: string, host: string, failures: number) {
    super('站点 ' + host + ' 连续 ' + failures.toString() + ' 次连接失败，已熔断跳过'
      + '（域名可能已失效或被拦截）', url);
    this.name = 'HttpCircuitOpenError';
    this.host = host;
    this.failures = failures;
  }
}

/**
 * 把一个抛出值格式化成一行可读文本：`name code=... message=...`。
 *
 * 为什么不能直接拼：@ohos.net.http reject 的是 BusinessError（普通对象，不是 Error 实例），
 * `${err}` / String(err) 只会得到 `[object Object]`。真机日志里的 "http retry once: url <- [object Object]"
 * 就是这一处。字段读不到时退回 JSON.stringify，再退回 String()。
 */
export function describeThrown(err: Object | null | undefined): string {
  if (err === null || err === undefined) {
    return 'unknown error';
  }
  if (typeof err === 'string') {
    return String(err);
  }
  const name: string = fieldText(err, 'name');
  const code: string = fieldText(err, 'code');
  const message: string = fieldText(err, 'message');
  const parts: string[] = [];
  if (name.length > 0) {
    parts.push(name);
  }
  if (code.length > 0) {
    parts.push('code=' + code);
  }
  if (message.length > 0) {
    parts.push('message=' + message);
  }
  if (parts.length > 0) {
    return parts.join(' ');
  }
  let json: string = '';
  try {
    json = JSON.stringify(err);
  } catch (e) {
    json = '';
  }
  if (json.length > 0 && json !== '{}') {
    return json;
  }
  try {
    return String(err);
  } catch (e) {
    return 'unknown error';
  }
}

/** 按字段名读一个抛出值的字符串字段；原生层抛的普通对象也能读到，不要求 instanceof Error。 */
function fieldText(err: Object, key: string): string {
  try {
    const record: Record<string, Object> = err as Record<string, Object>;
    const value: Object | undefined = record[key];
    if (value !== undefined && value !== null) {
      return String(value);
    }
  } catch (e) {
    // 少数原生对象不允许 as 成 Record：走下面的 JSON 兜底
  }
  return jsonFieldText(err, key);
}

/** 字段读取的兜底路径：JSON 往返只依赖可枚举的自有字段，不依赖任何类型断言。 */
function jsonFieldText(err: Object, key: string): string {
  try {
    const parsed: Record<string, Object> | null = JSON.parse(JSON.stringify(err)) as Record<string, Object>;
    if (parsed === null || parsed === undefined) {
      return '';
    }
    const value: Object | undefined = parsed[key];
    if (value === undefined || value === null) {
      return '';
    }
    return String(value);
  } catch (e) {
    return '';
  }
}

/**
 * 网络失败的通俗解释。真机上大量书源域名解析到代理假 IP（198.18.x.x），随后 SSL 握手失败
 * （Curl code 35）——这不是书源层的 bug，但错误提示必须能表达「解析异常 / 被拦截」，不能只说
 * 「网络错误」。判定只看平台错误文本里已知的线索，认不出时给一句保守的通用说明。
 */
function networkHint(detail: string): string {
  const text: string = detail.toLowerCase();
  if (text.indexOf('ssl') >= 0 || text.indexOf('tls') >= 0 || text.indexOf('certificate') >= 0
    || text.indexOf('curl error 35') >= 0 || text.indexOf('curlcode 35') >= 0
    || text.indexOf('curl error: 35') >= 0) {
    return '目标域名解析异常或连接被拦截（SSL/证书握手失败）';
  }
  if (text.indexOf('resolve') >= 0 || text.indexOf('dns') >= 0 || text.indexOf('unknown host') >= 0
    || text.indexOf('getaddrinfo') >= 0) {
    return '目标域名解析异常或连接被拦截（域名无法解析）';
  }
  if (text.indexOf('timed out') >= 0 || text.indexOf('timeout') >= 0) {
    return '请求超时';
  }
  if (text.indexOf('refused') >= 0) {
    return '目标站点拒绝连接';
  }
  return '网络请求失败（可能是域名解析异常、SSL 握手失败或连接被拦截）';
}

/**
 * 单 host 熔断：同一 host 连续失败 N 次后，后续请求直接失败、不再发请求。
 *
 * 为什么按 host 而不是按书源：启用书源里大量条目共用同一批已失效域名，按源计数时每个源都要
 * 白等满一次超时；按 host 计数只需要等满 N 次，整个域名下的书源都会被跳过。
 *
 * 计数口径：失败按「请求尝试」累计（重试也算一次）——重试同样要再等满一次超时，不该白等。
 * 成功口径：只要拿到 HTTP 响应（含 4xx/5xx）就说明 host 可达，计数清零；熔断中的 host 收到
 * 成功响应也会恢复（并发中已经飞出去的请求可能晚于熔断打开才返回）。
 */
export class HostCircuitBreaker {
  static readonly DEFAULT_FAILURE_THRESHOLD: number = 3;

  private readonly threshold: number;
  private readonly openHosts: Set<string> = new Set<string>();
  private readonly failureCounts: Map<string, number> = new Map<string, number>();

  constructor(threshold: number = HostCircuitBreaker.DEFAULT_FAILURE_THRESHOLD) {
    this.threshold = threshold < 1 ? 1 : threshold;
  }

  /** url -> host（小写、去端口与 userinfo）；解析不出 host 时返回空串，空串不参与熔断。 */
  static hostOf(url: string): string {
    const match: RegExpExecArray | null = /^[a-zA-Z][a-zA-Z0-9+.\-]*:\/\/([^/?#]*)/.exec(url.trim());
    if (match === null) {
      return '';
    }
    let authority: string = match[1];
    const at: number = authority.lastIndexOf('@');
    if (at >= 0) {
      authority = authority.substring(at + 1);
    }
    if (authority.startsWith('[')) {
      // IPv6 字面量：[::1]:8080 只取 [::1]
      const end: number = authority.indexOf(']');
      return (end > 0 ? authority.substring(0, end + 1) : authority).toLowerCase();
    }
    const colon: number = authority.indexOf(':');
    if (colon >= 0) {
      authority = authority.substring(0, colon);
    }
    return authority.toLowerCase();
  }

  isOpen(url: string): boolean {
    const host: string = HostCircuitBreaker.hostOf(url);
    return host.length > 0 && this.openHosts.has(host);
  }

  /** 该 host 当前的连续失败次数（0 = 没有在累计；熔断后保持在阈值以上）。 */
  failureCount(url: string): number {
    const host: string = HostCircuitBreaker.hostOf(url);
    if (host.length === 0) {
      return 0;
    }
    const count: number | undefined = this.failureCounts.get(host);
    return count === undefined ? 0 : count;
  }

  /** 记一次网络失败，返回该 host 的连续失败次数；达到阈值即熔断。 */
  recordFailure(url: string): number {
    const host: string = HostCircuitBreaker.hostOf(url);
    if (host.length === 0) {
      return 0;
    }
    const count: number = this.failureCount(url) + 1;
    if (count >= this.threshold) {
      this.openHosts.add(host);
    }
    this.failureCounts.set(host, count);
    return count;
  }

  /** host 可达：连续失败清零，已熔断的 host 一并恢复。 */
  recordSuccess(url: string): void {
    const host: string = HostCircuitBreaker.hostOf(url);
    if (host.length === 0) {
      return;
    }
    this.failureCounts.delete(host);
    this.openHosts.delete(host);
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

export class HttpFetcher implements HttpTransport {
  /** 书源并发上限（也用作七猫/起点这类限流站点的保护值） */
  static readonly MAX_CONCURRENCY: number = 8;
  /** 默认超时 10s（书源 respondTime 可覆盖，见 SourceScheduler.timeoutMillisOf） */
  static readonly DEFAULT_TIMEOUT_MS: number = 10000;
  private readonly limiter: AsyncSemaphore;
  private readonly defaultTimeoutMs: number;
  /** 同一 host 连续失败后直接跳过，是搜索吞吐的主要来源 */
  private readonly breaker: HostCircuitBreaker;
  /** 按超时值缓存 OkHttpClient 克隆（每个书源的 respondTime 不同，避免每次请求都 newBuilder） */
  private readonly clients: Map<number, OkHttpClient> = new Map<number, OkHttpClient>();

  constructor(maxConcurrency: number = HttpFetcher.MAX_CONCURRENCY,
    defaultTimeoutMs: number = HttpFetcher.DEFAULT_TIMEOUT_MS,
    breaker: HostCircuitBreaker = new HostCircuitBreaker()) {
    this.limiter = new AsyncSemaphore(maxConcurrency);
    this.defaultTimeoutMs = defaultTimeoutMs < 1 ? HttpFetcher.DEFAULT_TIMEOUT_MS : defaultTimeoutMs;
    this.breaker = breaker;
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
   * 抓取：熔断检查 -> 并发槽 -> 请求（网络错误重试一次）-> 解码。
   * 槽位包住重试，避免重试绕过并发上限；熔断检查放在抢槽位之前，被跳过的源不占并发。
   */
  async fetch(params: HttpRequestParams): Promise<HttpResult> {
    if (params.url.trim().length === 0) {
      throw new HttpError('请求地址为空', params.url);
    }
    const host: string = HostCircuitBreaker.hostOf(params.url);
    if (this.breaker.isOpen(params.url)) {
      const failures: number = this.breaker.failureCount(params.url);
      Logger.warn('[network] circuit open, skip: ' + params.url + ' <- host ' + host
        + ' 连续失败 ' + failures.toString() + ' 次');
      throw new HttpCircuitOpenError(params.url, host, failures);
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
      const result: HttpResult = await this.requestOnce(params);
      this.breaker.recordSuccess(params.url);
      return result;
    } catch (err) {
      const failures: number = this.breaker.recordFailure(params.url);
      Logger.warn('[network] http attempt 1 failed: ' + params.url + ' <- ' + describeThrown(err));
      if (this.breaker.isOpen(params.url)) {
        // 本次失败已经把 host 熔断：重试只会再白等一次超时，直接失败
        Logger.warn('[network] circuit open after ' + failures.toString() + ' failures: ' + params.url);
        throw new HttpCircuitOpenError(params.url, HostCircuitBreaker.hostOf(params.url), failures);
      }
      try {
        const retried: HttpResult = await this.requestOnce(params);
        this.breaker.recordSuccess(params.url);
        return retried;
      } catch (retryErr) {
        this.breaker.recordFailure(params.url);
        Logger.warn('[network] http retry failed, give up: ' + params.url + ' <- '
          + describeThrown(retryErr));
        throw HttpFetcher.toNetworkError(retryErr, params.url);
      }
    }
  }

  /** 平台 reject（BusinessError 等）-> 带分类提示的 HttpError，上层可以直出 message。 */
  private static toNetworkError(err: Object, url: string): HttpError {
    const detail: string = describeThrown(err);
    return new HttpError(networkHint(detail) + '：' + detail, url, fieldText(err, 'code'));
  }

  /**
   * 真正发请求：走上游同一条链 —— HttpHelper.okHttpClient（拦截器）+ OkHttpUtils.newCallResponse。
   *
   * retry=0 是刻意的：上游 newCallResponse 的 retry 只对「非 2xx」重发，而书源调度要拿到 4xx/5xx
   * 的 code 自己统计失败率；网络层重试由下面的 requestWithRetry 负责（有自己的熔断记账）。
   */
  private async requestOnce(params: HttpRequestParams): Promise<HttpResult> {
    const timeout: number = params.timeoutMs < 1 ? this.defaultTimeoutMs : params.timeoutMs;
    const client: OkHttpClient = this.clientForTimeout(timeout);
    const response: Response = await newCallResponse(client, 0, null, (builder: RequestBuilder) => {
      builder.url(params.url);
      builder.method(params.method, HttpFetcher.toRequestBody(params));
      HttpFetcher.addAllHeaders(builder, params.headers);
    });
    const result = new HttpResult();
    result.code = response.code;
    result.headers = HttpFetcher.toHeaderRecord(response.headers);
    result.setCookieValues = response.headers.values('Set-Cookie');
    result.url = params.url;
    result.body = text(response.body, params.charset.length > 0 ? params.charset : null);
    return result;
  }

  /** 每个超时值缓存一个客户端克隆（上游 callTimeout 固定 60s，这里跟着书源 respondTime 变） */
  private clientForTimeout(timeoutMs: number): OkHttpClient {
    const cached: OkHttpClient | undefined = this.clients.get(timeoutMs);
    if (cached !== undefined) {
      return cached;
    }
    const builder: OkHttpClientBuilder = HttpHelper.okHttpClient().newBuilder();
    builder.connectTimeout(timeoutMs);
    builder.readTimeout(timeoutMs);
    builder.writeTimeout(timeoutMs);
    builder.callTimeout(timeoutMs);
    const client: OkHttpClient = builder.build();
    this.clients.set(timeoutMs, client);
    return client;
  }

  /** 请求体：Content-Type 取调用方头里的同名项（上游 RequestBody.create(mediaType, string)） */
  private static toRequestBody(params: HttpRequestParams): RequestBody | null {
    const body: string | null = params.body;
    if (body === null || body.length === 0) {
      return null;
    }
    return RequestBody.create(HttpFetcher.contentTypeOf(params.headers), body);
  }

  private static contentTypeOf(headers: Record<string, string> | null): MediaType | null {
    if (headers === null) {
      return null;
    }
    const keys: string[] = Object.keys(headers);
    for (const key of keys) {
      if (key.toLowerCase() === 'content-type') {
        return MediaType.parse(headers[key]);
      }
    }
    return null;
  }

  private static addAllHeaders(builder: RequestBuilder, headers: Record<string, string> | null): void {
    if (headers === null) {
      return;
    }
    const keys: string[] = Object.keys(headers);
    for (const key of keys) {
      builder.addHeader(key, headers[key]);
    }
  }

  /** okhttp Headers -> 小写 Record（上游 HttpResult.headers 的形态，同名多值取最后一个） */
  private static toHeaderRecord(headers: Headers): Record<string, string> {
    const record: Record<string, string> = {};
    const names: string[] = headers.names();
    for (const name of names) {
      const value: string | null = headers.get(name);
      record[name.toLowerCase()] = value === null ? '' : value;
    }
    return record;
  }
}
