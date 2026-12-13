/**
 * 上游 help/http/CookieStore.kt 逐行对应（对象形 CookieManagerInterface 的数据库实现）。
 *
 * 上游依赖：
 *  - NetworkUtils.getSubDomain(url)              -> service/source/BookSourceUtils.getSubDomain（已移植）
 *  - CacheManager.putMemory / getFromMemory       -> MemoryCache（见 MemoryCache.ets）
 *  - appDb.cookieDao（Room）                      -> data/dao/CookieDao（W4 提供，Promise 形态）
 *  - android.webkit.CookieManager.removeCookie()  -> 平台无对应（ArkWeb 的 cookie 由 WebViewCookieBridge 管）
 *
 * 数据库注入：上游直接用全局 appDb；本端用构造参数 + 全局 setter 两条路（宿主二选一），
 * 因为 help/http 不能反向依赖 data 层初始化顺序。未注入时用内存实现兜底，登录态在进程内仍可用。
 */
import { CookieDao } from '../../data/dao/CookieDao';
import { Cookie as CookieEntity } from '../../data/entities/Cookie';
import { CookieManagerInterface } from './api/CookieManagerInterface';
import { CookieManager } from './CookieManager';
import { cookieMemoryCache } from './MemoryCache';
import { getSubDomain } from '../../service/source/BookSourceUtils';
import { Logger } from '../../utils/AppLog';

/** 未接线时的内存实现：行为与上游一致，只是不落库（重启丢失） */
export class MemoryCookieDao implements CookieDao {
  private readonly entries: Map<string, CookieEntity> = new Map<string, CookieEntity>();

  async get(url: string): Promise<CookieEntity | null> {
    const value: CookieEntity | undefined = this.entries.get(url);
    return value === undefined ? null : value;
  }

  async getOkHttpCookies(): Promise<CookieEntity[]> {
    const out: CookieEntity[] = [];
    const keys: string[] = Array.from(this.entries.keys());
    for (const key of keys) {
      if (key.indexOf('|') >= 0) {
        const value: CookieEntity | undefined = this.entries.get(key);
        if (value !== undefined) {
          out.push(value);
        }
      }
    }
    return out;
  }

  async insert(cookie: CookieEntity): Promise<void> {
    this.entries.set(cookie.url, cookie);
  }

  async insertAll(cookies: CookieEntity[]): Promise<void> {
    for (const cookie of cookies) {
      this.entries.set(cookie.url, cookie);
    }
  }

  async update(cookie: CookieEntity): Promise<void> {
    this.entries.set(cookie.url, cookie);
  }

  async delete(url: string): Promise<void> {
    this.entries.delete(url);
  }

  async deleteOkHttp(): Promise<void> {
    const keys: string[] = Array.from(this.entries.keys());
    for (const key of keys) {
      if (key.indexOf('|') >= 0) {
        this.entries.delete(key);
      }
    }
  }
}

export class CookieStore implements CookieManagerInterface {
  private static daoInstance: CookieDao = new MemoryCookieDao();

  private readonly dao: CookieDao;

  constructor(dao: CookieDao = CookieStore.daoInstance) {
    this.dao = dao;
  }

  /** 宿主接线入口：new CookieDaoImpl(store) 之后调用一次（上游的 appDb 全局单例等价物） */
  static installCookieDao(dao: CookieDao): void {
    CookieStore.daoInstance = dao;
  }

  static instance(): CookieStore {
    return new CookieStore();
  }

  // ---- JS 宿主同步面（A2-F2，Goal #183）----
  // 上游 CookieStore.getCookie 的内存路径本就是同步的（CacheManager.getFromMemory → DB 兜底）；
  // 本端 DB 是 Promise、Worker 宿主回调只能同步返回 → 同步面 = 内存图（cookieMemoryCache，
  // 键 `<domain>_cookie` / `<domain>_session_cookie`，与 CookieManager 共用同一存储，不另设第二缓存）。
  // 缺口（cases/js-host-cookie-f2/README §3）：DB 兜底腿不可同步；进程内 http 栈写过的 cookie 都在
  // 内存图上，冷启动直读 DB 需设备侧预热。

  /** 上游 getCookieNoSession 的内存腿（同步）：`<domain>_cookie`。 */
  private static memoryCookie(url: string): string {
    const domain: string = getSubDomain(url);
    const cached: string | null = cookieMemoryCache.getFromMemory(domain + '_cookie');
    return cached === null ? '' : cached;
  }

  /**
   * 上游 fun getCookie(url) 同步版：持久内存 + 会话 cookie 合并；超 4096 随机裁剪键。
   * 偏差（README 登记）：上游裁剪后经 removeCookie 持久化回写，本端同步面只裁剪本次返回
   * （持久化清理走异步路径），避免在同步回调里做 DB 写。
   */
  getCookieSync(url: string): string {
    const domain: string = getSubDomain(url);
    const session: string | null = cookieMemoryCache.getFromMemory(domain + '_session_cookie');
    const cookieMap: Map<string, string> = this.cookieToMap(CookieStore.memoryCookie(url));
    if (session !== null) {
      const sessionMap: Map<string, string> = this.cookieToMap(session);
      const sessionKeys: string[] = Array.from(sessionMap.keys());
      for (const k of sessionKeys) {
        const v: string | undefined = sessionMap.get(k);
        if (v !== undefined) {
          cookieMap.set(k, v);
        }
      }
    }
    let ck: string = this.mapToCookie(cookieMap) === null ? '' : (this.mapToCookie(cookieMap) as string);
    while (ck.length > 4096) {
      const mapKeys: string[] = Array.from(cookieMap.keys());
      if (mapKeys.length === 0) {
        break;
      }
      const removeKey: string = mapKeys[Math.floor(Math.random() * mapKeys.length)];
      cookieMap.delete(removeKey);
      const rebuilt: string | null = this.mapToCookie(cookieMap);
      ck = rebuilt === null ? '' : rebuilt;
    }
    return ck;
  }

  /** 上游 fun getKey(url, key) 同步版：合并后取单键，缺省空串。 */
  getKeySync(url: string, key: string): string {
    const merged: string = this.getCookieSync(url);
    const map: Map<string, string> = this.cookieToMap(merged);
    const v: string | undefined = map.get(key);
    return v === undefined ? '' : v;
  }

  /**
   * 上游 fun replaceCookie(url, cookie) 同步版：内存合并 → 回写内存图 → 异步落库
   * （fire-and-forget，与 CacheManager 同款线程边界）。空 url/空 cookie 直接返回（上游 TextUtils.isEmpty）。
   */
  replaceCookieSync(url: string, cookie: string): void {
    if (url.length === 0 || cookie.length === 0) {
      return;
    }
    const domain: string = getSubDomain(url);
    const oldCookie: string = CookieStore.memoryCookie(url);
    const cookieMap: Map<string, string> = this.cookieToMap(oldCookie);
    const incoming: Map<string, string> = this.cookieToMap(cookie);
    const incomingKeys: string[] = Array.from(incoming.keys());
    for (const k of incomingKeys) {
      const v: string | undefined = incoming.get(k);
      if (v !== undefined) {
        cookieMap.set(k, v);
      }
    }
    const newCookie: string | null = this.mapToCookie(cookieMap);
    if (newCookie !== null) {
      cookieMemoryCache.putMemory(domain + '_cookie', newCookie);
    }
    this.setCookie(url, newCookie).catch((err: Object) => {
      Logger.error('replaceCookieSync persist failed: ' + String(err));
    });
  }

  /**
   * 上游 fun setCookie(url: String, cookie: String?)：
   * 保存 cookie 到数据库，自动识别 url 的二级域名。
   */
  async setCookie(url: string, cookie: string | null): Promise<void> {
    try {
      const domain: string = getSubDomain(url);
      cookieMemoryCache.putMemory(domain + '_cookie', cookie === null ? '' : cookie);
      const bean = new CookieEntity();
      bean.url = domain;
      bean.cookie = cookie === null ? '' : cookie;
      await this.dao.insert(bean);
    } catch (err) {
      Logger.error('保存Cookie失败: ' + String(err));
    }
  }

  /** 上游 fun replaceCookie(url, cookie)：空 url 或空 cookie 直接返回，否则合并后回写 */
  async replaceCookie(url: string, cookie: string): Promise<void> {
    if (url.length === 0 || cookie.length === 0) {
      return;
    }
    const oldCookie: string = await this.getCookieNoSession(url);
    if (oldCookie.length === 0) {
      await this.setCookie(url, cookie);
      return;
    }
    const cookieMap: Map<string, string> = this.cookieToMap(oldCookie);
    const incoming: Map<string, string> = this.cookieToMap(cookie);
    const keys: string[] = Array.from(incoming.keys());
    for (const key of keys) {
      const value: string | undefined = incoming.get(key);
      if (value !== undefined) {
        cookieMap.set(key, value);
      }
    }
    const newCookie: string | null = this.mapToCookie(cookieMap);
    await this.setCookie(url, newCookie);
  }

  /**
   * 上游 fun getCookie(url): String —— 数据库 cookie + 会话 cookie 合并；
   * 超过 4096 字节时随机丢弃一个键并重拼（照抄上游的随机淘汰）。
   */
  async getCookie(url: string): Promise<string> {
    const domain: string = getSubDomain(url);
    const cookie: string = await this.getCookieNoSession(url);
    const sessionCookie: string | null = CookieManager.getSessionCookie(domain);

    const cookieMap: Map<string, string> = CookieManager.mergeCookiesToMap(
      [cookie, sessionCookie]);
    let ck: string = this.mapToCookie(cookieMap) === null
      ? '' : (this.mapToCookie(cookieMap) as string);
    while (ck.length > 4096) {
      const keys: string[] = Array.from(cookieMap.keys());
      if (keys.length === 0) {
        break;
      }
      const removeIndex: number = Math.floor(Math.random() * keys.length);
      const removeKey: string = keys[removeIndex];
      await CookieManager.removeCookie(url, removeKey);
      cookieMap.delete(removeKey);
      const rebuilt: string | null = this.mapToCookie(cookieMap);
      ck = rebuilt === null ? '' : rebuilt;
    }
    return ck;
  }

  /** 上游 fun getKey(url, key): String */
  async getKey(url: string, key: string): Promise<string> {
    const cookie: string = await this.getCookie(url);
    const sessionCookie: string | null = CookieManager.getSessionCookie(url);
    const cookieMap: Map<string, string> = CookieManager.mergeCookiesToMap(
      [cookie, sessionCookie]);
    const value: string | undefined = cookieMap.get(key);
    return value === undefined ? '' : value;
  }

  /** 上游 fun removeCookie(url)：删库 + 清三份内存缓存 + 清 WebView cookie */
  async removeCookie(url: string): Promise<void> {
    const domain: string = getSubDomain(url);
    await this.dao.delete(domain);
    cookieMemoryCache.deleteMemory(domain + '_cookie');
    cookieMemoryCache.deleteMemory(domain + '_session_cookie');
    CookieManager.removeWebViewCookie(url);
  }

  /** 上游 fun cookieToMap(cookie): MutableMap<String, String> */
  cookieToMap(cookie: string): Map<string, string> {
    const cookieMap: Map<string, string> = new Map<string, string>();
    if (cookie.trim().length === 0) {
      return cookieMap;
    }
    const pairs: string[] = cookie.split(';');
    for (const pair of pairs) {
      if (pair.length === 0) {
        continue;
      }
      const eq: number = pair.indexOf('=');
      if (eq < 0) {
        continue;
      }
      const key: string = pair.substring(0, eq).trim();
      const value: string = pair.substring(eq + 1);
      if (value.trim().length > 0 || value.trim() === 'null') {
        cookieMap.set(key, value.trim());
      }
    }
    return cookieMap;
  }

  /** 上游 fun mapToCookie(cookieMap): String? */
  mapToCookie(cookieMap: Map<string, string> | null): string | null {
    if (cookieMap === null || cookieMap.size === 0) {
      return null;
    }
    const parts: string[] = [];
    const keys: string[] = Array.from(cookieMap.keys());
    for (const key of keys) {
      const value: string | undefined = cookieMap.get(key);
      parts.push(key + '=' + (value === undefined ? '' : value));
    }
    return parts.join('; ');
  }

  /** 上游 fun clear() = appDb.cookieDao.deleteOkHttp() */
  async clear(): Promise<void> {
    await this.dao.deleteOkHttp();
  }

  /**
   * 上游 CookieManager.getCookieNoSession(url)：先内存（`<domain>_cookie`），再数据库，缺省空串。
   */
  async getCookieNoSession(url: string): Promise<string> {
    const domain: string = getSubDomain(url);
    const cached: string | null = cookieMemoryCache.getFromMemory(domain + '_cookie');
    if (cached !== null) {
      return cached;
    }
    const bean: CookieEntity | null = await this.dao.get(domain);
    if (bean === null) {
      return '';
    }
    return bean.cookie;
  }
}
