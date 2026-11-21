/**
 * 上游 help/http/CookieManager.kt 逐行对应（object CookieManager）。
 *
 * 两份缓存的分工照抄上游注释：
 *   <domain>_session_cookie  会话期 cookie，应用重启后失效（内存）
 *   <domain>_cookie          持久 cookie（CookieStore 落库 + 内存镜像）
 *
 * 与上游的差异只有一处：涉及 CookieDao 的方法由同步改 Promise（ArkTS 无阻塞 RDB API）。
 * 调用点全部在本层内（网络拦截器 / CookieStore），上层拿到的仍是合并后的 cookie 串。
 */
import { Cookie } from './Cookie';
import { Headers, HeadersBuilder } from './Headers';
import { HttpUrl } from './HttpUrl';
import { Request, RequestBuilder } from './Request';
import { Response } from './Response';
import { CookieStore } from './CookieStore';
import { cookieMemoryCache } from './MemoryCache';
import { getSubDomain, getBaseUrl } from '../../service/source/BookSourceUtils';
import { Logger } from '../../utils/AppLog';
import { webViewCookieBridge } from './WebViewCookieBridge';

export class CookieManager {
  static readonly cookieJarHeader: string = 'CookieJar';

  private static readonly store: CookieStore = new CookieStore();

  /** 从 okhttp 响应中保存 cookies（上游 saveResponse(response: Response)） */
  static async saveResponse(response: Response): Promise<void> {
    const url: HttpUrl = response.request.url;
    const headers: Headers = response.headers;
    await CookieManager.saveCookiesFromHeaders(url, headers);
  }

  /**
   * 上游 private fun saveCookiesFromHeaders(url, headers)：
   * 非持久 cookie 进会话缓存，持久 cookie 走 CookieStore.replaceCookie(domain, ...)。
   * 注意上游第二处传的是 **domain**（不是原始 url），照抄。
   */
  static async saveCookiesFromHeaders(url: HttpUrl, headers: Headers): Promise<void> {
    const domain: string = getSubDomain(url.toString());
    const cookies: Cookie[] = Cookie.parseAll(url, headers);

    const sessionCookies: Cookie[] = [];
    const persistentCookies: Cookie[] = [];
    for (const cookie of cookies) {
      if (cookie.persistent) {
        persistentCookies.push(cookie);
      } else {
        sessionCookies.push(cookie);
      }
    }
    const sessionCookie: string = CookieManager.cookiesToString(sessionCookies);
    CookieManager.updateSessionCookie(domain, sessionCookie);

    const cookieString: string = CookieManager.cookiesToString(persistentCookies);
    await CookieManager.store.replaceCookie(domain, cookieString);
  }

  /**
   * 上游 fun loadRequest(request): Request —— 把库里的 cookie 挂到请求头。
   * 设置 Cookie 头失败时上游会清掉该 url 的 cookie 并记日志，这里照抄。
   */
  static async loadRequest(request: Request): Promise<Request> {
    const url: string = request.url.toString();
    const domain: string = getSubDomain(url);

    const cookie: string = await CookieManager.store.getCookie(domain);
    const requestCookie: string | null = request.header('Cookie');

    const newCookie: string | null = CookieManager.mergeCookies([requestCookie, cookie]);
    if (newCookie === null) {
      return request;
    }
    try {
      const builder: RequestBuilder = request.newBuilder();
      builder.header('Cookie', newCookie);
      return builder.build();
    } catch (err) {
      await CookieManager.store.removeCookie(url);
      Logger.error('设置cookie出错，已清除cookie ' + domain + ' cookie:' + newCookie + ' '
        + String(err));
      return request;
    }
  }

  private static getSessionCookieMap(domain: string): Map<string, string> | null {
    const sessionCookie: string | null = CookieManager.getSessionCookie(domain);
    if (sessionCookie === null) {
      return null;
    }
    return CookieManager.store.cookieToMap(sessionCookie);
  }

  static getSessionCookie(domain: string): string | null {
    return cookieMemoryCache.getFromMemory(domain + '_session_cookie');
  }

  private static updateSessionCookie(domain: string, cookies: string): void {
    const sessionCookie: string | null = CookieManager.getSessionCookie(domain);
    if (sessionCookie === null || sessionCookie.length === 0) {
      cookieMemoryCache.putMemory(domain + '_session_cookie', cookies);
      return;
    }
    const merged: string | null = CookieManager.mergeCookies([sessionCookie, cookies]);
    if (merged === null) {
      return;
    }
    cookieMemoryCache.putMemory(domain + '_session_cookie', merged);
  }

  /** 上游 fun mergeCookies(vararg cookies: String?): String? */
  static mergeCookies(cookies: (string | null)[]): string | null {
    const cookieMap: Map<string, string> = CookieManager.mergeCookiesToMap(cookies);
    return CookieManager.store.mapToCookie(cookieMap);
  }

  /**
   * 上游 fun mergeCookiesToMap(vararg cookies: String?): MutableMap<String, String>
   * 上游用 filterNotNull().map{...}.reduce{...}：全部为 null 时 Kotlin 的 reduce 会抛异常，
   * 本端保持同样的失败（不静默返回空表），错误文本与 Kotlin 一致。
   */
  static mergeCookiesToMap(cookies: (string | null)[]): Map<string, string> {
    const maps: Map<string, string>[] = [];
    for (const cookie of cookies) {
      if (cookie === null) {
        continue;
      }
      maps.push(CookieManager.store.cookieToMap(cookie));
    }
    if (maps.length === 0) {
      throw new Error('Empty collection can\'t be reduced.');
    }
    const acc: Map<string, string> = maps[0];
    for (let i = 1; i < maps.length; i++) {
      const keys: string[] = Array.from(maps[i].keys());
      for (const key of keys) {
        const value: string | undefined = maps[i].get(key);
        if (value !== undefined) {
          acc.set(key, value);
        }
      }
    }
    return acc;
  }

  /** 上游 fun removeCookie(url, key)：先清会话缓存里的键，再清持久 cookie 里的键 */
  static async removeCookie(url: string, key: string): Promise<void> {
    const domain: string = getSubDomain(url);

    const sessionMap: Map<string, string> | null = CookieManager.getSessionCookieMap(domain);
    if (sessionMap !== null) {
      sessionMap.delete(key);
      const cookie: string | null = CookieManager.store.mapToCookie(sessionMap);
      if (cookie !== null) {
        cookieMemoryCache.putMemory(domain + '_session_cookie', cookie);
      }
    }

    const cookie: string = await CookieManager.getCookieNoSession(url);
    if (cookie.length > 0) {
      const cookieMap: Map<string, string> = CookieManager.store.cookieToMap(cookie);
      cookieMap.delete(key);
      const rebuilt: string | null = CookieManager.store.mapToCookie(cookieMap);
      if (rebuilt !== null) {
        await CookieManager.store.setCookie(url, rebuilt);
      }
    }
  }

  /**
   * 按 url + 已有 Cookie 头算最终 Cookie 头（上游 loadRequest 的合并逻辑，去掉 Request 依赖）。
   * 供 help/http/HttpFetcher 这类不走 okhttp 模型的传输层复用，保证登录态只有一份实现。
   */
  static async loadCookieValue(url: string, requestCookie: string | null): Promise<string | null> {
    const domain: string = getSubDomain(url);
    const cookie: string = await CookieManager.store.getCookie(domain);
    return CookieManager.mergeCookies([requestCookie, cookie]);
  }

  /** 按 url + Set-Cookie 值列表保存 cookie（上游 saveResponse 的等价入口） */
  static async saveCookieHeaderValues(url: string, setCookieValues: string[]): Promise<void> {
    if (setCookieValues.length === 0) {
      return;
    }
    const builder = new HeadersBuilder();
    for (const value of setCookieValues) {
      builder.add('Set-Cookie', value);
    }
    await CookieManager.saveCookiesFromHeaders(HttpUrl.toHttpUrl(url), builder.build());
  }

  /** 上游 fun getCookieNoSession(url): String —— 先内存后数据库 */
  static async getCookieNoSession(url: string): Promise<string> {
    return CookieManager.store.getCookieNoSession(url);
  }

  /** 上游 fun applyToWebView(url)：清空会话 cookie 后逐个 setCookie 到 WebView */
  static async applyToWebView(url: string): Promise<void> {
    const baseUrl: string | null = getBaseUrl(url);
    if (baseUrl === null) {
      return;
    }
    const cookie: string = await CookieManager.store.getCookie(url);
    const bridge = webViewCookieBridge();
    if (bridge === null) {
      Logger.warn('applyToWebView 跳过：未注册 WebViewCookieBridge（' + baseUrl + '）');
      return;
    }
    const parts: string[] = cookie.split(';');
    bridge.removeSessionCookies();
    for (const part of parts) {
      const trimmed: string = part.trim();
      if (trimmed.length === 0) {
        continue;
      }
      bridge.setCookie(baseUrl, trimmed);
    }
  }

  /** 上游 CookieStore.removeCookie 里的 android.webkit.CookieManager.getInstance().removeCookie(url) */
  static removeWebViewCookie(url: string): void {
    const bridge = webViewCookieBridge();
    if (bridge === null) {
      return;
    }
    bridge.removeCookie(url);
  }

  /** 上游 fun List<Cookie>.getString()：`name=value; name2=value2` */
  static cookiesToString(cookies: Cookie[]): string {
    const parts: string[] = [];
    for (const cookie of cookies) {
      parts.push(cookie.name + '=' + cookie.value);
    }
    return parts.join('; ');
  }
}
