/**
 * okhttp3.Request + Request.Builder 的子集逐行转写。
 *
 * 上游对应点：
 *  - OkHttpUtils.kt: Request.Builder().url(...) / .get(...) / .postForm(...) / .postJson(...)
 *                    .addHeaders(...) / .postMultipart(...)
 *  - CookieManager.loadRequest(request): request.url / request.header("Cookie") / newBuilder().header(...)
 *  - HttpHelper 的 UA 拦截器: request.header(UA_NAME) / newBuilder().addHeader / removeHeader
 *  - cookieJarHeader ("CookieJar") 由 AnalyzeUrl 打到 header 上，网络拦截器读它决定是否挂 cookie
 *
 * tag：上游用真对象 tag（CoverFetcher.COVER_REQUEST_TAG、ProgressUrlTag），本端用字符串标签，
 * 只做 === 比较，语义等价。
 */
import { Headers } from './Headers';
import { HttpUrl } from './HttpUrl';
import { RequestBody } from './RequestBody';

export class Request {
  readonly url: HttpUrl;
  readonly method: string;
  readonly headers: Headers;
  readonly body: RequestBody | null;
  /** 请求标签（上游 request.tag()），本端为字符串；null 表示没打标签 */
  readonly tag: string | null;

  constructor(url: HttpUrl, method: string, headers: Headers, body: RequestBody | null,
    tag: string | null) {
    this.url = url;
    this.method = method;
    this.headers = headers;
    this.body = body;
    this.tag = tag;
  }

  static builder(): RequestBuilder {
    return new RequestBuilder();
  }

  /** okhttp Request.header(name): String? —— 最后一个同名值 */
  header(name: string): string | null {
    return this.headers.get(name);
  }

  /** okhttp Request.newBuilder() */
  newBuilder(): RequestBuilder {
    const builder = new RequestBuilder();
    builder.urlValue = this.url;
    builder.methodValue = this.method;
    builder.headersValue = this.headers;
    builder.bodyValue = this.body;
    builder.tagValue = this.tag;
    return builder;
  }

  toString(): string {
    return 'Request{method=' + this.method + ', url=' + this.url.toString() + '}';
  }
}

export class RequestBuilder {
  urlValue: HttpUrl | null = null;
  methodValue: string = 'GET';
  headersValue: Headers = Headers.ofNamesValues([], []);
  bodyValue: RequestBody | null = null;
  tagValue: string | null = null;

  /** okhttp Builder.url(String)：内部 toHttpUrl()，非法 URL 抛 IllegalArgumentException */
  url(url: string): RequestBuilder {
    this.urlValue = HttpUrl.toHttpUrl(url);
    return this;
  }

  urlOf(url: HttpUrl): RequestBuilder {
    this.urlValue = url;
    return this;
  }

  /** okhttp Builder.addHeader(name, value) */
  addHeader(name: string, value: string): RequestBuilder {
    this.headersValue = this.headersValue.newBuilder().add(name, value).build();
    return this;
  }

  /** okhttp Builder.header(name, value)：替换同名 */
  header(name: string, value: string): RequestBuilder {
    this.headersValue = this.headersValue.newBuilder().set(name, value).build();
    return this;
  }

  removeHeader(name: string): RequestBuilder {
    this.headersValue = this.headersValue.newBuilder().removeAll(name).build();
    return this;
  }

  headers(headers: Headers): RequestBuilder {
    this.headersValue = headers;
    return this;
  }

  tag(tag: string | null): RequestBuilder {
    this.tagValue = tag;
    return this;
  }

  method(method: string, body: RequestBody | null): RequestBuilder {
    this.methodValue = method;
    this.bodyValue = body;
    return this;
  }

  /** okhttp Builder.head() */
  head(): RequestBuilder {
    return this.method('HEAD', null);
  }

  /** okhttp Builder.get() */
  get(): RequestBuilder {
    return this.method('GET', null);
  }

  /** okhttp Builder.post(body) */
  post(body: RequestBody): RequestBuilder {
    return this.method('POST', body);
  }

  build(): Request {
    const url: HttpUrl | null = this.urlValue;
    if (url === null) {
      throw new Error('url == null');
    }
    return new Request(url, this.methodValue, this.headersValue, this.bodyValue, this.tagValue);
  }
}
