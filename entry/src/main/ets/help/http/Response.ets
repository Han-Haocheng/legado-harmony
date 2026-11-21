/**
 * okhttp3.Response + Response.Builder 的子集逐行转写。
 *
 * 上游对应点：
 *  - StrResponse.raw / code() / message() / headers() / isSuccessful() / networkResponse
 *  - OkHttpUtils.newCallResponse: response.isSuccessful 决定是否重试
 *  - DecompressInterceptor: response.body / response.header("Content-Encoding") / response.newBuilder()
 *  - CookieManager.saveResponse: response.request.url / response.headers
 *
 * networkResponse：okhttp 跟完重定向后，最终一跳的响应带 networkResponse，且它的
 * request.url 才是重定向后的真实地址（StrResponse.url() 依赖这一点）。
 * @ohos.net.http 不回传最终 URL（见 HttpEngine 文件头），所以本端 networkResponse 恒为 null，
 * StrResponse.url() 退化为「请求 URL」—— 与上游在无重定向时完全一致。
 */
import { Headers } from './Headers';
import { Request } from './Request';
import { ResponseBody } from './ResponseBody';

export class Response {
  readonly code: number;
  readonly message: string;
  readonly headers: Headers;
  readonly request: Request;
  /** okhttp 的 Response.body 非空；空体用长度 0 的 ResponseBody 表示 */
  readonly body: ResponseBody;
  readonly networkResponse: Response | null;
  readonly protocol: string;
  readonly sentRequestAtMillis: number;
  readonly receivedResponseAtMillis: number;

  constructor(code: number, message: string, headers: Headers, request: Request,
    body: ResponseBody, networkResponse: Response | null, protocol: string,
    sentRequestAtMillis: number, receivedResponseAtMillis: number) {
    this.code = code;
    this.message = message;
    this.headers = headers;
    this.request = request;
    this.body = body;
    this.networkResponse = networkResponse;
    this.protocol = protocol;
    this.sentRequestAtMillis = sentRequestAtMillis;
    this.receivedResponseAtMillis = receivedResponseAtMillis;
  }

  static builder(): ResponseBuilder {
    return new ResponseBuilder();
  }

  /** okhttp: val isSuccessful: Boolean get() = code in 200..299 */
  isSuccessful(): boolean {
    return this.code >= 200 && this.code < 300;
  }

  /** okhttp: val isRedirect: Boolean get() = code in 300..399 */
  isRedirect(): boolean {
    return this.code >= 300 && this.code < 400;
  }

  /** okhttp: fun header(name: String, defaultValue: String?) */
  header(name: string, defaultValue: string | null = null): string | null {
    const value: string | null = this.headers.get(name);
    return value === null ? defaultValue : value;
  }

  newBuilder(): ResponseBuilder {
    const builder = new ResponseBuilder();
    builder.codeValue = this.code;
    builder.messageValue = this.message;
    builder.headersValue = this.headers;
    builder.requestValue = this.request;
    builder.bodyValue = this.body;
    builder.networkResponseValue = this.networkResponse;
    builder.protocolValue = this.protocol;
    builder.sentRequestAtMillisValue = this.sentRequestAtMillis;
    builder.receivedResponseAtMillisValue = this.receivedResponseAtMillis;
    return builder;
  }

  /** okhttp Closeable.close()：本端 body 已在内存，无资源可释放；保留以对齐调用点 */
  close(): void {
  }

  toString(): string {
    return 'Response{protocol=' + this.protocol + ', code=' + this.code.toString()
      + ', message=' + this.message + ', url=' + this.request.url.toString() + '}';
  }
}

export class ResponseBuilder {
  codeValue: number = -1;
  messageValue: string = '';
  headersValue: Headers = Headers.ofNamesValues([], []);
  requestValue: Request | null = null;
  bodyValue: ResponseBody | null = null;
  networkResponseValue: Response | null = null;
  protocolValue: string = 'http/1.1';
  sentRequestAtMillisValue: number = 0;
  receivedResponseAtMillisValue: number = 0;

  code(code: number): ResponseBuilder {
    this.codeValue = code;
    return this;
  }

  message(message: string): ResponseBuilder {
    this.messageValue = message;
    return this;
  }

  request(request: Request): ResponseBuilder {
    this.requestValue = request;
    return this;
  }

  protocol(protocol: string): ResponseBuilder {
    this.protocolValue = protocol;
    return this;
  }

  body(body: ResponseBody): ResponseBuilder {
    this.bodyValue = body;
    return this;
  }

  networkResponse(networkResponse: Response | null): ResponseBuilder {
    this.networkResponseValue = networkResponse;
    return this;
  }

  /** okhttp Builder.header(name, value)：替换同名 */
  header(name: string, value: string): ResponseBuilder {
    this.headersValue = this.headersValue.newBuilder().set(name, value).build();
    return this;
  }

  headers(headers: Headers): ResponseBuilder {
    this.headersValue = headers;
    return this;
  }

  removeHeader(name: string): ResponseBuilder {
    this.headersValue = this.headersValue.newBuilder().removeAll(name).build();
    return this;
  }

  sentRequestAtMillis(millis: number): ResponseBuilder {
    this.sentRequestAtMillisValue = millis;
    return this;
  }

  receivedResponseAtMillis(millis: number): ResponseBuilder {
    this.receivedResponseAtMillisValue = millis;
    return this;
  }

  build(): Response {
    const request: Request | null = this.requestValue;
    if (request === null) {
      throw new Error('request == null');
    }
    if (this.codeValue < 0) {
      throw new Error('code < 0: ' + this.codeValue.toString());
    }
    const body: ResponseBody = this.bodyValue === null
      ? ResponseBody.ofBytes(null, new Uint8Array(0), 0) : this.bodyValue;
    return new Response(this.codeValue, this.messageValue, this.headersValue, request,
      body, this.networkResponseValue, this.protocolValue,
      this.sentRequestAtMillisValue, this.receivedResponseAtMillisValue);
  }
}
