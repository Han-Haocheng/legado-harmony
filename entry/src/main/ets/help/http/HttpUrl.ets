/**
 * okhttp3.HttpUrl 的子集逐行转写：上游 help/http 里用到的 URL 构造能力。
 *
 * 上游对应点：
 *  - OkHttpUtils.kt: url.toHttpUrl().newBuilder().addQueryParameter / addEncodedQueryParameter
 *  - OkHttpUtils.kt: httpBuilder.encodedQuery(encodedQuery)
 *  - CookieManager / CookieStore: NetworkUtils.getSubDomain(url) 走的是另一条路径（utils 域），
 *    这里只供 Request.Builder.url() / Cookie.parseAll(url, ...) 取 host、port、path。
 *
 * 与 okhttp 对齐的规范行为（4.x/5.x HttpUrl.canonicalize）：
 *  - scheme 必须是 http/https，host 转小写，默认端口（80/443）不输出；
 *  - path 为空补 "/"，点段（. / ..）按 RFC 3986 折叠；
 *  - path 段编码集 PATH_SEGMENT_ENCODE_SET = " \\"<>^`{}|/\\?#"，非 ASCII 按 UTF-8 %XX；
 *  - query 编码集 QUERY_ENCODE_SET = " \\"'<>#"；addQueryParameter 用 plusIsSpace=true，
 *    也就是空格编码成 '+'（okhttp 的行为，不是 %20）；
 *  - tab/LF/FF/CR 在 canonicalize 里被**静默丢弃**（照抄，不报错）。
 *
 * 未移植（记录在案，不影响上游 help/http 调用点）：IDN/punycode 主机名、未编码字符的
 * 严格重编码校验（strict=true 的 isPercentEncoded 检查）、query 值里已编码 '%' 的 reencode。
 */
export class HttpUrl {
  static readonly DEFAULT_PORT_HTTP: number = 80;
  static readonly DEFAULT_PORT_HTTPS: number = 443;
  private static readonly PATH_SEGMENT_ENCODE_SET: string = ' \\"<>^`{}|/\\?#';
  private static readonly QUERY_ENCODE_SET: string = ' \\"\'<>#';

  readonly scheme: string;
  readonly host: string;
  readonly port: number;
  readonly encodedPath: string;
  /** null = 没有 '?'；"" = 空 query（okhttp 保留 http://a/? 的差别） */
  readonly encodedQuery: string | null;
  readonly encodedFragment: string | null;
  /** 原始 userinfo（含 '@' 前的全部内容），没有则空串 */
  readonly userInfo: string;

  private constructor(scheme: string, host: string, port: number, encodedPath: string,
    encodedQuery: string | null, encodedFragment: string | null, userInfo: string) {
    this.scheme = scheme;
    this.host = host;
    this.port = port;
    this.encodedPath = encodedPath;
    this.encodedQuery = encodedQuery;
    this.encodedFragment = encodedFragment;
    this.userInfo = userInfo;
  }

  /** okhttp HttpUrl.Companion.toHttpUrl(url)：非法抛 IllegalArgumentException。 */
  static toHttpUrl(url: string): HttpUrl {
    const parsed: HttpUrl | null = HttpUrl.parse(url);
    if (parsed === null) {
      throw new Error('Invalid URL: ' + url);
    }
    return parsed;
  }

  /** okhttp HttpUrl.Companion.toHttpUrlOrNull(url) */
  static toHttpUrlOrNull(url: string): HttpUrl | null {
    return HttpUrl.parse(url);
  }

  static parse(input: string): HttpUrl | null {
    const text: string = input.trim();
    const schemeEnd: number = text.indexOf('://');
    if (schemeEnd <= 0) {
      return null;
    }
    const scheme: string = text.substring(0, schemeEnd).toLowerCase();
    if (scheme !== 'http' && scheme !== 'https') {
      return null;
    }
    let pos: number = schemeEnd + 3;
    const length: number = text.length;

    // authority 结束于 / ? #
    let authorityEnd: number = length;
    for (let i = pos; i < length; i++) {
      const ch: string = text.charAt(i);
      if (ch === '/' || ch === '?' || ch === '#') {
        authorityEnd = i;
        break;
      }
    }
    let authority: string = text.substring(pos, authorityEnd);
    pos = authorityEnd;

    let userInfo: string = '';
    const at: number = authority.lastIndexOf('@');
    if (at >= 0) {
      userInfo = authority.substring(0, at);
      authority = authority.substring(at + 1);
    }
    if (authority.length === 0) {
      return null;
    }

    let host: string;
    let portText: string = '';
    if (authority.startsWith('[')) {
      const close: number = authority.indexOf(']');
      if (close < 0) {
        return null;
      }
      host = authority.substring(1, close);
      const rest: string = authority.substring(close + 1);
      if (rest.length > 0) {
        if (!rest.startsWith(':')) {
          return null;
        }
        portText = rest.substring(1);
      }
    } else {
      const colon: number = authority.lastIndexOf(':');
      if (colon >= 0) {
        host = authority.substring(0, colon);
        portText = authority.substring(colon + 1);
      } else {
        host = authority;
      }
    }
    host = host.toLowerCase();
    if (host.length === 0) {
      return null;
    }
    let port: number = scheme === 'https' ? HttpUrl.DEFAULT_PORT_HTTPS : HttpUrl.DEFAULT_PORT_HTTP;
    if (portText.length > 0) {
      const parsedPort: number = Number(portText);
      if (!Number.isInteger(parsedPort) || parsedPort < 1 || parsedPort > 65535) {
        return null;
      }
      port = parsedPort;
    }

    const pathEnd: number = HttpUrl.indexOfAny(text, '?#', pos);
    const rawPath: string = text.substring(pos, pathEnd);
    pos = pathEnd;
    let encodedQuery: string | null = null;
    let encodedFragment: string | null = null;
    if (pos < length && text.charAt(pos) === '?') {
      const queryEnd: number = HttpUrl.indexOfAny(text, '#', pos + 1);
      encodedQuery = HttpUrl.canonicalize(text.substring(pos + 1, queryEnd),
        HttpUrl.QUERY_ENCODE_SET, false, false);
      pos = queryEnd;
    }
    if (pos < length && text.charAt(pos) === '#') {
      encodedFragment = HttpUrl.canonicalize(text.substring(pos + 1),
        HttpUrl.QUERY_ENCODE_SET, false, false);
    }
    const encodedPath: string = HttpUrl.canonicalizePath(rawPath);
    return new HttpUrl(scheme, host, port, encodedPath, encodedQuery, encodedFragment, userInfo);
  }

  /** query 分量的编码集（okhttp QUERY_COMPONENT_ENCODE_SET） */
  static canonicalizeQuerySet(): string {
    return ' \\"\'<>#&=';
  }

  /** 供 Builder.build() 直接拼装（对应 okhttp Builder 内部的 new HttpUrl(...)） */
  static ofParts(scheme: string, host: string, port: number, encodedPath: string,
    encodedQuery: string | null, encodedFragment: string | null, userInfo: string): HttpUrl {
    return new HttpUrl(scheme, host, port, encodedPath, encodedQuery, encodedFragment, userInfo);
  }

  static builder(): HttpUrlBuilder {
    return new HttpUrlBuilder(null);
  }

  newBuilder(): HttpUrlBuilder {
    return new HttpUrlBuilder(this);
  }

  isHttps(): boolean {
    return this.scheme === 'https';
  }

  /** okhttp url.host() —— 本端就是字段 */
  hostName(): string {
    return this.host;
  }

  pathSegments(): string[] {
    const segments: string[] = [];
    let start: number = 0;
    const path: string = this.encodedPath;
    for (let i = 0; i < path.length; i++) {
      if (path.charAt(i) === '/') {
        segments.push(path.substring(start, i));
        start = i + 1;
      }
    }
    segments.push(path.substring(start));
    if (segments.length > 0 && segments[0] === '') {
      segments.shift();
    }
    return segments;
  }

  /** 解码后的 path（Cookie 的 default-path 计算用） */
  path(): string {
    return percentDecode(this.encodedPath);
  }

  toString(): string {
    const out: string[] = [];
    out.push(this.scheme);
    out.push('://');
    if (this.userInfo.length > 0) {
      out.push(this.userInfo);
      out.push('@');
    }
    if (this.host.indexOf(':') >= 0) {
      out.push('[' + this.host + ']');
    } else {
      out.push(this.host);
    }
    const defaultPort: number = this.scheme === 'https'
      ? HttpUrl.DEFAULT_PORT_HTTPS : HttpUrl.DEFAULT_PORT_HTTP;
    if (this.port !== defaultPort) {
      out.push(':' + this.port.toString());
    }
    out.push(this.encodedPath);
    if (this.encodedQuery !== null) {
      out.push('?');
      out.push(this.encodedQuery);
    }
    if (this.encodedFragment !== null) {
      out.push('#');
      out.push(this.encodedFragment);
    }
    return out.join('');
  }

  private static indexOfAny(text: string, chars: string, from: number): number {
    for (let i = from; i < text.length; i++) {
      if (chars.indexOf(text.charAt(i)) >= 0) {
        return i;
      }
    }
    return text.length;
  }

  /** path 侧：按 '/' 切段、段内 canonicalize、折叠点段、补前导 '/' 与空串段尾部处理。 */
  private static canonicalizePath(rawPath: string): string {
    if (rawPath.length === 0) {
      return '/';
    }
    const segments: string[] = [];
    let start: number = 0;
    for (let i = 0; i <= rawPath.length; i++) {
      if (i === rawPath.length || rawPath.charAt(i) === '/') {
        segments.push(rawPath.substring(start, i));
        start = i + 1;
      }
    }
    for (let i = 0; i < segments.length; i++) {
      segments[i] = HttpUrl.canonicalize(segments[i], HttpUrl.PATH_SEGMENT_ENCODE_SET,
        false, false);
    }
    const resolved: string[] = [];
    for (const segment of segments) {
      const decoded: string = percentDecode(segment);
      if (decoded === '.' || decoded === '%2e' || decoded === '%2E') {
        continue;
      }
      if (decoded === '..' || decoded === '%2e%2e' || decoded === '%2E%2E') {
        if (resolved.length > 0) {
          resolved.pop();
        }
        continue;
      }
      resolved.push(segment);
    }
    let path: string = resolved.join('/');
    if (path.length === 0 || path.charAt(0) !== '/') {
      path = '/' + path;
    }
    if (rawPath.endsWith('/') && !path.endsWith('/')) {
      path = path + '/';
    }
    return path;
  }

  /** okhttp String.canonicalize(...) 的可移植子集。 */
  static canonicalize(value: string, encodeSet: string, alreadyEncoded: boolean,
    plusIsSpace: boolean): string {
    let out: string = '';
    let i: number = 0;
    while (i < value.length) {
      const codePoint: number = value.codePointAt(i) as number;
      const ch: string = String.fromCodePoint(codePoint);
      const width: number = codePoint >= 0x10000 ? 2 : 1;
      const control: boolean = codePoint < 0x20 || codePoint === 0x7f;
      const inSet: boolean = encodeSet.indexOf(ch) >= 0;
      const percentNotEncoded: boolean = ch === '%' && (!alreadyEncoded || !isPercentEncoded(value, i));
      if (control || inSet || percentNotEncoded || codePoint >= 0x80) {
        if (ch === '\t' || ch === '\n' || ch === '\u000c' || ch === '\r') {
          // okhttp canonicalize 丢弃 tab/LF/FF/CR
          i += width;
          continue;
        }
        if (ch === ' ' && plusIsSpace) {
          out += '+';
          i += width;
          continue;
        }
        const bytes: Uint8Array = utf8Bytes(ch);
        for (let bi = 0; bi < bytes.length; bi++) {
          const b: number = bytes[bi];
          out += '%';
          out += HEX_DIGITS.charAt((b >> 4) & 0xf);
          out += HEX_DIGITS.charAt(b & 0xf);
        }
        i += width;
        continue;
      }
      out += ch;
      i += width;
    }
    return out;
  }
}

const HEX_DIGITS: string = '0123456789ABCDEF';

/** okhttp 的 isPercentEncoded(value, i)：当前位置 '%' 后跟两个十六进制位。 */
function isPercentEncoded(value: string, i: number): boolean {
  if (i + 2 >= value.length) {
    return false;
  }
  return isHex(value.charAt(i + 1)) && isHex(value.charAt(i + 2));
}

function isHex(ch: string): boolean {
  return (ch >= '0' && ch <= '9') || (ch >= 'a' && ch <= 'f') || (ch >= 'A' && ch <= 'F');
}

/** String.toByteArray(UTF_8)：孤立代理项按 okhttp/okio 写成 '?'。 */
export function utf8Bytes(value: string): Uint8Array {
  const out: number[] = [];
  for (let i = 0; i < value.length; i++) {
    const c: number = value.charCodeAt(i);
    if (c < 0x80) {
      out.push(c);
      continue;
    }
    if (c < 0x800) {
      out.push(0xc0 | (c >> 6), 0x80 | (c & 0x3f));
      continue;
    }
    if (c >= 0xd800 && c <= 0xdbff) {
      const d: number = i + 1 < value.length ? value.charCodeAt(i + 1) : 0;
      if (d >= 0xdc00 && d <= 0xdfff) {
        const cp: number = 0x10000 + ((c - 0xd800) << 10) + (d - 0xdc00);
        out.push(0xf0 | (cp >> 18), 0x80 | ((cp >> 12) & 0x3f),
          0x80 | ((cp >> 6) & 0x3f), 0x80 | (cp & 0x3f));
        i++;
        continue;
      }
      out.push(0x3f);
      continue;
    }
    if (c >= 0xdc00 && c <= 0xdfff) {
      out.push(0x3f);
      continue;
    }
    out.push(0xe0 | (c >> 12), 0x80 | ((c >> 6) & 0x3f), 0x80 | (c & 0x3f));
  }
  return new Uint8Array(out);
}

/** 严格的 %XX 解码（非法序列原样保留，与 okhttp 的 percentDecode 一致）。 */
export function percentDecode(value: string): string {
  let out: string = '';
  let i: number = 0;
  while (i < value.length) {
    const ch: string = value.charAt(i);
    if (ch === '%' && isPercentEncoded(value, i)) {
      const byte: number = parseInt(value.substring(i + 1, i + 3), 16);
      // 按 UTF-8 序列聚合
      let end: number = i + 3;
      let length: number = 1;
      if (byte >= 0xf0) {
        length = 4;
      } else if (byte >= 0xe0) {
        length = 3;
      } else if (byte >= 0xc0) {
        length = 2;
      }
      const bytes: number[] = [byte];
      let cursor: number = end;
      while (bytes.length < length && cursor + 2 < value.length + 1
        && value.charAt(cursor) === '%' && cursor + 2 < value.length + 1
        && isPercentEncoded(value, cursor)) {
        bytes.push(parseInt(value.substring(cursor + 1, cursor + 3), 16));
        cursor += 3;
      }
      end = cursor;
      out += utf8DecodeLoose(new Uint8Array(bytes));
      i = end;
      continue;
    }
    out += ch;
    i++;
  }
  return out;
}

function utf8DecodeLoose(bytes: Uint8Array): string {
  let out: string = '';
  let i: number = 0;
  while (i < bytes.length) {
    const b0: number = bytes[i];
    if (b0 < 0x80) {
      out += String.fromCharCode(b0);
      i++;
      continue;
    }
    if (b0 >= 0xc0 && b0 < 0xe0 && i + 1 < bytes.length) {
      out += String.fromCharCode(((b0 & 0x1f) << 6) | (bytes[i + 1] & 0x3f));
      i += 2;
      continue;
    }
    if (b0 >= 0xe0 && b0 < 0xf0 && i + 2 < bytes.length) {
      out += String.fromCharCode(((b0 & 0x0f) << 12) | ((bytes[i + 1] & 0x3f) << 6)
        | (bytes[i + 2] & 0x3f));
      i += 3;
      continue;
    }
    if (b0 >= 0xf0 && i + 3 < bytes.length) {
      const cp: number = ((b0 & 0x07) << 18) | ((bytes[i + 1] & 0x3f) << 12)
        | ((bytes[i + 2] & 0x3f) << 6) | (bytes[i + 3] & 0x3f);
      out += String.fromCodePoint(cp);
      i += 4;
      continue;
    }
    out += '\ufffd';
    i++;
  }
  return out;
}

export class HttpUrlBuilder {
  private schemeValue: string | null = null;
  private hostValue: string | null = null;
  private portValue: number = -1;
  private encodedPathValue: string | null = null;
  private encodedQueryValue: string | null = null;
  private encodedFragmentValue: string | null = null;
  private userInfoValue: string = '';
  private readonly queryNamesAndValues: string[] = [];

  constructor(base: HttpUrl | null) {
    if (base !== null) {
      this.schemeValue = base.scheme;
      this.hostValue = base.host;
      this.portValue = base.port;
      this.encodedPathValue = base.encodedPath;
      this.encodedFragmentValue = base.encodedFragment;
      this.userInfoValue = base.userInfo;
      // okhttp：newBuilder() 会把已有的 query 拆成名值对，后续 addQueryParameter 追加而不是覆盖
      if (base.encodedQuery !== null && base.encodedQuery.length > 0) {
        const pairs: string[] = base.encodedQuery.split('&');
        for (const pair of pairs) {
          const eq: number = pair.indexOf('=');
          if (eq < 0) {
            this.queryNamesAndValues.push(pair);
            this.queryNamesAndValues.push('');
            continue;
          }
          this.queryNamesAndValues.push(pair.substring(0, eq));
          this.queryNamesAndValues.push(pair.substring(eq + 1));
        }
      } else {
        this.encodedQueryValue = base.encodedQuery;
      }
    }
  }

  /** okhttp Builder.addQueryParameter(name, value) */
  addQueryParameter(name: string, value: string): HttpUrlBuilder {
    this.queryNamesAndValues.push(HttpUrl.canonicalize(name,
      HttpUrl.canonicalizeQuerySet(), false, false));
    this.queryNamesAndValues.push(HttpUrl.canonicalize(value,
      HttpUrl.canonicalizeQuerySet(), false, false));
    return this;
  }

  /** okhttp Builder.addEncodedQueryParameter(name, value)：原样拼接，不重编码。 */
  addEncodedQueryParameter(name: string, value: string): HttpUrlBuilder {
    this.queryNamesAndValues.push(name);
    this.queryNamesAndValues.push(value);
    return this;
  }

  /** okhttp Builder.encodedQuery(encodedQuery: String?) */
  encodedQuery(encodedQuery: string | null): HttpUrlBuilder {
    this.encodedQueryValue = encodedQuery;
    if (this.queryNamesAndValues.length > 0) {
      this.queryNamesAndValues.length = 0;
    }
    return this;
  }

  build(): HttpUrl {
    if (this.schemeValue === null || this.hostValue === null) {
      throw new Error('scheme and host are required');
    }
    let port: number = this.portValue;
    if (port < 0) {
      port = this.schemeValue === 'https' ? HttpUrl.DEFAULT_PORT_HTTPS : HttpUrl.DEFAULT_PORT_HTTP;
    }
    let query: string | null = this.encodedQueryValue;
    if (this.queryNamesAndValues.length > 0) {
      const parts: string[] = [];
      let i: number = 0;
      while (i < this.queryNamesAndValues.length) {
        const name: string = this.queryNamesAndValues[i];
        const value: string = this.queryNamesAndValues[i + 1];
        parts.push(name + '=' + value);
        i += 2;
      }
      query = parts.join('&');
    }
    const path: string = this.encodedPathValue === null ? '/' : this.encodedPathValue;
    return HttpUrl.ofParts(this.schemeValue, this.hostValue, port, path, query,
      this.encodedFragmentValue, this.userInfoValue);
  }
}
