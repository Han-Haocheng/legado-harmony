/**
 * okhttp3.Cookie 的子集逐行转写：上游 CookieManager.saveCookiesFromHeaders 用到的全部能力。
 *
 * 上游对应点（CookieManager.kt）：
 *   val cookies = Cookie.parseAll(url, headers)
 *   cookies.filter { !it.persistent }.getString()   -> 会话 cookie
 *   cookies.filter { it.persistent }.getString()    -> 落库 cookie
 * 因此本文件必须保证：name/value 的取值、persistent 的判定、parseAll 的替换/排序语义
 * 与 okhttp 一致；domain/path 只参与 parseAll 的分组键与 matches()，legado 不读它们落库。
 *
 * 日期解析：okhttp 用 HttpDate.cookieExpiresDate（RFC 6265 规定的 cookie 日期格式）。
 * 解析失败返回 MAX_DATE 并让 parse() 放弃整条 cookie —— 照抄。
 */
import { Headers } from './Headers';
import { HttpUrl } from './HttpUrl';

export class Cookie {
  /** okhttp 的 MAX_DATE：9999-12-31T23:59:59.999+0000 */
  static readonly MAX_DATE: number = 253402300799999;

  /** Kotlin Long.MIN_VALUE：Max-Age <= 0 时 okhttp 写这个哨兵值（-2^63，double 可精确表示） */
  static readonly LONG_MIN_VALUE: number = -9223372036854775808;

  readonly name: string;
  readonly value: string;
  readonly expiresAt: number;
  readonly domain: string;
  readonly path: string;
  readonly secure: boolean;
  readonly httpOnly: boolean;
  readonly persistent: boolean;
  readonly hostOnly: boolean;
  /** PUBLIC(-1) / MEDIUM(0)? okhttp: -1 = 未设置，0=lax，1=strict，2=none */
  readonly sameSite: number;

  constructor(name: string, value: string, expiresAt: number, domain: string, path: string,
    secure: boolean, httpOnly: boolean, persistent: boolean, hostOnly: boolean,
    sameSite: number = -1) {
    this.name = name;
    this.value = value;
    this.expiresAt = expiresAt;
    this.domain = domain;
    this.path = path;
    this.secure = secure;
    this.httpOnly = httpOnly;
    this.persistent = persistent;
    this.hostOnly = hostOnly;
    this.sameSite = sameSite;
  }

  /**
   * okhttp Cookie.parseAll(url, headers)。
   *
   * 实测 okhttp 4.12 的输出顺序 = **Set-Cookie 头的输入顺序**，只有「同 path 且没有 Domain 属性」
   * 的同名 cookie 会被原地替换（场景 cookie-path-replace 钉住这条）。上游 legado 依赖这个顺序拼
   * cookie 串（后出现的同名项覆盖前面的），所以这里不排序。
   */
  static parseAll(url: HttpUrl, headers: Headers): Cookie[] {
    const result: Cookie[] = [];
    for (let i = 0; i < headers.size(); i++) {
      if (headers.name(i).toLowerCase() !== 'set-cookie') {
        continue;
      }
      const cookie: Cookie | null = Cookie.parse(url, headers.value(i));
      if (cookie === null) {
        continue;
      }
      let replaced: boolean = false;
      if (cookie.hostOnly) {
        for (let j = 0; j < result.length; j++) {
          if (result[j].hostOnly && result[j].name === cookie.name
            && result[j].path === cookie.path) {
            result[j] = cookie;
            replaced = true;
            break;
          }
        }
      }
      if (!replaced) {
        result.push(cookie);
      }
    }
    return result;
  }

  /**
   * okhttp Cookie.parse(url, setCookie)。
   *
   * 与上游对齐的三个「反直觉」行为（okhttp 4.12 实测，全部照抄）：
   *  1. Expires 解析失败 -> 不丢 cookie，expiresAt = MAX_DATE、persistent = false；
   *  2. Max-Age <= 0      -> 不丢 cookie，expiresAt = Long.MIN_VALUE、persistent = true；
   *  3. Secure cookie 在 http URL 上不被丢弃（只在 matches() 时生效）。
   */
  static parse(url: HttpUrl, setCookie: string): Cookie | null {
    let pos: number = 0;
    const limit: number = setCookie.length;
    const cookiePairEnd: number = Cookie.delimiterOffset(setCookie, ';', pos, limit);
    const cookiePair: string = Cookie.trimSubstring(setCookie, pos, cookiePairEnd);
    pos = cookiePairEnd + 1;
    if (cookiePair.length === 0) {
      return null;
    }
    const equalsSign: number = cookiePair.indexOf('=');
    if (equalsSign === 0) {
      return null;
    }
    const name: string = equalsSign !== -1
      ? cookiePair.substring(0, equalsSign).trim() : cookiePair;
    const value: string = equalsSign !== -1 ? cookiePair.substring(equalsSign + 1).trim() : '';

    let expiresAt: number = Cookie.MAX_DATE;
    let persistent: boolean = false;
    let domain: string | null = null;
    let path: string | null = null;
    let secureOnly: boolean = false;
    let httpOnlyOnly: boolean = false;
    let hostOnly: boolean = false;
    let sameSite: number = -1;

    while (pos < limit) {
      const attributePairEnd: number = Cookie.delimiterOffset(setCookie, ';', pos, limit);
      const attributeEqualsSign: number = Cookie.delimiterOffset(setCookie, '=', pos,
        attributePairEnd);
      const attributeName: string = Cookie.trimSubstring(setCookie, pos, attributeEqualsSign);
      let attributeValue: string | null = null;
      if (attributeEqualsSign < attributePairEnd) {
        attributeValue = Cookie.trimSubstring(setCookie, attributeEqualsSign + 1,
          attributePairEnd);
      }
      pos = attributePairEnd + 1;
      const lower: string = attributeName.toLowerCase();
      if (lower === 'expires') {
        expiresAt = Cookie.parseCookieDate(attributeValue === null ? '' : attributeValue);
        persistent = expiresAt !== Cookie.MAX_DATE;
        continue;
      }
      if (lower === 'max-age') {
        const delta: number = attributeValue === null ? -1
          : Cookie.toLongOrDefault(attributeValue, -1);
        expiresAt = delta <= 0 ? Cookie.LONG_MIN_VALUE : Date.now() + delta * 1000;
        persistent = true;
        continue;
      }
      if (lower === 'domain') {
        if (attributeValue !== null && attributeValue.length > 0) {
          if (attributeValue.startsWith('.')) {
            attributeValue = attributeValue.substring(1);
          }
          domain = attributeValue;
        }
        continue;
      }
      if (lower === 'path') {
        if (attributeValue !== null && attributeValue.length > 0
          && attributeValue.startsWith('/')) {
          path = attributeValue;
        }
        continue;
      }
      if (lower === 'secure') {
        secureOnly = true;
        continue;
      }
      if (lower === 'httponly') {
        httpOnlyOnly = true;
        continue;
      }
      if (lower === 'samesite') {
        const site: string = attributeValue === null ? '' : attributeValue.toLowerCase();
        if (site === 'lax') {
          sameSite = 0;
        } else if (site === 'strict') {
          sameSite = 1;
        } else if (site === 'none') {
          sameSite = 2;
        }
        continue;
      }
    }

    if (domain === null) {
      domain = url.hostName();
      hostOnly = true;
    } else if (!Cookie.domainMatch(domain, url.hostName())) {
      // Domain 与请求 host 不匹配 -> 整条丢弃（okhttp 同样行为）
      return null;
    }
    if (path === null) {
      path = Cookie.defaultPath(url);
    }
    return new Cookie(name, value, expiresAt, domain, path, secureOnly, httpOnlyOnly,
      persistent, hostOnly, sameSite);
  }

  /**
   * okhttp HttpDate.cookieExpiresDate 的等价实现：接受 RFC 1123、RFC 850、ANSI C asctime 三种形态。
   * 解析失败返回 MAX_DATE（调用方据此把 cookie 判为会话 cookie，而不是丢弃）。
   */
  static parseCookieDate(value: string): number {
    const tokens: string[] = value.replace(/,/g, ' ').split(' ')
      .filter((s: string) => s.length > 0);
    let day: number = -1;
    let month: number = -1;
    let year: number = -1;
    let hour: number = -1;
    let minute: number = -1;
    let second: number = -1;
    for (const token of tokens) {
      const asTime: RegExpExecArray | null = /^(\d{1,2}):(\d{1,2}):(\d{1,2})$/.exec(token);
      if (asTime !== null) {
        hour = Number(asTime[1]);
        minute = Number(asTime[2]);
        second = Number(asTime[3]);
        continue;
      }
      // RFC 850: dd-MMM-yy / dd-MMM-yyyy
      const dashForm: RegExpExecArray | null =
        /^(\d{1,2})-([A-Za-z]{3,})-(\d{2,4})$/.exec(token);
      if (dashForm !== null) {
        day = Number(dashForm[1]);
        month = MONTHS.indexOf(dashForm[2].substring(0, 3).toLowerCase());
        year = Number(dashForm[3]);
        continue;
      }
      const asDay: RegExpExecArray | null = /^(\d{1,2})(?:st|nd|rd|th)?$/i.exec(token);
      if (asDay !== null && day === -1) {
        day = Number(asDay[1]);
        continue;
      }
      if (month === -1 && token.length >= 3) {
        const index: number = MONTHS.indexOf(token.substring(0, 3).toLowerCase());
        if (index >= 0) {
          month = index;
          continue;
        }
      }
      const asYear: RegExpExecArray | null = /^(\d{2,4})$/.exec(token);
      if (asYear !== null && year === -1) {
        year = Number(asYear[1]);
        continue;
      }
    }
    if (year >= 70 && year <= 99) {
      year += 1900;
    } else if (year >= 0 && year <= 69) {
      year += 2000;
    }
    if (day < 1 || day > 31 || month < 0 || year < 1601 || hour < 0 || hour > 23
      || minute < 0 || minute > 59 || second < 0 || second > 60) {
      return Cookie.MAX_DATE;
    }
    const millis: number = Date.UTC(year, month, day, hour, minute, second);
    if (Number.isNaN(millis)) {
      return Cookie.MAX_DATE;
    }
    return millis;
  }
  /** okhttp Cookie.defaultPath(url) */
  static defaultPath(url: HttpUrl): string {
    const path: string = url.path();
    if (path.length === 0 || path.charAt(0) !== '/') {
      return '/';
    }
    const lastSlash: number = path.lastIndexOf('/');
    if (lastSlash === 0) {
      return '/';
    }
    return path.substring(0, lastSlash);
  }

  /** okhttp Cookie.domainMatch(domain, host) —— 去掉 domain 前导点后做后缀匹配 */
  static domainMatch(domain: string, host: string): boolean {
    const d: string = domain.startsWith('.') ? domain.substring(1) : domain;
    if (host.length === d.length) {
      return host.toLowerCase() === d.toLowerCase();
    }
    if (host.length > d.length && host.endsWith(d.toLowerCase())) {
      return host.charAt(host.length - d.length - 1) === '.';
    }
    return false;
  }

  /** okhttp Cookie.matches(url) */
  matches(url: HttpUrl): boolean {
    if (this.hostOnly) {
      if (url.hostName().toLowerCase() !== this.domain.toLowerCase()) {
        return false;
      }
    } else if (!Cookie.domainMatch(this.domain, url.hostName())) {
      return false;
    }
    const urlPath: string = url.path();
    if (urlPath === this.path) {
      return true;
    }
    if (urlPath.startsWith(this.path)) {
      return this.path.endsWith('/') || urlPath.charAt(this.path.length) === '/';
    }
    return false;
  }

  toString(): string {
    let out: string = this.name + '=' + this.value;
    if (this.persistent) {
      out += '; expires=' + new Date(this.expiresAt).toUTCString();
    }
    if (!this.hostOnly) {
      out += '; domain=' + this.domain;
    }
    out += '; path=' + this.path;
    if (this.secure) {
      out += '; secure';
    }
    if (this.httpOnly) {
      out += '; HttpOnly';
    }
    return out;
  }


  private static delimiterOffset(text: string, delimiter: string, from: number,
    end: number): number {
    for (let i = from; i < end; i++) {
      if (text.charAt(i) === delimiter) {
        return i;
      }
    }
    return end;
  }

  private static trimSubstring(text: string, from: number, end: number): string {
    return text.substring(from, end).trim();
  }

  private static toLongOrDefault(value: string, fallback: number): number {
    const trimmed: string = value.trim();
    if (!/^-?\d+$/.test(trimmed)) {
      return fallback;
    }
    const parsed: number = Number(trimmed);
    return Number.isNaN(parsed) ? fallback : parsed;
  }
}

const MONTHS: string[] = ['jan', 'feb', 'mar', 'apr', 'may', 'jun', 'jul', 'aug', 'sep', 'oct',
  'nov', 'dec'];