/**
 * okhttp3.OkHttpClient 的用点子集逐行转写（Call/RealInterceptorChain 见 Call.ets）。
 *
 * 上游对应点（HttpHelper.kt）：
 *  - OkHttpClient.Builder().cache(...).connectTimeout(15s).writeTimeout(15s)
 *                            .readTimeout(60s).callTimeout(60s)
 *  - .sslSocketFactory(SSLHelper.unsafeSSLSocketFactory, SSLHelper.unsafeTrustManager)
 *  - .hostnameVerifier(SSLHelper.unsafeHostnameVerifier).retryOnConnectionFailure(true)
 *  - .connectionSpecs([MODERN_TLS, COMPATIBLE_TLS, CLEARTEXT]).followRedirects(true)
 *  - .followSslRedirects(true).addInterceptor(...).addNetworkInterceptor(...)
 *  - okHttpClient.newBuilder().run { cache(...); interceptors().add(1, ...) }（漫画客户端）
 *
 * 平台差异：
 *  - cache(...) 只记录目录（HttpCache，供「清除缓存/缓存大小」用），实际缓存由平台 HTTP 缓存承担；
 *  - connectionSpecs 只记录，TLS 规格不可配；
 *  - followRedirects/followSslRedirects 恒为 true（平台无法关闭跟随）；
 *  - 连接池 / dispatcher / 线程池都在平台内部，本类不持有。
 */
import { Request } from './Request';
import { Interceptor } from './Interceptor';
import { Call, CallConfig } from './Call';
import { EngineInterceptor } from './EngineInterceptor';
import { HttpEngine, ProxySpec } from './HttpEngine';
import { SSLHelper, SslParams } from './SSLHelper';
import { HttpCache } from './HttpCache';

export class OkHttpClient {
  readonly connectTimeoutMs: number;
  readonly writeTimeoutMs: number;
  readonly readTimeoutMs: number;
  readonly callTimeoutMs: number;
  readonly followRedirects: boolean;
  readonly followSslRedirects: boolean;
  readonly retryOnConnectionFailure: boolean;
  readonly proxy: ProxySpec | null;
  readonly skipTlsValidation: boolean;
  readonly caPath: string;
  readonly connectionSpecs: string[];
  readonly cache: HttpCache | null;
  private readonly engineValue: HttpEngine;
  private readonly appInterceptors: Interceptor[];
  private readonly networkInterceptorsValue: Interceptor[];

  constructor(builder: OkHttpClientBuilder) {
    const engine: HttpEngine | null = builder.engineValue;
    if (engine === null) {
      throw new Error('engine == null：HttpEngine 必须由宿主注入（默认实现在 HttpHelper）');
    }
    this.engineValue = engine;
    this.connectTimeoutMs = builder.connectTimeoutMsValue;
    this.writeTimeoutMs = builder.writeTimeoutMsValue;
    this.readTimeoutMs = builder.readTimeoutMsValue;
    this.callTimeoutMs = builder.callTimeoutMsValue;
    this.followRedirects = builder.followRedirectsValue;
    this.followSslRedirects = builder.followSslRedirectsValue;
    this.retryOnConnectionFailure = builder.retryOnConnectionFailureValue;
    this.proxy = builder.proxyValue;
    this.skipTlsValidation = builder.skipTlsValidationValue;
    this.caPath = builder.caPathValue;
    this.connectionSpecs = builder.connectionSpecsValue.slice();
    this.cache = builder.cacheValue;
    this.appInterceptors = builder.interceptorsValue.slice();
    this.networkInterceptorsValue = builder.networkInterceptorsValue.slice();
  }

  static builder(): OkHttpClientBuilder {
    return new OkHttpClientBuilder();
  }

  newBuilder(): OkHttpClientBuilder {
    const builder = new OkHttpClientBuilder();
    builder.engineValue = this.engineValue;
    builder.connectTimeoutMsValue = this.connectTimeoutMs;
    builder.writeTimeoutMsValue = this.writeTimeoutMs;
    builder.readTimeoutMsValue = this.readTimeoutMs;
    builder.callTimeoutMsValue = this.callTimeoutMs;
    builder.followRedirectsValue = this.followRedirects;
    builder.followSslRedirectsValue = this.followSslRedirects;
    builder.retryOnConnectionFailureValue = this.retryOnConnectionFailure;
    builder.proxyValue = this.proxy;
    builder.skipTlsValidationValue = this.skipTlsValidation;
    builder.caPathValue = this.caPath;
    builder.connectionSpecsValue = this.connectionSpecs.slice();
    builder.cacheValue = this.cache;
    builder.interceptorsValue = this.appInterceptors.slice();
    builder.networkInterceptorsValue = this.networkInterceptorsValue.slice();
    return builder;
  }

  engine(): HttpEngine {
    return this.engineValue;
  }

  /** okhttp: fun interceptors(): MutableList<Interceptor> —— 上游 okHttpClientManga 会 add(1, ...) */
  interceptors(): Interceptor[] {
    return this.appInterceptors.slice();
  }

  networkInterceptors(): Interceptor[] {
    return this.networkInterceptorsValue.slice();
  }

  newCall(request: Request): Call {
    const config = new CallConfig(this.chainInterceptors(), this.connectTimeoutMs,
      this.writeTimeoutMs, this.readTimeoutMs, this.callTimeoutMs);
    return new Call(config, request);
  }

  /** application 拦截器 + network 拦截器 + 终端引擎，拼成一条链（顺序即 okhttp 的执行顺序） */
  chainInterceptors(): Interceptor[] {
    const out: Interceptor[] = [];
    for (const interceptor of this.appInterceptors) {
      out.push(interceptor);
    }
    for (const interceptor of this.networkInterceptorsValue) {
      out.push(interceptor);
    }
    out.push(new EngineInterceptor(this.engineValue, this.proxy, this.skipTlsValidation,
      this.caPath));
    return out;
  }

  /** 代理认证头：平台没有 407 回调，只能按上游 proxyAuthenticator 的凭据预置 */
  proxyAuthentication(): string | null {
    const proxy: ProxySpec | null = this.proxy;
    if (proxy === null || proxy.username.length === 0 || proxy.password.length === 0) {
      return null;
    }
    return 'Basic ' + base64Encode(proxy.username + ':' + proxy.password);
  }
}

export class OkHttpClientBuilder {
  engineValue: HttpEngine | null = null;
  connectTimeoutMsValue: number = 15000;
  writeTimeoutMsValue: number = 15000;
  readTimeoutMsValue: number = 60000;
  callTimeoutMsValue: number = 60000;
  followRedirectsValue: boolean = true;
  followSslRedirectsValue: boolean = true;
  retryOnConnectionFailureValue: boolean = true;
  proxyValue: ProxySpec | null = null;
  skipTlsValidationValue: boolean = true;
  caPathValue: string = '';
  connectionSpecsValue: string[] = [];
  cacheValue: HttpCache | null = null;
  interceptorsValue: Interceptor[] = [];
  networkInterceptorsValue: Interceptor[] = [];

  engine(engine: HttpEngine): OkHttpClientBuilder {
    this.engineValue = engine;
    return this;
  }

  connectTimeout(millis: number): OkHttpClientBuilder {
    this.connectTimeoutMsValue = millis;
    return this;
  }

  writeTimeout(millis: number): OkHttpClientBuilder {
    this.writeTimeoutMsValue = millis;
    return this;
  }

  readTimeout(millis: number): OkHttpClientBuilder {
    this.readTimeoutMsValue = millis;
    return this;
  }

  callTimeout(millis: number): OkHttpClientBuilder {
    this.callTimeoutMsValue = millis;
    return this;
  }

  /** okhttp Builder.cache(cache: Cache?) */
  cache(cache: HttpCache | null): OkHttpClientBuilder {
    this.cacheValue = cache;
    return this;
  }

  followRedirects(follow: boolean): OkHttpClientBuilder {
    this.followRedirectsValue = follow;
    return this;
  }

  followSslRedirects(follow: boolean): OkHttpClientBuilder {
    this.followSslRedirectsValue = follow;
    return this;
  }

  retryOnConnectionFailure(retry: boolean): OkHttpClientBuilder {
    this.retryOnConnectionFailureValue = retry;
    return this;
  }

  proxy(proxy: ProxySpec | null): OkHttpClientBuilder {
    this.proxyValue = proxy;
    return this;
  }

  /** okhttp Builder.sslSocketFactory(factory, trustManager)：上游传 SSLHelper.unsafe* */
  sslSocketFactory(factory: Object, trustManager: Object): OkHttpClientBuilder {
    this.skipTlsValidationValue = SSLHelper.isUnsafe(factory, trustManager);
    return this;
  }

  /** okhttp Builder.hostnameVerifier(verifier)：上游传 SSLHelper.unsafeHostnameVerifier */
  hostnameVerifier(verifier: boolean): OkHttpClientBuilder {
    this.skipTlsValidationValue = verifier;
    return this;
  }

  /** 平台侧等价：用 caPath 指定信任锚（对应 SSLHelper.getSslSocketFactory(certificates)） */
  sslParams(params: SslParams | null): OkHttpClientBuilder {
    if (params !== null) {
      this.caPathValue = params.caPath;
    }
    return this;
  }

  /** okhttp Builder.connectionSpecs(specs)：记录用，平台 TLS 规格不可配 */
  connectionSpecs(specs: string[]): OkHttpClientBuilder {
    this.connectionSpecsValue = specs.slice();
    return this;
  }

  addInterceptor(interceptor: Interceptor): OkHttpClientBuilder {
    this.interceptorsValue.push(interceptor);
    return this;
  }

  addNetworkInterceptor(interceptor: Interceptor): OkHttpClientBuilder {
    this.networkInterceptorsValue.push(interceptor);
    return this;
  }

  build(): OkHttpClient {
    return new OkHttpClient(this);
  }
}

/** RFC 4648 base64（不上 @kit.ArkTS，保持整层可离线重放） */
export function base64Encode(text: string): string {
  const alphabet: string = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
  const bytes: Uint8Array = utf8EncodeLocal(text);
  let out: string = '';
  let i: number = 0;
  while (i < bytes.length) {
    const b0: number = bytes[i];
    const b1: number = i + 1 < bytes.length ? bytes[i + 1] : 0;
    const b2: number = i + 2 < bytes.length ? bytes[i + 2] : 0;
    out += alphabet.charAt(b0 >> 2);
    out += alphabet.charAt(((b0 & 0x03) << 4) | (b1 >> 4));
    if (i + 1 < bytes.length) {
      out += alphabet.charAt(((b1 & 0x0f) << 2) | (b2 >> 6));
    } else {
      out += '=';
    }
    if (i + 2 < bytes.length) {
      out += alphabet.charAt(b2 & 0x3f);
    } else {
      out += '=';
    }
    i += 3;
  }
  return out;
}

function utf8EncodeLocal(text: string): Uint8Array {
  const out: number[] = [];
  for (let i = 0; i < text.length; i++) {
    const c: number = text.charCodeAt(i);
    if (c < 0x80) {
      out.push(c);
    } else if (c < 0x800) {
      out.push(0xc0 | (c >> 6), 0x80 | (c & 0x3f));
    } else if (c >= 0xd800 && c <= 0xdbff && i + 1 < text.length) {
      const d: number = text.charCodeAt(i + 1);
      const cp: number = 0x10000 + ((c - 0xd800) << 10) + (d - 0xdc00);
      out.push(0xf0 | (cp >> 18), 0x80 | ((cp >> 12) & 0x3f), 0x80 | ((cp >> 6) & 0x3f),
        0x80 | (cp & 0x3f));
      i++;
    } else {
      out.push(0xe0 | (c >> 12), 0x80 | ((c >> 6) & 0x3f), 0x80 | (c & 0x3f));
    }
  }
  return new Uint8Array(out);
}
