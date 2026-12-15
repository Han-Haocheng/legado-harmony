/**
 * WebDAV 207 Multi-Status 的解析（纯函数，零 import；供 help/webdav/WebDav.ets 的 parseBody 使用）。
 *
 * 上游对照：lib/webdav/WebDav.kt:186-240 parseBody（Jsoup + utils/JsoupExtensions.kt:41-53
 * findNS / findNSPrefix）。上游依赖 DOM，本端没有 XML DOM（@ohos.xml 是流式 pull parser 且不可
 * Node 复算），因此按下面这条**等价规则**手写：命名空间前缀先扫一遍（等价 findNSPrefix("DAV:")），
 * 再按「localName 命中且前缀在该集合里」收集元素（等价 findNS）。
 *
 * 逐项对应（上游行号）：
 *  - Jsoup.parse(s, xmlParser) / parse(s) 两次尝试 -> parseDocument 单遍扫描（解析失败只影响返回值，
 *    不抛异常：上游同样 runCatching）；
 *  - document.findNSPrefix("DAV:") -> davPrefixes（xmlns="DAV:" 记为前缀 ''，xmlns:X="DAV:" 记为 'X'）；
 *  - document.findNS("response", ns) -> collectByLocalName(root, 'response', prefixes)；
 *  - element.findNS("href"/"displayname"/"getcontenttype"/"resourcetype"/"getcontentlength"/"getlastmodified")
 *    -> firstByLocalName(...)（取第一个命中）；
 *  - hrefDecode = decodeForPath(href) / fileName = removeSuffix("/").substringAfterLast("/")；
 *  - displayName：`text().takeIf { isNotEmpty }?.let { decodeForPath(it) } ?: fileName`（空即回落 fileName）；
 *  - size = getcontentlength.toLong()，失败 0；lastModify = RFC_1123_DATE_TIME 解析，失败 0。
 *
 * 两处**已知偏差**（都是 Jsoup 输出规范化不可复刻，均不影响任何判据）：
 *  1. resourcetype 上游取 `html()?.trim()`（Jsoup 会把子标签规范化成显式闭合、统一引号），
 *     本端取标签内部源码 trim。唯一用途是 isDirResource 的 `contains("collection")` 与
 *     WebDavFile.resourceType 字段值，两者都不做逐字比对。
 *  2. 文本上游走 Jsoup 的 text()（空白规范化 + 实体解码），本端做同一套（collapseWhitespace +
 *     实体解码）；纯 ASCII 的 href/displayname 逐字一致。
 */

/** 一个 <response> 条目解析出的原始字段（不含 URL 拼接，URL 由 WebDav.ets 按 baseUrl 计算） */
export class WebDavXmlEntry {
  /** <href> 原始文本（已做空白规范化与实体解码） */
  readonly href: string;
  /** 上游 decodeForPath(href)：只解百分号转义，其余字符原样 */
  readonly hrefDecoded: string;
  /** 上游 hrefDecode.removeSuffix("/").substringAfterLast("/") */
  readonly fileName: string;
  /** 上游 displayName：displayname 非空则 decodeForPath，否则回落 fileName */
  readonly displayName: string;
  /** <getcontenttype>，缺失为 '' */
  readonly contentType: string;
  /** <resourcetype> 标签内部源码 trim，缺失为 '' */
  readonly resourceType: string;
  /** <getcontentlength> 转 Long，缺失/非法为 0 */
  readonly size: number;
  /** <getlastmodified> RFC1123 转 epoch 毫秒，缺失/非法为 0 */
  readonly lastModify: number;

  constructor(href: string, hrefDecoded: string, fileName: string, displayName: string,
    contentType: string, resourceType: string, size: number, lastModify: number) {
    this.href = href;
    this.hrefDecoded = hrefDecoded;
    this.fileName = fileName;
    this.displayName = displayName;
    this.contentType = contentType;
    this.resourceType = resourceType;
    this.size = size;
    this.lastModify = lastModify;
  }

  /** 上游 WebDavFile.Companion.isDir(contentType, resourceType) */
  isDir(): boolean {
    return isDirResource(this.contentType, this.resourceType);
  }
}

/** 上游 lib/webdav/WebDavFile.kt:23-28 isDir(contentType, resourceType) */
export function isDirResource(contentType: string, resourceType: string): boolean {
  return contentType === 'httpd/unix-directory'
    || resourceType.toLowerCase().indexOf('collection') >= 0;
}

/**
 * 解析 207 响应体，返回全部 <response> 条目；解析不出任何条目时返回空数组（上游返回 emptyList）。
 * 不抛异常：上游 parseBody 的 Jsoup 调用被 runCatching 包住。
 */
export function parseMultistatusEntries(xml: string): WebDavXmlEntry[] {
  const out: WebDavXmlEntry[] = [];
  const root: XmlElement | null = parseDocument(xml);
  if (root === null) {
    return out;
  }
  const prefixes: string[] = davPrefixes(root);
  if (prefixes.length === 0) {
    // 没有任何 DAV: 命名空间声明 -> 不是 multistatus 文档（上游 findNS 同样收不到元素）
    return out;
  }
  const responses: XmlElement[] = [];
  collectByLocalName(root, 'response', prefixes, responses);
  for (let i = 0; i < responses.length; i++) {
    const response: XmlElement = responses[i];
    const hrefElement: XmlElement | null = firstByLocalName(response, 'href', prefixes);
    if (hrefElement === null) {
      continue;
    }
    const href: string = elementText(hrefElement);
    const hrefDecoded: string = decodeForPath(href);
    const fileName: string = substringAfterLast(removeSuffix(hrefDecoded, '/'), '/');
    let displayName: string = '';
    const displayElement: XmlElement | null = firstByLocalName(response, 'displayname', prefixes);
    if (displayElement !== null) {
      const raw: string = elementText(displayElement);
      if (raw.length > 0) {
        displayName = decodeForPath(raw);
      }
    }
    if (displayName.length === 0) {
      displayName = fileName;
    }
    const contentTypeElement: XmlElement | null = firstByLocalName(response, 'getcontenttype', prefixes);
    const contentType: string = contentTypeElement === null ? '' : elementText(contentTypeElement);
    const resourceTypeElement: XmlElement | null = firstByLocalName(response, 'resourcetype', prefixes);
    const resourceType: string = resourceTypeElement === null
      ? '' : elementInnerSource(resourceTypeElement, xml).trim();
    let size: number = 0;
    const sizeElement: XmlElement | null = firstByLocalName(response, 'getcontentlength', prefixes);
    if (sizeElement !== null) {
      size = toLongOrZero(elementText(sizeElement));
    }
    let lastModify: number = 0;
    const lastModifyElement: XmlElement | null = firstByLocalName(response, 'getlastmodified', prefixes);
    if (lastModifyElement !== null) {
      lastModify = parseRfc1123ToMillis(elementText(lastModifyElement));
    }
    out.push(new WebDavXmlEntry(href, hrefDecoded, fileName, displayName,
      contentType, resourceType, size, lastModify));
  }
  return out;
}

/**
 * 上游 WebDav.kt:118-155 decodeForPath + decodeSub/decodePercent：
 * 只把 %XX 序列按 UTF-8 解码，其它字符原样保留（不把 '+' 当空格，不做整串 URLDecoder 语义）。
 */
export function decodeForPath(text: string): string {
  if (text.length === 0) {
    return '';
  }
  const bytes: number[] = [];
  let i: number = 0;
  while (i < text.length) {
    const ch: string = text.charAt(i);
    if (ch === '%' && i + 2 < text.length) {
      const high: number = hexValue(text.charAt(i + 1));
      const low: number = hexValue(text.charAt(i + 2));
      if (high >= 0 && low >= 0) {
        bytes.push((high << 4) + low);
        i += 3;
        continue;
      }
    }
    // 非转义字符按 ISO-8859-1 口径落成单字节（上游 decodePercent 对非转义字节原样写）
    const code: number = text.charCodeAt(i);
    bytes.push(code & 0xFF);
    i++;
  }
  return utf8Decode(bytes);
}

/**
 * 上游 dateTimeFormatter = RFC_1123_DATE_TIME（WebDav.kt:60）：`Mon, 15 Dec 2025 07:31:02 GMT`。
 * 只支持 RFC1123 里合法的时间区写法（GMT/UTC/UT 与 ±HHMM），其它时区名解析失败 -> 0
 * （java.time 同样会抛，上游 getOrNull() ?: 0）。
 */
export function parseRfc1123ToMillis(text: string): number {
  const match: RegExpExecArray | null =
    /^(?:[A-Za-z]{3},)?\s*(\d{1,2})\s+([A-Za-z]{3})\s+(\d{4})\s+(\d{2}):(\d{2}):(\d{2})\s+(GMT|UTC|UT|[+-]\d{4})$/.exec(text.trim());
  if (match === null) {
    return 0;
  }
  const month: number = monthIndex(match[2]);
  if (month < 0) {
    return 0;
  }
  const day: number = Number(match[1]);
  const year: number = Number(match[3]);
  const hour: number = Number(match[4]);
  const minute: number = Number(match[5]);
  const second: number = Number(match[6]);
  if (day < 1 || day > 31 || hour > 23 || minute > 59 || second > 60) {
    return 0;
  }
  const utcMillis: number = Date.UTC(year, month, day, hour, minute, second);
  return utcMillis - zoneOffsetMinutes(match[7]) * 60000;
}

// ---------------------------------------------------------------- 内部实现（等价 Jsoup 的部分）

class XmlElement {
  name: string = '';
  attrs: Map<string, string> = new Map<string, string>();
  children: XmlElement[] = [];
  text: string = '';
  innerStart: number = 0;
  innerEnd: number = 0;
}

function parseDocument(xml: string): XmlElement | null {
  let index: number = 0;
  let root: XmlElement | null = null;
  const stack: XmlElement[] = [];
  while (index < xml.length) {
    const lt: number = xml.indexOf('<', index);
    if (lt < 0) {
      appendText(xml.substring(index), stack);
      break;
    }
    if (lt > index) {
      appendText(xml.substring(index, lt), stack);
    }
    if (xml.startsWith('<!--', lt)) {
      const end: number = xml.indexOf('-->', lt + 4);
      if (end < 0) {
        break;
      }
      index = end + 3;
      continue;
    }
    if (xml.startsWith('<?', lt)) {
      const end: number = xml.indexOf('?>', lt + 2);
      if (end < 0) {
        break;
      }
      index = end + 2;
      continue;
    }
    if (xml.startsWith('<!', lt)) {
      const end: number = xml.indexOf('>', lt + 2);
      if (end < 0) {
        break;
      }
      index = end + 1;
      continue;
    }
    if (xml.startsWith('</', lt)) {
      const end: number = xml.indexOf('>', lt + 2);
      if (end < 0) {
        break;
      }
      const name: string = xml.substring(lt + 2, end).trim();
      closeElement(stack, name, lt);
      index = end + 1;
      continue;
    }
    const end: number = findTagEnd(xml, lt + 1);
    if (end < 0) {
      break;
    }
    let raw: string = xml.substring(lt + 1, end);
    let selfClosing: boolean = false;
    if (raw.endsWith('/')) {
      selfClosing = true;
      raw = raw.substring(0, raw.length - 1);
    }
    const element: XmlElement | null = parseStartTag(raw);
    if (element === null) {
      index = end + 1;
      continue;
    }
    element.innerStart = end + 1;
    element.innerEnd = end + 1;
    if (stack.length === 0) {
      if (root === null) {
        root = element;
      }
    } else {
      stack[stack.length - 1].children.push(element);
    }
    if (!selfClosing) {
      stack.push(element);
    }
    index = end + 1;
  }
  // 未闭合的尾部元素按文档末尾收尾（容错；正常 207 不会走到这里）
  for (let i = 0; i < stack.length; i++) {
    stack[i].innerEnd = xml.length;
  }
  return root;
}

function closeElement(stack: XmlElement[], name: string, at: number): void {
  if (stack.length === 0) {
    return;
  }
  // 与 XML 一样按栈顶匹配；名字不匹配时也照栈顶收（容错，不抛异常）
  const top: XmlElement = stack[stack.length - 1];
  if (top.name === name) {
    top.innerEnd = at;
    stack.pop();
    return;
  }
  for (let i = stack.length - 1; i >= 0; i--) {
    if (stack[i].name === name) {
      stack[i].innerEnd = at;
      stack.splice(i, stack.length - i);
      return;
    }
  }
}

function findTagEnd(xml: string, from: number): number {
  let i: number = from;
  let quote: string = '';
  while (i < xml.length) {
    const ch: string = xml.charAt(i);
    if (quote.length > 0) {
      if (ch === quote) {
        quote = '';
      }
    } else if (ch === '"' || ch === "'") {
      quote = ch;
    } else if (ch === '>') {
      return i;
    }
    i++;
  }
  return -1;
}

function parseStartTag(raw: string): XmlElement | null {
  let i: number = 0;
  while (i < raw.length && !isSpace(raw.charAt(i))) {
    i++;
  }
  const name: string = raw.substring(0, i);
  if (name.length === 0) {
    return null;
  }
  const element: XmlElement = new XmlElement();
  element.name = name;
  while (i < raw.length) {
    while (i < raw.length && isSpace(raw.charAt(i))) {
      i++;
    }
    if (i >= raw.length) {
      break;
    }
    const start: number = i;
    while (i < raw.length) {
      const ch: string = raw.charAt(i);
      if (isSpace(ch) || ch === '=') {
        break;
      }
      i++;
    }
    const attrName: string = raw.substring(start, i);
    while (i < raw.length && isSpace(raw.charAt(i))) {
      i++;
    }
    if (raw.charAt(i) !== '=') {
      if (attrName.length > 0) {
        element.attrs.set(attrName, '');
      }
      continue;
    }
    i++;
    while (i < raw.length && isSpace(raw.charAt(i))) {
      i++;
    }
    let value: string = '';
    const quote: string = raw.charAt(i);
    if (quote === '"' || quote === "'") {
      i++;
      const end: number = raw.indexOf(quote, i);
      if (end < 0) {
        value = raw.substring(i);
        i = raw.length;
      } else {
        value = raw.substring(i, end);
        i = end + 1;
      }
    } else {
      const valueStart: number = i;
      while (i < raw.length && !isSpace(raw.charAt(i))) {
        i++;
      }
      value = raw.substring(valueStart, i);
    }
    if (attrName.length > 0) {
      element.attrs.set(attrName, decodeEntities(value));
    }
  }
  return element;
}

function appendText(text: string, stack: XmlElement[]): void {
  if (stack.length === 0 || text.length === 0) {
    return;
  }
  const top: XmlElement = stack[stack.length - 1];
  top.text += text;
}

/** 等价 Jsoup findNSPrefix("DAV:")：全树扫 xmlns / xmlns:X 且值等于 DAV: 的前缀（默认命名空间记 ''） */
function davPrefixes(root: XmlElement): string[] {
  const out: string[] = [];
  collectPrefixes(root, out);
  return out;
}

function collectPrefixes(element: XmlElement, out: string[]): void {
  const keys: string[] = Array.from(element.attrs.keys());
  for (let i = 0; i < keys.length; i++) {
    const key: string = keys[i];
    const value: string | undefined = element.attrs.get(key);
    if (value !== 'DAV:') {
      continue;
    }
    let prefix: string = '';
    if (key === 'xmlns') {
      prefix = '';
    } else if (key.startsWith('xmlns:')) {
      prefix = key.substring(6);
    } else {
      continue;
    }
    if (out.indexOf(prefix) < 0) {
      out.push(prefix);
    }
  }
  for (let i = 0; i < element.children.length; i++) {
    collectPrefixes(element.children[i], out);
  }
}

function prefixOf(name: string): string {
  const index: number = name.indexOf(':');
  return index < 0 ? '' : name.substring(0, index);
}

function localNameOf(name: string): string {
  const index: number = name.indexOf(':');
  return index < 0 ? name : name.substring(index + 1);
}

/** 等价 Element.findNS(tag, ns)：自含地收集命中元素（Jsoup 的 select 含自身与全部后代） */
function collectByLocalName(element: XmlElement, tag: string, prefixes: string[],
  out: XmlElement[]): void {
  if (localNameOf(element.name) === tag && prefixes.indexOf(prefixOf(element.name)) >= 0) {
    out.push(element);
  }
  for (let i = 0; i < element.children.length; i++) {
    collectByLocalName(element.children[i], tag, prefixes, out);
  }
}

function firstByLocalName(element: XmlElement, tag: string, prefixes: string[]): XmlElement | null {
  const hits: XmlElement[] = [];
  for (let i = 0; i < element.children.length; i++) {
    collectByLocalName(element.children[i], tag, prefixes, hits);
  }
  return hits.length === 0 ? null : hits[0];
}

/** 等价 Element.text()：后代文本节点拼接 -> 实体解码 -> 空白规范化 -> trim */
function elementText(element: XmlElement): string {
  let raw: string = element.text;
  for (let i = 0; i < element.children.length; i++) {
    raw += element.children[i].text;
    raw += descendantText(element.children[i]);
  }
  return collapseWhitespace(decodeEntities(raw));
}

function descendantText(element: XmlElement): string {
  let raw: string = '';
  for (let i = 0; i < element.children.length; i++) {
    raw += element.children[i].text;
    raw += descendantText(element.children[i]);
  }
  return raw;
}

/**
 * 等价 Element.html() 的输入：开始标签结尾到结束标签起点之间的源码
 * （innerStart/innerEnd 是同一份 xml 的下标，见文件头「已知偏差 1」）。
 */
function elementInnerSource(element: XmlElement, source: string): string {
  const start: number = element.innerStart;
  const end: number = element.innerEnd > start ? element.innerEnd : start;
  return source.substring(start, end);
}

function isSpace(ch: string): boolean {
  return ch === ' ' || ch === '\t' || ch === '\n' || ch === '\r';
}

function hexValue(ch: string): number {
  const code: number = ch.charCodeAt(0);
  if (code >= 48 && code <= 57) {
    return code - 48;
  }
  if (code >= 97 && code <= 102) {
    return code - 87;
  }
  if (code >= 65 && code <= 70) {
    return code - 55;
  }
  return -1;
}

function removeSuffix(text: string, suffix: string): string {
  if (suffix.length > 0 && text.endsWith(suffix)) {
    return text.substring(0, text.length - suffix.length);
  }
  return text;
}

function substringAfterLast(text: string, delimiter: string): string {
  const index: number = text.lastIndexOf(delimiter);
  return index < 0 ? text : text.substring(index + delimiter.length);
}

function toLongOrZero(text: string): number {
  const trimmed: string = text.trim();
  if (!/^[+-]?\d+$/.test(trimmed)) {
    return 0;
  }
  const value: number = Number(trimmed);
  return Number.isFinite(value) ? Math.trunc(value) : 0;
}

function monthIndex(name: string): number {
  const months: string[] = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  const lower: string = name.toLowerCase();
  for (let i = 0; i < months.length; i++) {
    if (months[i].toLowerCase() === lower) {
      return i;
    }
  }
  return -1;
}

function zoneOffsetMinutes(zone: string): number {
  if (zone === 'GMT' || zone === 'UTC' || zone === 'UT') {
    return 0;
  }
  const sign: number = zone.charAt(0) === '-' ? -1 : 1;
  const hours: number = Number(zone.substring(1, 3));
  const minutes: number = Number(zone.substring(3, 5));
  return sign * (hours * 60 + minutes);
}

function collapseWhitespace(text: string): string {
  let out: string = '';
  let pending: boolean = false;
  for (let i = 0; i < text.length; i++) {
    const ch: string = text.charAt(i);
    if (isSpace(ch) || ch === '\u00a0') {
      pending = out.length > 0;
      continue;
    }
    if (pending) {
      out += ' ';
      pending = false;
    }
    out += ch;
  }
  return out;
}

function decodeEntities(text: string): string {
  if (text.indexOf('&') < 0) {
    return text;
  }
  let out: string = '';
  let i: number = 0;
  while (i < text.length) {
    const ch: string = text.charAt(i);
    if (ch !== '&') {
      out += ch;
      i++;
      continue;
    }
    const semi: number = text.indexOf(';', i + 1);
    if (semi < 0 || semi - i > 12) {
      out += ch;
      i++;
      continue;
    }
    const entity: string = text.substring(i + 1, semi);
    const decoded: string | null = decodeEntity(entity);
    if (decoded === null) {
      out += ch;
      i++;
      continue;
    }
    out += decoded;
    i = semi + 1;
  }
  return out;
}

function decodeEntity(entity: string): string | null {
  if (entity === 'amp') {
    return '&';
  }
  if (entity === 'lt') {
    return '<';
  }
  if (entity === 'gt') {
    return '>';
  }
  if (entity === 'quot') {
    return '"';
  }
  if (entity === 'apos') {
    return "'";
  }
  if (entity === 'nbsp') {
    return '\u00a0';
  }
  if (entity.startsWith('#x') || entity.startsWith('#X')) {
    const value: number = parseInt(entity.substring(2), 16);
    return Number.isFinite(value) ? String.fromCharCode(value) : null;
  }
  if (entity.startsWith('#')) {
    const value: number = parseInt(entity.substring(1), 10);
    return Number.isFinite(value) ? String.fromCharCode(value) : null;
  }
  return null;
}

function utf8Decode(bytes: number[]): string {
  let out: string = '';
  let i: number = 0;
  while (i < bytes.length) {
    const b0: number = bytes[i] & 0xFF;
    if (b0 < 0x80) {
      out += String.fromCharCode(b0);
      i++;
      continue;
    }
    if (b0 >= 0xC0 && b0 < 0xE0 && i + 1 < bytes.length) {
      const b1: number = bytes[i + 1] & 0x3F;
      out += String.fromCharCode(((b0 & 0x1F) << 6) | b1);
      i += 2;
      continue;
    }
    if (b0 >= 0xE0 && b0 < 0xF0 && i + 2 < bytes.length) {
      const b1: number = bytes[i + 1] & 0x3F;
      const b2: number = bytes[i + 2] & 0x3F;
      out += String.fromCharCode(((b0 & 0x0F) << 12) | (b1 << 6) | b2);
      i += 3;
      continue;
    }
    if (b0 >= 0xF0 && i + 3 < bytes.length) {
      const b1: number = bytes[i + 1] & 0x3F;
      const b2: number = bytes[i + 2] & 0x3F;
      const b3: number = bytes[i + 3] & 0x3F;
      const code: number = ((b0 & 0x07) << 18) | (b1 << 12) | (b2 << 6) | b3;
      const offset: number = code - 0x10000;
      out += String.fromCharCode(0xD800 + (offset >> 10), 0xDC00 + (offset & 0x3FF));
      i += 4;
      continue;
    }
    // 非法序列：按 ISO-8859-1 原样落字符（上游 decodePercent 对坏字节也是原样写）
    out += String.fromCharCode(b0);
    i++;
  }
  return out;
}
