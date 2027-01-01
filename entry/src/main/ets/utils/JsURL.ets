/**
 * 上游 utils/JsURL.kt（41 行）1:1 落地：JS 侧 URL 解析对象。
 *
 *   class JsURL(url: String, baseUrl: String? = null) {
 *       val searchParams: Map<String, String>?
 *       val host: String
 *       val origin: String
 *       val pathname: String
 *   }
 *
 * 平台边界（档 4 替身）：
 *  - java.net.URL / URLDecoder → 本文件内 parseUrl / resolveUrl / urlDecode（按 java.net.URL 的字段口径）；
 *  - origin 的两个分支照抄上游模板串 `"${mUrl.protocol}://$host:${mUrl}:${mUrl.port}"` /
 *    `"${mUrl.protocol}://$host:${mUrl}"`（`${mUrl}` 调 URL.toString()，上游把整串 URL 拼进了 origin —— 照抄，
 *    不修正；本实现以解析时的原始 URL 串作 href，正则归一化类差异见 case README）；
 *  - searchParams 的 `split("=", limit = 2)` 用 indexOf('=') 承载（JS split(limit) 会丢弃第二段余下内容）；
 *  - URLDecoder.decode(x, "utf-8")：'+' → 空格、%XX → 字节、整体 UTF-8 解码，非法转义抛 IllegalArgumentException。
 * JsPurePrelude.ets 内的 __jsUrl 是 QuickJS 运行时内部脚本（不能 import ArkTS），与本草文件分属两套运行时。
 */
import { utf8Encode, forName } from './Charsets';

class ParsedUrl {
  protocol: string = '';
  host: string = '';
  port: number = -1;
  path: string = '';
  query: string | null = null;
  href: string = '';
}

function parseUrl(urlStr: string): ParsedUrl {
  const input: string = urlStr;
  const regex: RegExp = new RegExp('^([a-zA-Z][a-zA-Z0-9+.-]*):\\/\\/([^\\/?#]*)([^?#]*)(?:\\?([^#]*))?(?:#(.*))?$');
  const m: RegExpExecArray | null = regex.exec(input);
  if (m === null) {
    throw new Error('MalformedURLException: no protocol: ' + input);
  }
  const parsed: ParsedUrl = new ParsedUrl();
  parsed.protocol = m[1].toLowerCase();
  const authority: string = m[2];
  parsed.path = m[3];
  parsed.query = m[4] === undefined ? null : m[4];
  parsed.href = input;
  let hostPart: string = authority;
  const at: number = authority.lastIndexOf('@');
  if (at >= 0) {
    hostPart = authority.substring(at + 1);
  }
  if (hostPart.length > 0 && hostPart.charAt(0) === '[') {
    const close: number = hostPart.indexOf(']');
    parsed.host = close > 0 ? hostPart.substring(1, close) : hostPart;
    if (close > 0 && close + 1 < hostPart.length && hostPart.charAt(close + 1) === ':') {
      const pt: string = hostPart.substring(close + 2);
      parsed.port = pt.length === 0 ? -1 : parseInt(pt, 10);
      if (isNaN(parsed.port)) {
        throw new Error('MalformedURLException: invalid port: ' + input);
      }
    }
  } else {
    const portIdx: number = hostPart.lastIndexOf(':');
    if (portIdx >= 0) {
      parsed.host = hostPart.substring(0, portIdx);
      const pt: string = hostPart.substring(portIdx + 1);
      parsed.port = pt.length === 0 ? -1 : parseInt(pt, 10);
      if (isNaN(parsed.port)) {
        throw new Error('MalformedURLException: invalid port: ' + input);
      }
    } else {
      parsed.host = hostPart;
    }
  }
  return parsed;
}

function resolveUrl(relative: string, baseUrl: string): ParsedUrl {
  const base: ParsedUrl = parseUrl(baseUrl);
  const rel: string = relative;
  if (new RegExp('^[a-zA-Z][a-zA-Z0-9+.-]*:\\/\\/').test(rel)) {
    return parseUrl(rel);
  }
  const authority: string = base.host + (base.port > 0 ? ':' + base.port.toString() : '');
  const basePath: string = base.path === '' ? '/' : base.path;
  if (rel.length > 0 && rel.charAt(0) === '/') {
    return parseUrl(base.protocol + '://' + authority + rel);
  }
  const dir: string = basePath.substring(0, basePath.lastIndexOf('/') + 1);
  if (rel.length > 0 && rel.charAt(0) === '?') {
    // java.net.URL 对「?query」相对 spec：先裁掉 base 路径末段再拼（实测 base=/a/c → /a/?q=2）。
    return parseUrl(base.protocol + '://' + authority + dir + rel);
  }
  return parseUrl(base.protocol + '://' + authority + dir + rel);
}

/** URLDecoder.decode(s, "utf-8")。 */
function urlDecode(s: string): string {
  const bytes: number[] = [];
  let i: number = 0;
  while (i < s.length) {
    const ch: string = s.charAt(i);
    if (ch === '+') {
      bytes.push(0x20);
      i++;
      continue;
    }
    if (ch === '%') {
      if (i + 2 >= s.length) {
        throw new Error('IllegalArgumentException: incomplete trailing escape');
      }
      const hex: string = s.substring(i + 1, i + 3);
      if (!new RegExp('^[0-9a-fA-F]{2}$').test(hex)) {
        throw new Error('IllegalArgumentException: illegal hex characters in escape: ' + hex);
      }
      bytes.push(parseInt(hex, 16));
      i += 3;
      continue;
    }
    const encoded: Uint8Array = utf8Encode(ch);
    for (let k: number = 0; k < encoded.length; k++) {
      bytes.push(encoded[k]);
    }
    i++;
  }
  const out: Uint8Array = new Uint8Array(bytes.length);
  for (let k: number = 0; k < bytes.length; k++) {
    out[k] = bytes[k];
  }
  return forName('UTF-8').decode(out);
}

export class JsURL {
  readonly searchParams: Map<string, string> | null;
  readonly host: string;
  readonly origin: string;
  readonly pathname: string;

  constructor(url: string, baseUrl: string | null = null) {
    const mUrl: ParsedUrl = (baseUrl !== null && baseUrl.length > 0) ? resolveUrl(url, baseUrl) : parseUrl(url);
    this.host = mUrl.host;
    if (mUrl.port > 0) {
      this.origin = mUrl.protocol + '://' + this.host + ':' + mUrl.href + ':' + mUrl.port.toString();
    } else {
      this.origin = mUrl.protocol + '://' + this.host + ':' + mUrl.href;
    }
    this.pathname = mUrl.path;
    const query: string | null = mUrl.query;
    if (query === null) {
      this.searchParams = null;
    } else {
      const map: Map<string, string> = new Map<string, string>();
      const parts: string[] = query.split('&');
      for (let i: number = 0; i < parts.length; i++) {
        const part: string = parts[i];
        const eq: number = part.indexOf('=');
        if (eq < 0) {
          throw new RangeError('ArrayIndexOutOfBoundsException: ' + part);
        }
        map.set(part.substring(0, eq), urlDecode(part.substring(eq + 1)));
      }
      this.searchParams = map;
    }
  }
}
