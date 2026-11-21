/**
 * 传输适配层：把 okhttp 的 Request/Response 语义压到 @ohos.net.http 的一次性请求上。
 *
 * 为什么要这一层：
 *  - 上游的 OkHttpClient 由 okhttp 库实现，拦截器只认 Request/Response；本端平台 API 是
 *    http.createHttp().request(url, options)，只有 Promise + 全量字节，没有 Call/Interceptor 概念。
 *    把平台调用封在 HttpEngine 后面，OkHttpClient/拦截器/CookieManager 才能逐行照抄上游。
 *  - 离线验证（.refs/http-layer）用一个 Node 实现替换它，就能在真机上不动的前提下重放同一份
 *    解码/Cookie/重定向逻辑。
 *
 * @ohos.net.http 的能力边界（决定了本文件字段）：
 *  - 只有一次性 request（符合「Worker 里不要注册长时监听器」的约束）；
 *  - 重定向由系统跟随，**不暴露最终 URL**，也不允许关闭跟随 → 上游 followRedirects/followSslRedirects
 *    在这里恒为 true，StrResponse.url() 拿不到重定向后地址（见 Response.ets 文件头）；
 *  - 代理只支持 HTTP 代理（usingProxy），不支持 SOCKS → getProxyClient 的 socks4/socks5 显式报不支持；
 *  - TLS 校验用 remoteValidation('skip') 对应上游的 unsafeTrustManager + unsafeHostnameVerifier；
 *    自定义 CA 走 caPath（对应 SSLHelper.getSslSocketFactory(certificates)）。
 */
import { Headers } from './Headers';

/** 代理（上游 getProxyClient 解析出的 Proxy） */
export class ProxySpec {
  /** 'http' / 'socks'（上游只区分这两种） */
  readonly type: string;
  readonly host: string;
  readonly port: number;
  /** 代理认证用户名，空串 = 不认证 */
  readonly username: string;
  readonly password: string;

  constructor(type: string, host: string, port: number, username: string, password: string) {
    this.type = type;
    this.host = host;
    this.port = port;
    this.username = username;
    this.password = password;
  }
}

export class HttpEngineRequest {
  url: string = '';
  method: string = 'GET';
  headers: Headers = Headers.ofNamesValues([], []);
  /** null = 无请求体（GET/HEAD）；长度 0 的空体也用 null 表示，与 okhttp 的 permitsRequestBody 判定等价 */
  bodyBytes: Uint8Array | null = null;
  connectTimeoutMs: number = 15000;
  readTimeoutMs: number = 60000;
  proxy: ProxySpec | null = null;
  /** 对应上游 unsafeTrustManager：true = remoteValidation 'skip' */
  skipTlsValidation: boolean = true;
  /** 自定义 CA 证书路径（'' = 系统 CA） */
  caPath: string = '';
  /** 请求标签（原样带回响应，便于上层对账；上游用 request.tag()） */
  tag: string | null = null;
}

export class HttpEngineResponse {
  code: number = 0;
  message: string = '';
  headers: Headers = Headers.ofNamesValues([], []);
  bodyBytes: Uint8Array = new Uint8Array(0);
  /** 平台回传的 cookie 串（可能为空） */
  cookies: string = '';
  /** 请求 URL（平台不提供重定向后的最终地址） */
  url: string = '';
  sentRequestAtMillis: number = 0;
  receivedResponseAtMillis: number = 0;
}

export interface HttpEngine {
  execute(request: HttpEngineRequest): Promise<HttpEngineResponse>;
}
