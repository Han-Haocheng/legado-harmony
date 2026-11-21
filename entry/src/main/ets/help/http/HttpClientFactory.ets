/**
 * HttpHelper.kt 里 okHttpClient / okHttpClientManga 的构造逻辑（可离线重放的部分）。
 *
 * 上游原文逐条对应：
 *   val specs = arrayListOf(ConnectionSpec.MODERN_TLS, COMPATIBLE_TLS, CLEARTEXT)
 *   val cache = Cache(File(appCtx.cacheDir, "http_cache"), 100MB)
 *   OkHttpClient.Builder().cache(cache).connectTimeout(15s).writeTimeout(15s)
 *       .readTimeout(60s).callTimeout(60s)
 *       .sslSocketFactory(SSLHelper.unsafeSSLSocketFactory, SSLHelper.unsafeTrustManager)
 *       .retryOnConnectionFailure(true).hostnameVerifier(SSLHelper.unsafeHostnameVerifier)
 *       .connectionSpecs(specs).followRedirects(true).followSslRedirects(true)
 *       .addInterceptor(OkHttpExceptionInterceptor)
 *       .addInterceptor { UA/Keep-Alive/Connection }
 *       .addNetworkInterceptor(cacheControlInterceptor)
 *       .addNetworkInterceptor { cookieJarHeader }
 *       [cronetEnabled ?: Cronet.interceptor]
 *       .addInterceptor(DecompressInterceptor)
 *
 * 拆成 factory 是因为 HttpEngine 必须由宿主注入（真机 = OhosHttpEngine，离线重放 = Node 实现），
 * 而拦截器链本身是纯逻辑。平台相关的装配在 HttpHelper.ets。
 */
import { OkHttpClient, OkHttpClientBuilder } from './OkHttpClient';
import { HttpEngine, ProxySpec } from './HttpEngine';
import { HttpCache } from './HttpCache';
import { SSLHelper } from './SSLHelper';
import { Interceptor } from './Interceptor';
import { OkHttpExceptionInterceptor } from './OkHttpExceptionInterceptor';
import { DecompressInterceptor } from './DecompressInterceptor';
import { UaInterceptor, CacheControlInterceptor, CookieNetworkInterceptor } from './HttpClientInterceptors';
import { Cronet } from './Cronet';

/** 连接规格（对应 okhttp ConnectionSpec 常量的名字，平台不可配，仅记录） */
export const CONNECTION_SPECS: string[] = ['MODERN_TLS', 'COMPATIBLE_TLS', 'CLEARTEXT'];

/** 上游 okHttpClient 的完整配置 */
export class HttpClientConfig {
  engine: HttpEngine | null = null;
  cache: HttpCache | null = null;
  userAgent: string = '';
  cronetEnabled: boolean = false;
  proxy: ProxySpec | null = null;
}

export function createOkHttpClient(config: HttpClientConfig): OkHttpClient {
  const builder: OkHttpClientBuilder = OkHttpClient.builder();
  builder.engine(config.engine as HttpEngine);
  if (config.cache !== null) {
    builder.cache(config.cache);
  }
  builder.connectTimeout(15000);
  builder.writeTimeout(15000);
  builder.readTimeout(60000);
  builder.callTimeout(60000);
  builder.sslSocketFactory(SSLHelper.unsafeSSLSocketFactory, SSLHelper.unsafeTrustManager);
  builder.retryOnConnectionFailure(true);
  builder.hostnameVerifier(SSLHelper.unsafeHostnameVerifier);
  builder.connectionSpecs(CONNECTION_SPECS);
  builder.followRedirects(true);
  builder.followSslRedirects(true);
  builder.addInterceptor(new OkHttpExceptionInterceptor());
  builder.addInterceptor(new UaInterceptor(() => config.userAgent));
  builder.addNetworkInterceptor(new CacheControlInterceptor());
  builder.addNetworkInterceptor(new CookieNetworkInterceptor());
  if (config.cronetEnabled) {
    const loader = Cronet.loader();
    if (loader !== null && loader.install()) {
      const interceptor: Interceptor | null = Cronet.interceptor();
      if (interceptor !== null) {
        builder.addInterceptor(interceptor);
      }
    }
  }
  builder.addInterceptor(new DecompressInterceptor());
  return builder.build();
}

/**
 * 上游 okHttpClientManga：基于 okHttpClient.newBuilder() 换 cache、并在 index 1 插两个拦截器
 * （进度回调 + 漫画抓取的并发限速）。进度回调与限速器属于其它域，这里只保留「插到 index 1」的形状。
 */
export function createOkHttpClientManga(base: OkHttpClient, mangaCache: HttpCache | null,
  progressInterceptor: Interceptor | null, rateLimitInterceptor: Interceptor | null): OkHttpClient {
  const builder: OkHttpClientBuilder = base.newBuilder();
  if (mangaCache !== null) {
    builder.cache(mangaCache);
  }
  const interceptors: Interceptor[] = builder.interceptorsValue;
  if (rateLimitInterceptor !== null) {
    interceptors.splice(1, 0, rateLimitInterceptor);
  }
  if (progressInterceptor !== null) {
    interceptors.splice(1, 0, progressInterceptor);
  }
  return builder.build();
}
