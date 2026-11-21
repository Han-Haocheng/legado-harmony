/**
 * HttpHelper.kt 里内联的四个拦截器 + cookieJar，单独成文件以便离线重放。
 *
 * 上游原文（顺序与内容都照抄）：
 *   .addInterceptor(OkHttpExceptionInterceptor)                       -> 本文件外（OkHttpExceptionInterceptor.ets）
 *   .addInterceptor { chain -> ... UA / Keep-Alive / Connection ... }  -> UaInterceptor
 *   .addNetworkInterceptor(cacheControlInterceptor)                    -> CacheControlInterceptor
 *   .addNetworkInterceptor { chain -> ... cookieJarHeader ... }        -> CookieNetworkInterceptor
 *   .addInterceptor(DecompressInterceptor)                             -> DecompressInterceptor.ets
 */
import { Interceptor, Chain } from './Interceptor';
import { Request, RequestBuilder } from './Request';
import { Response, ResponseBuilder } from './Response';
import { HttpUrl } from './HttpUrl';
import { CookieManager } from './CookieManager';
import { cookieMemoryCache } from './MemoryCache';
import { getSubDomain } from '../../service/source/BookSourceUtils';

/** 上游 AppConst.UA_NAME */
export const UA_NAME: string = 'User-Agent';

/** 上游 io.legado.app.help.coil.CoverFetcher.COVER_REQUEST_TAG（本端用字符串标签等价） */
export const COVER_REQUEST_TAG: string = 'cover-request';

/**
 * 上游 UA 拦截器：
 *   if (request.header(UA_NAME) == null) addHeader(UA_NAME, settings.userAgent)
 *   else if (request.header(UA_NAME) == "null") removeHeader(UA_NAME)
 *   addHeader("Keep-Alive", "300"); addHeader("Connection", "Keep-Alive")
 * userAgent 来自下载设置（上游 cacheSettingsGateway.currentSettings.userAgent），本端注入。
 */
export class UaInterceptor implements Interceptor {
  private readonly userAgentProvider: () => string;

  constructor(userAgentProvider: () => string) {
    this.userAgentProvider = userAgentProvider;
  }

  async intercept(chain: Chain): Promise<Response> {
    const request: Request = chain.request();
    const builder: RequestBuilder = request.newBuilder();
    const ua: string | null = request.header(UA_NAME);
    if (ua === null) {
      builder.addHeader(UA_NAME, this.userAgentProvider());
    } else if (ua === 'null') {
      builder.removeHeader(UA_NAME);
    }
    builder.addHeader('Keep-Alive', '300');
    builder.addHeader('Connection', 'Keep-Alive');
    return chain.proceed(builder.build());
  }
}

/**
 * 上游强制缓存拦截器（网络拦截器）：封面请求（tag === COVER_REQUEST_TAG）强制 30 天缓存，
 * 其它请求原样返回。
 */
export class CacheControlInterceptor implements Interceptor {
  async intercept(chain: Chain): Promise<Response> {
    const request: Request = chain.request();
    const response: Response = await chain.proceed(request);
    if (request.tag === COVER_REQUEST_TAG) {
      const builder: ResponseBuilder = response.newBuilder();
      builder.header('Cache-Control', 'public, max-age=2592000');
      builder.removeHeader('Pragma');
      return builder.build();
    }
    return response;
  }
}

/**
 * 上游 cookie 网络拦截器：
 *   val enableCookieJar = request.header(cookieJarHeader) != null
 *   if (enableCookieJar) { 去掉 header; request = CookieManager.loadRequest(request) }
 *   val networkResponse = chain.proceed(request)
 *   if (enableCookieJar) CookieManager.saveResponse(networkResponse)
 * 书源开了「启用 cookie」时 AnalyzeUrl 会打上 CookieJar 头，登录态就靠这一层保存/回放。
 */
export class CookieNetworkInterceptor implements Interceptor {
  async intercept(chain: Chain): Promise<Response> {
    let request: Request = chain.request();
    const enableCookieJar: boolean = request.header(CookieManager.cookieJarHeader) !== null;

    if (enableCookieJar) {
      const builder: RequestBuilder = request.newBuilder();
      builder.removeHeader(CookieManager.cookieJarHeader);
      request = await CookieManager.loadRequest(builder.build());
    }

    const networkResponse: Response = await chain.proceed(request);

    if (enableCookieJar) {
      await CookieManager.saveResponse(networkResponse);
    }
    return networkResponse;
  }
}

/**
 * 上游 HttpHelper 里的 cookieJar 对象：
 *   loadForRequest(url) = emptyList()
 *   saveFromResponse(url, cookies) -> `<domain>_cookieJar` 内存缓存（临时保存，等书源启用 cookie 再落库）
 * 上游 .cookieJar(cookieJar) 这一行是**注释掉的**，所以函数体在运行时不生效；这里保留同形状供上层直接调用。
 */
export class MemoryCookieJar {
  loadForRequest(url: HttpUrl): string[] {
    return [];
  }

  saveFromResponse(url: HttpUrl, cookies: string[]): void {
    if (cookies.length === 0) {
      return;
    }
    const parts: string[] = [];
    for (const cookie of cookies) {
      parts.push(cookie);
    }
    const domain: string = getSubDomain(url.toString());
    cookieMemoryCache.putMemory(domain + '_cookieJar', parts.join(';'));
  }
}

/** 进程内共享实例（上游 val cookieJar by lazy） */
export const memoryCookieJar: MemoryCookieJar = new MemoryCookieJar();
