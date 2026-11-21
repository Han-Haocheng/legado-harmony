/**
 * 链尾拦截器：把 okhttp Request 翻译成 HttpEngineRequest（平台请求），再把平台响应翻译回 Response。
 *
 * 上游对应点：okhttp 内部的 Http1ExchangeCodec / BridgeInterceptor 职责的合并体 —— 它做三件事：
 *  1. 有 body 的方法才写 body（okhttp permitsRequestBody：GET/HEAD 不带 body）；
 *  2. 平台响应的 Content-Type 决定 ResponseBody.contentType()（ResponseBody.text() 的第二优先级）；
 *  3. 平台异常包装成 IOException（上游 OkHttpExceptionInterceptor 在应用层再包一次，两层都保留）。
 *
 * 拆出独立文件是为了打断 OkHttpClient <-> Call 的循环 import（ArkTS 对循环 import 更敏感）。
 */
import { Interceptor, Chain } from './Interceptor';
import { Request } from './Request';
import { Response, ResponseBuilder } from './Response';
import { ResponseBody } from './ResponseBody';
import { MediaType } from './MediaType';
import { HttpEngine, HttpEngineRequest, HttpEngineResponse, ProxySpec } from './HttpEngine';

export class EngineInterceptor implements Interceptor {
  private readonly engineValue: HttpEngine;
  private readonly proxyValue: ProxySpec | null;
  private readonly skipTlsValidationValue: boolean;
  private readonly caPathValue: string;

  constructor(engine: HttpEngine, proxy: ProxySpec | null, skipTlsValidation: boolean,
    caPath: string) {
    this.engineValue = engine;
    this.proxyValue = proxy;
    this.skipTlsValidationValue = skipTlsValidation;
    this.caPathValue = caPath;
  }

  async intercept(chain: Chain): Promise<Response> {
    const request: Request = chain.request();
    const spec = new HttpEngineRequest();
    spec.url = request.url.toString();
    spec.method = request.method;
    spec.headers = request.headers;
    spec.bodyBytes = EngineInterceptor.permitsRequestBody(request.method)
      ? (request.body === null ? null : request.body.bytes()) : null;
    spec.connectTimeoutMs = chain.connectTimeoutMillis();
    spec.readTimeoutMs = chain.readTimeoutMillis();
    spec.proxy = this.proxyValue;
    spec.skipTlsValidation = this.skipTlsValidationValue;
    spec.caPath = this.caPathValue;
    spec.tag = request.tag;
    const engineResponse: HttpEngineResponse = await this.engineValue.execute(spec);
    return EngineInterceptor.toResponse(request, engineResponse);
  }

  /** okhttp: HttpMethod.permitsRequestBody(method) */
  static permitsRequestBody(method: string): boolean {
    return method !== 'GET' && method !== 'HEAD';
  }

  private static toResponse(request: Request, engineResponse: HttpEngineResponse): Response {
    const contentTypeValue: string | null = engineResponse.headers.get('Content-Type');
    const contentType: MediaType | null = contentTypeValue === null
      ? null : MediaType.parse(contentTypeValue);
    const body: ResponseBody = ResponseBody.ofBytes(contentType, engineResponse.bodyBytes);
    const builder: ResponseBuilder = Response.builder();
    builder.code(engineResponse.code);
    builder.message(engineResponse.message);
    builder.request(request);
    builder.headers(engineResponse.headers);
    builder.body(body);
    builder.protocol('http/1.1');
    builder.sentRequestAtMillis(engineResponse.sentRequestAtMillis);
    builder.receivedResponseAtMillis(engineResponse.receivedResponseAtMillis);
    return builder.build();
  }
}
