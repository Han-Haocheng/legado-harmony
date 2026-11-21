/**
 * 上游 help/http/StrResponse.kt 逐行对应（okhttp Response 的包装 + 惰性 body 字符串）。
 *
 * 上游有三个构造器：
 *   1. StrResponse(rawResponse, body: String?)
 *   2. StrResponse(url, body: String?)        —— 合成一个 code=200/message=OK 的响应（离线/JS 场景）
 *   3. StrResponse(rawResponse, errorBody: ResponseBody?)
 * ArkTS 没有构造器重载，改成三个静态工厂（fromRaw / fromUrl / fromRawError），语义一一对应。
 *
 * 属性 body 与上游 fun body() 同名冲突（ArkTS 一个成员只能一个名字），
 * 字段保留 body（调用点最多），函数版改为 getBody()。
 */
import { Headers } from './Headers';
import { Request } from './Request';
import { Response, ResponseBuilder } from './Response';
import { ResponseBody } from './ResponseBody';
import { HttpUrl } from './HttpUrl';

export class StrResponse {
  readonly raw: Response;
  readonly body: string | null;
  readonly errorBody: ResponseBody | null;
  private callTimeValue: number = 0;

  private constructor(raw: Response, body: string | null, errorBody: ResponseBody | null) {
    this.raw = raw;
    this.body = body;
    this.errorBody = errorBody;
  }

  /** 上游 constructor(rawResponse: Response, body: String?) */
  static fromRaw(rawResponse: Response, body: string | null): StrResponse {
    return new StrResponse(rawResponse, body, null);
  }

  /**
   * 上游 constructor(url: String, body: String?)：URL 非法时用 http://localhost/ 兜底（照抄）。
   */
  static fromUrl(url: string, body: string | null): StrResponse {
    let request: Request;
    try {
      request = Request.builder().url(url).build();
    } catch (e) {
      request = Request.builder().url('http://localhost/').build();
    }
    const builder: ResponseBuilder = Response.builder();
    builder.code(200);
    builder.message('OK');
    builder.protocol('http/1.1');
    builder.request(request);
    builder.headers(Headers.ofNamesValues([], []));
    builder.body(ResponseBody.ofBytes(null, new Uint8Array(0), 0));
    return new StrResponse(builder.build(), body, null);
  }

  /** 上游 constructor(rawResponse: Response, errorBody: ResponseBody?) */
  static fromRawError(rawResponse: Response, errorBody: ResponseBody | null): StrResponse {
    return new StrResponse(rawResponse, null, errorBody);
  }

  putCallTime(callTime: number): void {
    this.callTimeValue = callTime;
  }

  rawResponse(): Response {
    return this.raw;
  }

  callTime(): number {
    return this.callTimeValue;
  }

  /** 上游 fun body() = body */
  getBody(): string | null {
    return this.body;
  }

  /** okhttp：重定向后取 networkResponse.request.url，否则取 request.url */
  url(): string {
    const network: Response | null = this.raw.networkResponse;
    if (network !== null) {
      return network.request.url.toString();
    }
    return this.raw.request.url.toString();
  }

  code(): number {
    return this.raw.code;
  }

  message(): string {
    return this.raw.message;
  }

  headers(): Headers {
    return this.raw.headers;
  }

  isSuccessful(): boolean {
    return this.raw.isSuccessful();
  }

  errorBodyResponse(): ResponseBody | null {
    return this.errorBody;
  }

  toString(): string {
    return this.raw.toString();
  }
}

/** 便捷：从 URL 字符串造 HttpUrl（内部用） */
export function urlOf(url: string): HttpUrl {
  return HttpUrl.toHttpUrl(url);
}
