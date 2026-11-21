/**
 * 上游 help/http/api/CookieManagerInterface.kt 逐方法对应。
 *
 * 唯一改动：涉及数据库的方法从同步改成 Promise（ArkTS 没有阻塞式 RDB API，
 * 上游在 Room 上是同步调用）。实现方（CookieStore / 未来的 WebViewCookieManager）照此实现。
 */
export interface CookieManagerInterface {
  /** 保存 cookie */
  setCookie(url: string, cookie: string | null): Promise<void>;

  /** 替换 cookie（与已有 cookie 合并） */
  replaceCookie(url: string, cookie: string): Promise<void>;

  /** 获取 cookie */
  getCookie(url: string): Promise<string>;

  /** 移除 cookie */
  removeCookie(url: string): Promise<void>;

  /** cookie 串 -> 键值表 */
  cookieToMap(cookie: string): Map<string, string>;

  /** 键值表 -> cookie 串 */
  mapToCookie(cookieMap: Map<string, string> | null): string | null;
}
