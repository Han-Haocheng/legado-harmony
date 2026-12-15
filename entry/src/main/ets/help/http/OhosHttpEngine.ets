/**
 * HttpEngine 的鸿蒙实现：@ohos.net.http 一次性请求包装（不注册任何长时监听器）。
 *
 * 与上游 OkHttp 的逐项对应：
 *  - OkHttpClient 的 connectTimeout / readTimeout      -> HttpRequestOptions.connectTimeout / readTimeout
 *  - followRedirects / followSslRedirects（恒 true）    -> 平台默认跟随，无法关闭
 *  - Accept-Encoding 自动 gzip + 自动解压              -> 平台默认（DecompressInterceptor 另有兜底）
 *  - sslSocketFactory(unsafe) + hostnameVerifier(皆 true) -> remoteValidation: 'skip'
 *  - getProxyClient 的 Proxy(Type.HTTP, ...)           -> usingProxy: { host, port }（不支持 SOCKS）
 *  - RequestBody.writeTo                               -> extraData（ArrayBuffer，原始字节）
 *  - Response.body.bytes()                             -> expectDataType ARRAY_BUFFER + result
 *  - 连接池/复用                                        -> 平台内部，本层不持有
 *
 * 平台不做的事（都写进上层文件头，避免上层再猜）：
 *  - 不回传重定向后的最终 URL；
 *  - 不回传 HTTP 协议的版本（response.protocol 只有 'http/1.1' 语义，无版本字段）；
 *  - 不返回 status line 的 reason phrase：HttpResponse 没有 message 字段，
 *    上游 Response.message 在这里统一给空串（StrResponse.message() 因此恒为 ''）。
 *
 * 方法下发（2026-12-15 更正）：标准方法走 RequestOptions.method；扩展方法（WebDAV 的
 * PROPFIND / MKCOL / COPY / MOVE / PROPPATCH 等）走 RequestOptions.customMethod
 * （@ohos.net.http.d.ts:401-416，@since 23，「customMethod has a higher priority than method」）。
 * 判定与归一在 help/http/OhosHttpMethod.ets；旧 toOhosMethod 的 `default -> GET` 静默降级已删——
 * 它会把 PROPFIND / MKCOL 当 GET 发出去（issue #349 根因）。
 */
import { http } from '@kit.NetworkKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { Headers, HeadersBuilder } from './Headers';
import { HttpEngine, HttpEngineRequest, HttpEngineResponse, ProxySpec } from './HttpEngine';
import { IOException } from './IOException';
import { utf8Bytes } from './HttpUrl';
import { Logger } from '../../utils/AppLog';
import { normalizeMethod } from './OhosHttpMethod';

export class OhosHttpEngine implements HttpEngine {
  async execute(request: HttpEngineRequest): Promise<HttpEngineResponse> {
    const options: http.HttpRequestOptions = {
      header: toHeaderObject(request.headers),
      expectDataType: http.HttpDataType.ARRAY_BUFFER,
      connectTimeout: normalizeTimeout(request.connectTimeoutMs, 15000),
      readTimeout: normalizeTimeout(request.readTimeoutMs, 60000),
      // 上游 okhttp 带磁盘 Cache（HttpHelper 里 100MB），这里让平台复用同一套语义
      usingCache: true,
      remoteValidation: request.skipTlsValidation ? 'skip' : 'system'
    };
    // 标准方法 -> method；扩展方法 -> customMethod（见文件头与 OhosHttpMethod.ets）
    applyRequestMethod(options, request.method);
    if (request.caPath.length > 0) {
      options.caPath = request.caPath;
    }
    const proxy: ProxySpec | null = request.proxy;
    if (proxy !== null) {
      if (proxy.type !== 'http') {
        throw new IOException('@ohos.net.http 不支持 SOCKS 代理: ' + proxy.type);
      }
      // http.HttpProxy 的 exclusionList 是必填字段（平台文档），不使用排除表时给空数组
      const usingProxy: http.HttpProxy = {
        host: proxy.host,
        port: proxy.port,
        exclusionList: []
      };
      options.usingProxy = usingProxy;
    }
    const body: Uint8Array | null = request.bodyBytes;
    if (body !== null) {
      options.extraData = toArrayBuffer(body);
    }
    const sentAt: number = Date.now();
    const client: http.HttpRequest = http.createHttp();
    try {
      const response: http.HttpResponse = await client.request(request.url, options);
      const receivedAt: number = Date.now();
      return toEngineResponse(request, response, sentAt, receivedAt);
    } catch (err) {
      throw toIOException(err, request.url);
    } finally {
      // 每个请求独立句柄，必须销毁，否则连接与内存都不回收
      client.destroy();
    }
  }
}

function normalizeTimeout(value: number, fallback: number): number {
  return value > 0 ? value : fallback;
}

/**
 * 把 okhttp 的 method 下发到平台（见文件头「方法下发」段）：
 * 标准方法 -> HttpRequestOptions.method；非标准方法 -> HttpRequestOptions.customMethod。
 * 两级都不做「未知方法回落 GET」，回落等于静默改语义。
 */
function applyRequestMethod(options: http.HttpRequestOptions, method: string): void {
  const normalized: string = normalizeMethod(method);
  const standard: http.RequestMethod | null = ohosMethodOf(normalized);
  if (standard !== null) {
    options.method = standard;
    return;
  }
  options.customMethod = normalized;
}

/** 标准方法名（已归一为大写）-> 平台枚举；非标准方法返回 null（改走 customMethod） */
function ohosMethodOf(normalized: string): http.RequestMethod | null {
  switch (normalized) {
    case 'OPTIONS':
      return http.RequestMethod.OPTIONS;
    case 'GET':
      return http.RequestMethod.GET;
    case 'HEAD':
      return http.RequestMethod.HEAD;
    case 'POST':
      return http.RequestMethod.POST;
    case 'PUT':
      return http.RequestMethod.PUT;
    case 'DELETE':
      return http.RequestMethod.DELETE;
    case 'TRACE':
      return http.RequestMethod.TRACE;
    case 'CONNECT':
      return http.RequestMethod.CONNECT;
    case 'PATCH':
      return http.RequestMethod.PATCH;
    default:
      return null;
  }
}

/** Headers -> http 的 header 对象；同名多值合并（Cookie 用 '; '，其余用 ', '） */
function toHeaderObject(headers: Headers): Object {
  const out: Record<string, string> = {};
  const names: string[] = headers.names();
  for (const name of names) {
    const values: string[] = headers.values(name);
    if (values.length === 0) {
      continue;
    }
    if (values.length === 1) {
      out[name] = values[0];
      continue;
    }
    const separator: string = name.toLowerCase() === 'cookie' ? '; ' : ', ';
    out[name] = values.join(separator);
  }
  return out;
}

/** Uint8Array -> ArrayBuffer（按视图切片，避免带出整块 buffer） */
function toArrayBuffer(bytes: Uint8Array): ArrayBuffer {
  const copy: Uint8Array = new Uint8Array(bytes.length);
  copy.set(bytes);
  return copy.buffer as ArrayBuffer;
}

function toEngineResponse(request: HttpEngineRequest, response: http.HttpResponse,
  sentAt: number, receivedAt: number): HttpEngineResponse {
  const out = new HttpEngineResponse();
  out.code = Number(response.responseCode);
  out.message = '';
  out.url = request.url;
  out.cookies = typeof response.cookies === 'string' ? response.cookies : '';
  out.headers = toHeaders(response, out.cookies);
  out.bodyBytes = toBytes(response.result);
  out.sentRequestAtMillis = sentAt;
  out.receivedResponseAtMillis = receivedAt;
  return out;
}

function toHeaders(response: http.HttpResponse, cookies: string): Headers {
  const builder = new HeadersBuilder();
  let hasSetCookie: boolean = false;
  const raw: Object = response.header as Object;
  const parsed: Record<string, Object> | null = asRecord(raw);
  if (parsed !== null) {
    const keys: string[] = Object.keys(parsed);
    for (const key of keys) {
      const value: Object = parsed[key];
      if (value === null || value === undefined) {
        continue;
      }
      if (key.toLowerCase() === 'set-cookie') {
        hasSetCookie = true;
        appendSetCookie(builder, value);
        continue;
      }
      if (Array.isArray(value)) {
        const items: Object[] = value as Object[];
        for (const item of items) {
          builder.add(key, String(item));
        }
        continue;
      }
      builder.add(key, String(value));
    }
  }
  if (!hasSetCookie && cookies.length > 0) {
    // 平台没给 set-cookie 头时，用 cookies 串合成会话 cookie（属性已丢失，见文件头）
    const pairs: string[] = cookies.split(';');
    for (const pair of pairs) {
      const trimmed: string = pair.trim();
      if (trimmed.length === 0) {
        continue;
      }
      builder.add('Set-Cookie', trimmed);
    }
  }
  return builder.build();
}

function appendSetCookie(builder: HeadersBuilder, value: Object): void {
  if (Array.isArray(value)) {
    const items: Object[] = value as Object[];
    for (const item of items) {
      builder.add('Set-Cookie', String(item));
    }
    return;
  }
  builder.add('Set-Cookie', String(value));
}

function asRecord(value: Object): Record<string, Object> | null {
  if (value === null || value === undefined) {
    return null;
  }
  try {
    return JSON.parse(JSON.stringify(value)) as Record<string, Object>;
  } catch (err) {
    return null;
  }
}

function toBytes(result: string | Object | ArrayBuffer): Uint8Array {
  if (result === null || result === undefined) {
    return new Uint8Array(0);
  }
  if (typeof result === 'string') {
    return utf8Bytes(result as string);
  }
  if (result instanceof ArrayBuffer) {
    return new Uint8Array(result as ArrayBuffer);
  }
  // 未知返回类型（理论上不会发生）：按 JSON 文本处理，至少不丢内容
  try {
    return utf8Bytes(JSON.stringify(result));
  } catch (err) {
    return new Uint8Array(0);
  }
}

/** 平台异常 -> IOException（上游 OkHttpExceptionInterceptor 的同一职责） */
export function toIOException(err: Object, url: string): IOException {
  if (err instanceof IOException) {
    return err as IOException;
  }
  const businessError: BusinessError = err as BusinessError;
  const code: number = businessError.code === undefined ? -1 : businessError.code;
  const message: string = businessError.message === undefined
    ? String(err) : businessError.message;
  Logger.warn('http engine failed: ' + url + ' code=' + code.toString() + ' ' + message);
  return new IOException('code=' + code.toString() + ' message=' + message);
}
