/**
 * RSS 默认解析器用的 XML 拉取器 —— 上游 org.xmlpull.v1.XmlPullParser 的平台替身。
 *
 * 为什么不用 @kit.ArkTS 的 xml.XmlPullParser：那是回调式的（tagValueCallbackFunction /
 * tokenValueCallbackFunction），拿不到 next() / nextText() / getName() 这些上游 RssParserDefault
 * 逐步依赖的同步语义；而本文件是纯 TS 逻辑，既能进 ArkTS 产物，也能在 Node 里逐事件重放（golden 验证）。
 * 事件语义按 Android 的 KXmlParser 对齐，探针证据见 .refs/rss-case/tools/Probe.kt：
 *  - 事件类型常量与 org.xmlpull.v1.XmlPullParser 一致（START_DOCUMENT=0 / END_DOCUMENT=1 /
 *    START_TAG=2 / END_TAG=3 / TEXT=4）；
 *  - CDATA 段按 TEXT 上报（与 kxml2 一致：nextText 读到的是 CDATA 原文）；
 *  - 自闭合标签先给 START_TAG（isEmptyElementTag=true），下一次 next() 给同名 END_TAG；
 *  - TEXT 事件的 getName() 为 null（kxml2 2.3.0 实测；Android 旧分支返回外层元素名，二者在
 *    RssParserDefault 的 pubDate 分支上产出相同，见 .refs/rss-case/README.md §4）；
 *  - nextText() 的三种结局照抄 XmlPullParser：紧跟 END_TAG 返回空串；紧跟 START_TAG 抛异常；
 *    文本后面不是 END_TAG 也抛异常。
 */

export const XML_START_DOCUMENT: number = 0;
export const XML_END_DOCUMENT: number = 1;
export const XML_START_TAG: number = 2;
export const XML_END_TAG: number = 3;
export const XML_TEXT: number = 4;

/** 一个 XML 事件：属性只在 START_TAG 上非空 */
class XmlToken {
  type: number = XML_START_DOCUMENT;
  name: string | null = null;
  text: string = '';
  empty: boolean = false;
  attrs: Map<string, string> = new Map<string, string>();
}

/** 解析失败（对应 XmlPullParserException；消息带位置，便于定位坏 feed） */
export class XmlPullException extends Error {
  constructor(message: string) {
    super(message);
    this.name = 'XmlPullException';
  }
}

function isNameChar(ch: string): boolean {
  if (ch.length === 0) {
    return false;
  }
  const c: number = ch.charCodeAt(0);
  // 字母/digit/._:- 以及非 ASCII（中文标签名在 RSS 里罕见，但 XML 允许）
  return (c >= 0x30 && c <= 0x39) || (c >= 0x41 && c <= 0x5a) || (c >= 0x61 && c <= 0x7a)
    || c === 0x2d || c === 0x2e || c === 0x5f || c === 0x3a || c > 0x7f;
}

function isSpace(ch: string): boolean {
  return ch === ' ' || ch === '\t' || ch === '\n' || ch === '\r';
}

/** XML 预定义实体 + 数字实体解码（与 kxml2 的 Text 解码口径一致） */
export function decodeXmlEntities(text: string): string {
  if (text.indexOf('&') < 0) {
    return text;
  }
  let out: string = '';
  let i: number = 0;
  while (i < text.length) {
    const amp: number = text.indexOf('&', i);
    if (amp < 0) {
      out += text.substring(i);
      break;
    }
    out += text.substring(i, amp);
    const semi: number = text.indexOf(';', amp + 1);
    if (semi < 0) {
      out += text.substring(amp);
      break;
    }
    const body: string = text.substring(amp + 1, semi);
    const decoded: string = decodeEntity(body);
    if (decoded.length === 0) {
      // 未声明的实体：kxml2 会抛 XmlPullParserException；这里保留原文（不吞字符），
      // 坏 feed 仍能解析出标题/链接（行为差异记在 .refs/rss-case/README.md §4）
      out += text.substring(amp, semi + 1);
    } else {
      out += decoded;
    }
    i = semi + 1;
  }
  return out;
}

function decodeEntity(body: string): string {
  if (body === 'amp') {
    return '&';
  }
  if (body === 'lt') {
    return '<';
  }
  if (body === 'gt') {
    return '>';
  }
  if (body === 'quot') {
    return '"';
  }
  if (body === 'apos') {
    return "'";
  }
  if (body.startsWith('#x') || body.startsWith('#X')) {
    const code: number = parseInt(body.substring(2), 16);
    return Number.isFinite(code) && code >= 0 ? String.fromCharCode(code) : '';
  }
  if (body.startsWith('#')) {
    const code: number = parseInt(body.substring(1), 10);
    return Number.isFinite(code) && code >= 0 ? String.fromCharCode(code) : '';
  }
  return '';
}

/**
 * XmlPullParser 的同步门面：一次性把 XML 扫成事件数组，再按 next()/nextText()/getName() 走。
 * 与上游一样，首次 eventType 是 START_DOCUMENT，next() 之后才到第一个标签。
 */
export class RssXmlPull {
  private readonly tokens: XmlToken[] = [];
  private position: number = -1;

  constructor(xml: string) {
    this.tokens = RssXmlPull.tokenize(xml);
  }

  /** 当前事件类型（START_DOCUMENT / END_DOCUMENT / START_TAG / END_TAG / TEXT） */
  getEventType(): number {
    if (this.position < 0) {
      return XML_START_DOCUMENT;
    }
    if (this.position >= this.tokens.length) {
      return XML_END_DOCUMENT;
    }
    return this.tokens[this.position].type;
  }

  /** 当前事件是否是「空元素」（只在 START_TAG 上有效；其他事件抛错，与 kxml2 一致） */
  isEmptyElementTag(): boolean {
    if (this.getEventType() !== XML_START_TAG) {
      throw new XmlPullException('XmlPullParserException: the current event is not START_TAG');
    }
    return this.current().empty;
  }

  /** 当前标签名；TEXT / 文档事件返回 null（kxml2 口径） */
  getName(): string | null {
    const type: number = this.getEventType();
    if (type !== XML_START_TAG && type !== XML_END_TAG) {
      return null;
    }
    return this.current().name;
  }

  /** 当前事件的文本：TEXT 返回文本，其他事件返回 null（kxml2 口径） */
  getText(): string | null {
    return this.getEventType() === XML_TEXT ? this.current().text : null;
  }

  getAttributeCount(): number {
    return this.getEventType() === XML_START_TAG ? this.current().attrs.size : -1;
  }

  /**
   * 属性取值（namespace 传 null）：先按原始名精确匹配，再按去前缀的局部名匹配。
   * 上游 isNamespaceAware=false，属性名保留 "media:..." 前缀，但取 url/type 时都是无前缀属性，
   * 精确匹配已足够；局部名兜底只为容忍 <media:thumbnail media:url="..."> 这类写法。
   */
  getAttributeValue(namespace: string | null, name: string): string | null {
    if (this.getEventType() !== XML_START_TAG) {
      return null;
    }
    const attrs: Map<string, string> = this.current().attrs;
    const exact: string | undefined = attrs.get(name);
    if (exact !== undefined) {
      return exact;
    }
    let found: string | null = null;
    attrs.forEach((value: string, key: string) => {
      if (found === null) {
        const colon: number = key.indexOf(':');
        if (colon >= 0 && key.substring(colon + 1) === name) {
          found = value;
        }
      }
    });
    return found;
  }

  /** 前进一个事件，返回新的事件类型 */
  next(): number {
    if (this.position < this.tokens.length) {
      this.position += 1;
    }
    return this.getEventType();
  }

  /**
   * 读取当前 START_TAG 的文本内容（kxml2 XmlPullParser.nextText 的等价实现）：
   *  - 下一个事件是 TEXT：返回文本，并保证再下一个事件是 END_TAG，否则抛错；
   *  - 下一个事件是 END_TAG：返回空串（空标签）；
   *  - 其它：抛错。
   */
  nextText(): string {
    if (this.getEventType() !== XML_START_TAG) {
      throw new XmlPullException('XmlPullParserException: parser must be on START_TAG to read next text');
    }
    let type: number = this.next();
    if (type === XML_TEXT) {
      const result: string = this.getText() === null ? '' : this.getText() as string;
      type = this.next();
      if (type !== XML_END_TAG) {
        throw new XmlPullException('XmlPullParserException: event TEXT must be immediately followed by END_TAG');
      }
      return result;
    }
    if (type === XML_END_TAG) {
      return '';
    }
    throw new XmlPullException('XmlPullParserException: parser must be on START_TAG or TEXT to read text');
  }

  private current(): XmlToken {
    return this.tokens[this.position];
  }

  // ------------------------------------------------------------ 扫描

  private static tokenize(xml: string): XmlToken[] {
    const tokens: XmlToken[] = [];
    const length: number = xml.length;
    let i: number = 0;
    while (i < length) {
      const lt: number = xml.indexOf('<', i);
      if (lt < 0) {
        RssXmlPull.pushText(tokens, xml.substring(i));
        break;
      }
      if (lt > i) {
        RssXmlPull.pushText(tokens, xml.substring(i, lt));
      }
      if (xml.startsWith('<!--', lt)) {
        const end: number = xml.indexOf('-->', lt + 4);
        i = end < 0 ? length : end + 3;
        continue;
      }
      if (xml.startsWith('<![CDATA[', lt)) {
        const end: number = xml.indexOf(']]>', lt + 9);
        const text: string = end < 0 ? xml.substring(lt + 9) : xml.substring(lt + 9, end);
        const token = new XmlToken();
        token.type = XML_TEXT;
        token.text = text;
        tokens.push(token);
        i = end < 0 ? length : end + 3;
        continue;
      }
      if (xml.startsWith('<?', lt)) {
        const end: number = xml.indexOf('?>', lt + 2);
        i = end < 0 ? length : end + 2;
        continue;
      }
      if (xml.startsWith('<!', lt)) {
        // DOCTYPE：内部子集可能含 >，按 [ ] 配对跳过
        let depth: number = 0;
        let j: number = lt + 2;
        while (j < length) {
          const ch: string = xml.charAt(j);
          if (ch === '[') {
            depth += 1;
          } else if (ch === ']') {
            depth -= 1;
          } else if (ch === '>' && depth <= 0) {
            break;
          }
          j += 1;
        }
        i = j >= length ? length : j + 1;
        continue;
      }
      if (xml.startsWith('</', lt)) {
        const end: number = xml.indexOf('>', lt + 2);
        const rawName: string = xml.substring(lt + 2, end < 0 ? length : end).trim();
        const token = new XmlToken();
        token.type = XML_END_TAG;
        token.name = rawName;
        tokens.push(token);
        i = end < 0 ? length : end + 1;
        continue;
      }
      // START_TAG
      const parsed: TagScan = RssXmlPull.scanTag(xml, lt);
      const token = new XmlToken();
      token.type = XML_START_TAG;
      token.name = parsed.name;
      token.attrs = parsed.attrs;
      token.empty = parsed.empty;
      tokens.push(token);
      if (parsed.empty) {
        const endToken = new XmlToken();
        endToken.type = XML_END_TAG;
        endToken.name = parsed.name;
        tokens.push(endToken);
      }
      i = parsed.nextIndex;
    }
    return tokens;
  }

  private static pushText(tokens: XmlToken[], raw: string): void {
    if (raw.length === 0) {
      return;
    }
    const token = new XmlToken();
    token.type = XML_TEXT;
    token.text = decodeXmlEntities(raw);
    tokens.push(token);
  }

  /** 扫一个开始标签：<name attr="v" attr2='v2'/> */
  private static scanTag(xml: string, start: number): TagScan {
    const result = new TagScan();
    const length: number = xml.length;
    let i: number = start + 1;
    while (i < length && isSpace(xml.charAt(i))) {
      i += 1;
    }
    let nameEnd: number = i;
    while (nameEnd < length && isNameChar(xml.charAt(nameEnd))) {
      nameEnd += 1;
    }
    result.name = xml.substring(i, nameEnd);
    i = nameEnd;
    while (i < length) {
      while (i < length && isSpace(xml.charAt(i))) {
        i += 1;
      }
      if (i >= length) {
        break;
      }
      const ch: string = xml.charAt(i);
      if (ch === '>' || (ch === '/' && xml.charAt(i + 1) === '>')) {
        result.empty = ch === '/';
        result.nextIndex = ch === '/' ? i + 2 : i + 1;
        return result;
      }
      // 属性名
      let attrStart: number = i;
      while (i < length && isNameChar(xml.charAt(i))) {
        i += 1;
      }
      if (i === attrStart) {
        // 非法字符：跳过，避免死循环
        i += 1;
        continue;
      }
      const attrName: string = xml.substring(attrStart, i);
      while (i < length && isSpace(xml.charAt(i))) {
        i += 1;
      }
      if (xml.charAt(i) !== '=') {
        continue;
      }
      i += 1;
      while (i < length && isSpace(xml.charAt(i))) {
        i += 1;
      }
      const quote: string = xml.charAt(i);
      if (quote !== '"' && quote !== "'") {
        continue;
      }
      i += 1;
      const valueStart: number = i;
      while (i < length && xml.charAt(i) !== quote) {
        i += 1;
      }
      const value: string = decodeXmlEntities(xml.substring(valueStart, i));
      result.attrs.set(attrName, value);
      i += 1;
    }
    result.nextIndex = length;
    return result;
  }
}

/** scanTag 的返回值（ArkTS 不支持返回匿名对象字面量） */
class TagScan {
  name: string = '';
  attrs: Map<string, string> = new Map<string, string>();
  empty: boolean = false;
  nextIndex: number = 0;
}
