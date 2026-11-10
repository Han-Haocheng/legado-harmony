// ArkTS 版：复现 jsoup 1.16.2 Element.prettyPrint()（默认 outputSettings）的块级换行结构。
// 语义与 ../ts/BlockNewline.ts 逐条一致；差异只在 ArkTS 语法层：
//   * 判别联合 -> 单 Token 类 + kind 字符串
//   * Record/索引签名 -> Map
//   * for..of over string -> 按 UTF-16 code unit 下标循环（显式处理代理对）
//   * String.fromCodePoint -> 手写代理对拼接
//   * 局部闭包 -> Serializer 类方法
//
// 对应 jsoup 源码：Element.outerHtmlHead/Tail、shouldIndent、isFormatAsBlock、isInlineable、
// Node.indent、Node.isEffectivelyFirst、TextNode.outerHtmlHead、Comment.outerHtmlHead、
// CDataNode、DataNode、Attributes.html、Attribute.htmlNoValidate、Entities.escape、
// StringUtil.isWhitespace、Entities.unescape、Tag 五张表。
//
// 不复现（属于树修复）：隐式闭合 p/li/td/tr、tbody 插入、foster parenting、</p> 造空 p、
// 外来内容大小写保留。详见 .refs/epub-blocknewline-case/README.md。

import { JSOUP_BASE_ENTITY_NAMES, JSOUP_ENTITY_DATA } from './JsoupEntities';

const ENTITY_SEPARATOR: string = '\u0001';
const MAX_ENTITY_NAME: number = 32;

const NS_HTML: string = 'html';
const NS_SVG: string = 'svg';
const NS_MATHML: string = 'mathml';

const PREV_NONE: string = 'none';
const PREV_TEXT: string = 'text';
const PREV_BLANKTEXT: string = 'blanktext';
const PREV_ELEMENT: string = 'element';
const PREV_BR: string = 'br';
const PREV_COMMENT: string = 'comment';
const PREV_CDATA: string = 'cdata';

const KIND_TEXT: string = 'text';
const KIND_START: string = 'start';
const KIND_END: string = 'end';
const KIND_COMMENT: string = 'comment';
const KIND_CDATA: string = 'cdata';
const KIND_DOCTYPE: string = 'doctype';
const KIND_XMLDECL: string = 'xmldecl';

// ---------------------------------------------------------------------------
// Tag 元数据（jsoup 1.16.2 Tag.java）
// ---------------------------------------------------------------------------

function toSet(source: string): Set<string> {
  const set: Set<string> = new Set<string>();
  const parts: string[] = source.split(' ');
  for (let i = 0; i < parts.length; i++) {
    if (parts[i].length > 0) {
      set.add(parts[i]);
    }
  }
  return set;
}

const BLOCK_TAGS: Set<string> = toSet('html head body frameset script noscript style meta link title frame ' +
  'noframes section nav aside hgroup header footer p h1 h2 h3 h4 h5 h6 ul ol pre div blockquote hr address ' +
  'figure figcaption form fieldset ins del dl dt dd li table caption thead tfoot tbody colgroup col tr th td ' +
  'video audio canvas details menu plaintext template article main svg math center dir applet marquee listing');

const INLINE_TAGS: Set<string> = toSet('object base font tt i b u big small em strong dfn code samp kbd var cite ' +
  'abbr time acronym mark ruby rt rp rtc a img br wbr map q sub sup bdo iframe embed span input select textarea ' +
  'label button optgroup option legend datalist keygen output progress meter area param source track summary ' +
  'command device basefont bgsound menuitem data bdi s strike nobr rb text mi mo msup mn mtext');

const EMPTY_TAGS: Set<string> = toSet('meta link base frame img br wbr embed hr input keygen col command device ' +
  'area basefont bgsound menuitem param source track');

const FORMAT_AS_INLINE_TAGS: Set<string> = toSet('title a p h1 h2 h3 h4 h5 h6 pre address li th td script style ' +
  'ins del s');

const PRESERVE_WS_TAGS: Set<string> = toSet('pre plaintext title textarea');

const SVG_TAGS: Set<string> = toSet('svg text');
const MATHML_TAGS: Set<string> = toSet('math mi mo msup mn mtext');

const BOOLEAN_ATTRIBUTES: Set<string> = toSet('allowfullscreen async autofocus checked compact declare default ' +
  'defer disabled formnovalidate hidden inert ismap itemscope multiple muted nohref noresize noshade novalidate ' +
  'nowrap open readonly required reversed seamless selected sortable truespeed typemustmatch');

const KNOWN_TAGS: Set<string> = new Set<string>();
const TAG_TABLES: Set<string>[] = [BLOCK_TAGS, INLINE_TAGS, EMPTY_TAGS, FORMAT_AS_INLINE_TAGS, PRESERVE_WS_TAGS];
for (let t = 0; t < TAG_TABLES.length; t++) {
  const table: Set<string> = TAG_TABLES[t];
  const names: string[] = Array.from(table);
  for (let i = 0; i < names.length; i++) {
    KNOWN_TAGS.add(names[i]);
  }
}

export class TagInfo {
  readonly name: string;
  readonly isBlock: boolean;
  readonly formatAsBlock: boolean;
  readonly empty: boolean;
  readonly preserveWhitespace: boolean;

  constructor(name: string, isBlock: boolean, formatAsBlock: boolean, empty: boolean, preserveWhitespace: boolean) {
    this.name = name;
    this.isBlock = isBlock;
    this.formatAsBlock = formatAsBlock;
    this.empty = empty;
    this.preserveWhitespace = preserveWhitespace;
  }
}

function htmlTagInfo(name: string): TagInfo {
  if (!KNOWN_TAGS.has(name)) {
    return new TagInfo(name, false, true, false, false);
  }
  let isBlock: boolean = BLOCK_TAGS.has(name);
  let formatAsBlock: boolean = isBlock;
  if (INLINE_TAGS.has(name)) {
    isBlock = false;
    formatAsBlock = false;
  }
  if (FORMAT_AS_INLINE_TAGS.has(name)) {
    formatAsBlock = false;
  }
  return new TagInfo(name, isBlock, formatAsBlock, EMPTY_TAGS.has(name), PRESERVE_WS_TAGS.has(name));
}

function foreignTagInfo(name: string, ns: string): TagInfo {
  if (ns === NS_SVG && SVG_TAGS.has(name)) {
    return htmlTagInfo(name);
  }
  if (ns === NS_MATHML && MATHML_TAGS.has(name)) {
    return htmlTagInfo(name);
  }
  return new TagInfo(name, false, true, false, false);
}

function resolveTagInfo(name: string, ns: string): TagInfo {
  return ns === NS_HTML ? htmlTagInfo(name) : foreignTagInfo(name, ns);
}

// ---------------------------------------------------------------------------
// 实体
// ---------------------------------------------------------------------------

function buildEntityMap(): Map<string, string> {
  const map: Map<string, string> = new Map<string, string>();
  const entries: string[] = JSOUP_ENTITY_DATA.split(ENTITY_SEPARATOR);
  for (let i = 0; i < entries.length; i++) {
    const entry: string = entries[i];
    const eq: number = entry.indexOf('=');
    if (eq > 0) {
      map.set(entry.substring(0, eq), entry.substring(eq + 1));
    }
  }
  return map;
}

const ENTITIES: Map<string, string> = buildEntityMap();

/** Entities.isBaseNamedEntity：这些 HTML4 名字允许缺分号 */
const BASE_ENTITY_NAMES: Set<string> = toSet(JSOUP_BASE_ENTITY_NAMES);

function isJsoupWhitespace(cp: number): boolean {
  return cp === 0x20 || cp === 0x09 || cp === 0x0a || cp === 0x0c || cp === 0x0d;
}

function isAllJsoupWhitespace(text: string): boolean {
  for (let i = 0; i < text.length; i++) {
    if (!isJsoupWhitespace(text.charCodeAt(i))) {
      return false;
    }
  }
  return true;
}

function codePointToString(cp: number): string {
  if (cp <= 0xffff) {
    return String.fromCharCode(cp);
  }
  const v: number = cp - 0x10000;
  const high: number = 0xd800 + Math.floor(v / 0x400);
  const low: number = 0xdc00 + (v % 0x400);
  return String.fromCharCode(high) + String.fromCharCode(low);
}

function isAsciiDigit(ch: string): boolean {
  return ch >= '0' && ch <= '9';
}

function isHexDigit(ch: string): boolean {
  return isAsciiDigit(ch) || (ch >= 'a' && ch <= 'f') || (ch >= 'A' && ch <= 'F');
}

function isAsciiAlnum(ch: string): boolean {
  return isAsciiDigit(ch) || (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z');
}

/** Tokeniser.notCharRefCharsSorted：紧跟 '&' 时不能起头字符引用 */
const NOT_CHAR_REF: Set<string> = new Set<string>(['\t', '\n', '\r', '\f', ' ', '<', '&']);

/** Tokeniser.win1252Extensions：0x80-0x9F 的数值引用按 Windows-1252 解释 */
const WIN1252: number[] = [
  0x20ac, 0x0081, 0x201a, 0x0192, 0x201e, 0x2026, 0x2020, 0x2021,
  0x02c6, 0x2030, 0x0160, 0x2039, 0x0152, 0x008d, 0x017d, 0x008f,
  0x0090, 0x2018, 0x2019, 0x201c, 0x201d, 0x2022, 0x2013, 0x2014,
  0x02dc, 0x2122, 0x0161, 0x203a, 0x0153, 0x009d, 0x017e, 0x0178
];

/**
 * 与 jsoup Tokeniser.consumeCharacterReference 一致：
 * 数字引用可缺分号；命名引用要求「base 名（HTML4）」或「full 名 + 分号」，不做前缀回退；
 * 属性值里如果后面紧跟字母/数字/=/-/_ 则不解码。
 */
export function decodeEntities(raw: string, inAttribute: boolean = false): string {
  if (raw.indexOf('&') < 0) {
    return raw;
  }
  let out: string = '';
  let i: number = 0;
  while (i < raw.length) {
    const amp: number = raw.indexOf('&', i);
    if (amp < 0) {
      out += raw.substring(i);
      break;
    }
    out += raw.substring(i, amp);
    const after: string = amp + 1 < raw.length ? raw.charAt(amp + 1) : '';
    if (after.length === 0 || NOT_CHAR_REF.has(after)) {
      out += '&';
      i = amp + 1;
      continue;
    }
    if (after === '#') {
      let j: number = amp + 2;
      let hex: boolean = false;
      if (j < raw.length && (raw.charAt(j) === 'x' || raw.charAt(j) === 'X')) {
        hex = true;
        j++;
      }
      const digitsStart: number = j;
      while (j < raw.length) {
        const ch: string = raw.charAt(j);
        const ok: boolean = hex ? isHexDigit(ch) : isAsciiDigit(ch);
        if (!ok) {
          break;
        }
        j++;
      }
      if (j === digitsStart) {
        out += '&';
        i = amp + 1;
        continue;
      }
      let cp: number = parseInt(raw.substring(digitsStart, j), hex ? 16 : 10);
      if (j < raw.length && raw.charAt(j) === ';') {
        j++;
      }
      if (cp > 0x10ffff || (cp >= 0xd800 && cp <= 0xdfff)) {
        cp = 0xfffd;
      } else if (cp >= 0x80 && cp <= 0x9f) {
        cp = WIN1252[cp - 0x80];
      }
      out += codePointToString(cp);
      i = j;
      continue;
    }
    let j: number = amp + 1;
    while (j < raw.length && isLetter(raw.charAt(j))) {
      j++;
    }
    while (j < raw.length && isAsciiDigit(raw.charAt(j))) {
      j++;
    }
    const name: string = raw.substring(amp + 1, j);
    const looksLegit: boolean = j < raw.length && raw.charAt(j) === ';';
    const value: string | undefined = ENTITIES.get(name);
    const found: boolean = BASE_ENTITY_NAMES.has(name) || (value !== undefined && looksLegit);
    if (name.length === 0 || !found || value === undefined) {
      out += '&';
      i = amp + 1;
      continue;
    }
    if (inAttribute) {
      const nextCh: string = j < raw.length ? raw.charAt(j) : '';
      if (nextCh.length > 0 && (isAsciiAlnum(nextCh) || nextCh === '=' || nextCh === '-' || nextCh === '_')) {
        out += '&';
        i = amp + 1;
        continue;
      }
    }
    out += value;
    i = looksLegit ? j + 1 : j;
  }
  return out;
}

export function escapeEntities(text: string, inAttribute: boolean, normaliseWhite: boolean,
  trimLeading: boolean, trimTrailing: boolean): string {
  let out: string = '';
  let lastWasWhite: boolean = false;
  let reachedNonWhite: boolean = false;
  let skipped: boolean = false;
  let i: number = 0;
  while (i < text.length) {
    const code: number = text.charCodeAt(i);
    let cp: number = code;
    let size: number = 1;
    if (code >= 0xd800 && code <= 0xdbff && i + 1 < text.length) {
      const low: number = text.charCodeAt(i + 1);
      if (low >= 0xdc00 && low <= 0xdfff) {
        cp = (code - 0xd800) * 0x400 + (low - 0xdc00) + 0x10000;
        size = 2;
      }
    }
    const ch: string = size === 1 ? text.charAt(i) : text.substring(i, i + 2);
    i += size;
    if (normaliseWhite) {
      if (isJsoupWhitespace(cp)) {
        if (trimLeading && !reachedNonWhite) {
          continue;
        }
        if (lastWasWhite) {
          continue;
        }
        if (trimTrailing) {
          skipped = true;
          continue;
        }
        out += ' ';
        lastWasWhite = true;
        continue;
      }
      lastWasWhite = false;
      reachedNonWhite = true;
      if (skipped) {
        out += ' ';
        skipped = false;
      }
    }
    if (ch === '&') {
      out += '&amp;';
    } else if (ch === '\u00a0') {
      out += '&nbsp;';
    } else if (ch === '<') {
      out += inAttribute ? '<' : '&lt;';
    } else if (ch === '>') {
      out += inAttribute ? '>' : '&gt;';
    } else if (ch === '"') {
      out += inAttribute ? '&quot;' : '"';
    } else if (ch === '\t' || ch === '\n' || ch === '\r') {
      out += ch;
    } else if (cp < 0x20) {
      out += '&#x' + cp.toString(16) + ';';
    } else {
      out += ch;
    }
  }
  return out;
}

// ---------------------------------------------------------------------------
// 词法
// ---------------------------------------------------------------------------

export class Attr {
  readonly name: string;
  readonly value: string | null;

  constructor(name: string, value: string | null) {
    this.name = name;
    this.value = value;
  }
}

export class Token {
  kind: string = '';
  name: string = '';
  raw: string = '';
  data: boolean = false;
  selfClose: boolean = false;
  attrs: Attr[] = [];
}

function textToken(raw: string, data: boolean): Token {
  const token: Token = new Token();
  token.kind = KIND_TEXT;
  token.raw = raw;
  token.data = data;
  return token;
}

function startToken(name: string, attrs: Attr[], selfClose: boolean): Token {
  const token: Token = new Token();
  token.kind = KIND_START;
  token.name = name;
  token.attrs = attrs;
  token.selfClose = selfClose;
  return token;
}

function endToken(name: string): Token {
  const token: Token = new Token();
  token.kind = KIND_END;
  token.name = name;
  return token;
}

function simpleToken(kind: string): Token {
  const token: Token = new Token();
  token.kind = kind;
  return token;
}

function commentToken(data: string): Token {
  const token: Token = new Token();
  token.kind = KIND_COMMENT;
  token.raw = data;
  return token;
}

function cdataToken(data: string): Token {
  const token: Token = new Token();
  token.kind = KIND_CDATA;
  token.raw = data;
  return token;
}

function isLetter(ch: string): boolean {
  return (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z');
}

function skipWhitespace(html: string, start: number): number {
  let i: number = start;
  while (i < html.length && isJsoupWhitespace(html.charCodeAt(i))) {
    i++;
  }
  return i;
}

class TagNameResult {
  name: string = '';
  next: number = 0;
}

function readTagName(html: string, start: number): TagNameResult {
  let i: number = start;
  while (i < html.length) {
    const ch: string = html.charAt(i);
    if (isJsoupWhitespace(html.charCodeAt(i)) || ch === '>' || ch === '/') {
      break;
    }
    i++;
  }
  const result: TagNameResult = new TagNameResult();
  result.name = html.substring(start, i).toLowerCase();
  result.next = i;
  return result;
}

class AttributesResult {
  attrs: Attr[] = [];
  selfClose: boolean = false;
  next: number = 0;
}

function readAttributes(html: string, start: number): AttributesResult {
  const attrs: Attr[] = [];
  let selfClose: boolean = false;
  let i: number = start;
  while (i < html.length) {
    i = skipWhitespace(html, i);
    if (i >= html.length) {
      break;
    }
    const ch: string = html.charAt(i);
    if (ch === '>') {
      i++;
      break;
    }
    if (ch === '/') {
      if (html.charAt(i + 1) === '>') {
        selfClose = true;
        i += 2;
        break;
      }
      i++;
      continue;
    }
    const nameStart: number = i;
    while (i < html.length) {
      const c: string = html.charAt(i);
      if (isJsoupWhitespace(html.charCodeAt(i)) || c === '=' || c === '>' || c === '/') {
        break;
      }
      i++;
    }
    const name: string = html.substring(nameStart, i).toLowerCase();
    i = skipWhitespace(html, i);
    let value: string | null = null;
    if (html.charAt(i) === '=') {
      i++;
      i = skipWhitespace(html, i);
      const quote: string = html.charAt(i);
      if (quote === '"' || quote === "'") {
        const end: number = html.indexOf(quote, i + 1);
        if (end < 0) {
          value = html.substring(i + 1);
          i = html.length;
        } else {
          value = html.substring(i + 1, end);
          i = end + 1;
        }
      } else {
        const valueStart: number = i;
        while (i < html.length) {
          const c: string = html.charAt(i);
          if (isJsoupWhitespace(html.charCodeAt(i)) || c === '>') {
            break;
          }
          i++;
        }
        value = html.substring(valueStart, i);
      }
    }
    if (name.length > 0) {
      attrs.push(new Attr(name, value));
    }
  }
  const result: AttributesResult = new AttributesResult();
  result.attrs = attrs;
  result.selfClose = selfClose;
  result.next = i;
  return result;
}

function findCaseInsensitive(html: string, needle: string, from: number): number {
  return html.toLowerCase().indexOf(needle, from);
}

function isRawTextTag(name: string): boolean {
  return name === 'script' || name === 'style';
}

function isRcdataTag(name: string): boolean {
  return name === 'title' || name === 'textarea';
}

function isRawBodyTag(name: string): boolean {
  return name === 'iframe' || name === 'noembed' || name === 'noframes' || name === 'xmp';
}

function tokenize(html: string): Token[] {
  const tokens: Token[] = [];
  const len: number = html.length;
  let i: number = 0;
  while (i < len) {
    const lt: number = html.indexOf('<', i);
    if (lt < 0) {
      tokens.push(textToken(html.substring(i), false));
      break;
    }
    if (lt > i) {
      tokens.push(textToken(html.substring(i, lt), false));
    }
    i = lt;
    if (html.startsWith('<!--', i)) {
      const end: number = html.indexOf('-->', i + 4);
      tokens.push(commentToken(end < 0 ? html.substring(i + 4) : html.substring(i + 4, end)));
      i = end < 0 ? len : end + 3;
      continue;
    }
    if (html.startsWith('<![CDATA[', i)) {
      const end: number = html.indexOf(']]>', i + 9);
      tokens.push(cdataToken(end < 0 ? html.substring(i + 9) : html.substring(i + 9, end)));
      i = end < 0 ? len : end + 3;
      continue;
    }
    if (html.substring(i, i + 9).toLowerCase() === '<!doctype') {
      const end: number = html.indexOf('>', i);
      tokens.push(simpleToken(KIND_DOCTYPE));
      i = end < 0 ? len : end + 1;
      continue;
    }
    if (html.startsWith('<!', i)) {
      const end: number = html.indexOf('>', i);
      tokens.push(commentToken(end < 0 ? html.substring(i + 2) : html.substring(i + 2, end)));
      i = end < 0 ? len : end + 1;
      continue;
    }
    if (html.startsWith('<?', i)) {
      const end: number = html.indexOf('>', i);
      tokens.push(simpleToken(KIND_XMLDECL));
      i = end < 0 ? len : end + 1;
      continue;
    }
    if (html.startsWith('</', i)) {
      const parsed: TagNameResult = readTagName(html, i + 2);
      const end: number = html.indexOf('>', parsed.next);
      if (parsed.name.length > 0) {
        tokens.push(endToken(parsed.name));
      }
      i = end < 0 ? len : end + 1;
      continue;
    }
    if (isLetter(html.charAt(i + 1))) {
      const parsed: TagNameResult = readTagName(html, i + 1);
      const attrResult: AttributesResult = readAttributes(html, parsed.next);
      tokens.push(startToken(parsed.name, attrResult.attrs, attrResult.selfClose));
      i = attrResult.next;
      if (isRawTextTag(parsed.name) || isRcdataTag(parsed.name) || isRawBodyTag(parsed.name)) {
        const closeAt: number = findCaseInsensitive(html, '</' + parsed.name, i);
        const stop: number = closeAt < 0 ? len : closeAt;
        if (stop > i) {
          tokens.push(textToken(html.substring(i, stop), isRawTextTag(parsed.name)));
        }
        i = stop;
        continue;
      }
      if (parsed.name === 'plaintext') {
        if (i < len) {
          tokens.push(textToken(html.substring(i), false));
        }
        i = len;
        continue;
      }
      continue;
    }
    tokens.push(textToken('<', false));
    i = lt + 1;
  }
  return tokens;
}

// ---------------------------------------------------------------------------
// body 提取
// ---------------------------------------------------------------------------

export class BodyResult {
  attrs: Attr[] = [];
  content: Token[] = [];
}

const HEAD_ONLY_TAGS: Set<string> = toSet('base link meta title style script noscript template');

function headPrefixTokens(tokens: Token[], bodyIndex: number): Token[] {
  const prefix: Token[] = [];
  let inHead: boolean = false;
  let headSeen: boolean = false;
  let headOnlyDepth: number = 0;
  for (let i = 0; i < bodyIndex; i++) {
    const token: Token = tokens[i];
    if (token.kind === KIND_DOCTYPE || token.kind === KIND_XMLDECL || token.kind === KIND_CDATA) {
      continue;
    }
    if (token.kind === KIND_START) {
      if (token.name === 'html') {
        continue;
      }
      if (headOnlyDepth > 0) {
        headOnlyDepth++;
        continue;
      }
      if (token.name === 'head') {
        inHead = true;
        headSeen = true;
        continue;
      }
      if (inHead && HEAD_ONLY_TAGS.has(token.name)) {
        headOnlyDepth = 1;
        continue;
      }
      inHead = false;
      headSeen = true;
      prefix.push(token);
      continue;
    }
    if (token.kind === KIND_END) {
      if (token.name === 'html') {
        continue;
      }
      if (headOnlyDepth > 0) {
        headOnlyDepth--;
        continue;
      }
      if (token.name === 'head') {
        inHead = false;
        continue;
      }
      prefix.push(token);
      continue;
    }
    if (token.kind === KIND_TEXT) {
      if (headOnlyDepth > 0) {
        continue;
      }
      if (!headSeen && isAllJsoupWhitespace(token.raw)) {
        continue;
      }
      if (inHead && isAllJsoupWhitespace(token.raw)) {
        continue;
      }
      if (!inHead) {
        headSeen = true;
      }
      prefix.push(token);
      continue;
    }
  }
  return prefix;
}

function findBodyIndex(tokens: Token[]): number {
  for (let i = 0; i < tokens.length; i++) {
    if (tokens[i].kind === KIND_START && tokens[i].name === 'body') {
      return i;
    }
  }
  return -1;
}

function extractBody(tokens: Token[]): BodyResult {
  const bodyIndex: number = findBodyIndex(tokens);
  const result: BodyResult = new BodyResult();
  if (bodyIndex >= 0) {
    result.attrs = tokens[bodyIndex].attrs;
    result.content = headPrefixTokens(tokens, bodyIndex);
    let bodyClosed: boolean = false;
    for (let i = bodyIndex + 1; i < tokens.length; i++) {
      const token: Token = tokens[i];
      if (token.kind === KIND_END && token.name === 'body') {
        bodyClosed = true;
        continue;
      }
      // "after body" 的注释挂在 html 节点上，不进 body
      if (token.kind === KIND_COMMENT && bodyClosed) {
        continue;
      }
      result.content.push(token);
    }
    return result;
  }
  let inHead: boolean = false;
  for (let i = 0; i < tokens.length; i++) {
    const token: Token = tokens[i];
    if (token.kind === KIND_DOCTYPE || token.kind === KIND_XMLDECL) {
      continue;
    }
    if (token.kind === KIND_START) {
      if (token.name === 'html' || token.name === 'body') {
        continue;
      }
      if (token.name === 'head') {
        inHead = true;
        continue;
      }
      if (inHead && HEAD_ONLY_TAGS.has(token.name)) {
        continue;
      }
      inHead = false;
      result.content.push(token);
      continue;
    }
    if (token.kind === KIND_END) {
      if (token.name === 'html' || token.name === 'body') {
        continue;
      }
      if (token.name === 'head') {
        inHead = false;
        continue;
      }
      result.content.push(token);
      continue;
    }
    if (token.kind === KIND_TEXT) {
      if (inHead) {
        if (isAllJsoupWhitespace(token.raw)) {
          continue;
        }
        inHead = false;
        result.content.push(token);
        continue;
      }
      result.content.push(token);
      continue;
    }
    if (!inHead) {
      result.content.push(token);
    }
  }
  return result;
}

// ---------------------------------------------------------------------------
// 序列化
// ---------------------------------------------------------------------------

class Frame {
  info: TagInfo;
  ns: string;
  depth: number;
  childCount: number = 0;
  prevKind: string = PREV_NONE;
  prevIsBlockElement: boolean = false;
  parent: Frame | null;
  dropLeadingNewline: boolean = false;

  constructor(info: TagInfo, ns: string, depth: number, parent: Frame | null) {
    this.info = info;
    this.ns = ns;
    this.depth = depth;
    this.parent = parent;
  }
}

function preserveWhitespaceAt(frame: Frame): boolean {
  let current: Frame | null = frame;
  for (let depth = 0; depth < 6 && current !== null; depth++) {
    if (current.info.preserveWhitespace) {
      return true;
    }
    current = current.parent;
  }
  return false;
}

function isEffectivelyFirst(frame: Frame): boolean {
  return frame.childCount === 0 || (frame.childCount === 1 && frame.prevKind === PREV_BLANKTEXT);
}

function shouldIndentElement(info: TagInfo, parent: Frame, effectivelyFirst: boolean): boolean {
  const isFormatAsBlock: boolean = info.isBlock || parent.info.formatAsBlock;
  const isInlineable: boolean = !info.isBlock && parent.info.isBlock && !effectivelyFirst && info.name !== 'br';
  return isFormatAsBlock && !isInlineable && !preserveWhitespaceAt(parent);
}

class Serializer {
  private out: string = '';
  private stack: Frame[] = [];
  private bodyFrame: Frame;

  constructor(bodyAttrs: Attr[]) {
    this.bodyFrame = new Frame(new TagInfo('body', true, true, false, false), NS_HTML, 0, null);
    this.stack.push(this.bodyFrame);
    this.out += '<body';
    this.emitAttributes(bodyAttrs);
    this.out += '>';
  }

  private top(): Frame {
    return this.stack[this.stack.length - 1];
  }

  private indent(depth: number): void {
    this.out += '\n';
    for (let i = 0; i < depth; i++) {
      this.out += ' ';
    }
  }

  private emitAttributes(attrs: Attr[]): void {
    const seen: Set<string> = new Set<string>();
    for (let i = 0; i < attrs.length; i++) {
      const attr: Attr = attrs[i];
      if (seen.has(attr.name)) {
        continue;
      }
      seen.add(attr.name);
      this.out += ' ' + attr.name;
      if (attr.value === null) {
        continue;
      }
      const decoded: string = decodeEntities(attr.value, true);
      // jsoup 1.16.2 Attribute.shouldCollapseAttribute：只有 boolean 白名单属性才折叠
      // 「空值 / 值等于键名」；普通属性（含 data-*）保留 =""（属性名按 Normalizer.lowerCase 比较）。
      const lowerName: string = attr.name.toLowerCase();
      const collapse: boolean = (decoded.length === 0 || decoded.toLowerCase() === lowerName) &&
        BOOLEAN_ATTRIBUTES.has(lowerName);
      if (collapse) {
        continue;
      }
      this.out += '="' + escapeEntities(decoded, true, false, false, false) + '"';
    }
  }

  private closeFrame(frame: Frame): void {
    const parent: Frame | null = frame.parent;
    if (parent === null) {
      return;
    }
    if (frame.childCount > 0 && frame.info.formatAsBlock && !preserveWhitespaceAt(parent)) {
      this.indent(frame.depth);
    }
    this.out += '</' + frame.info.name + '>';
    parent.childCount++;
    parent.prevKind = frame.info.name === 'br' ? PREV_BR : PREV_ELEMENT;
    parent.prevIsBlockElement = frame.info.isBlock;
  }

  private nextIsLastChild(next: Token | null, stack: Frame[]): boolean {
    if (next === null) {
      return true;
    }
    if (next.kind !== KIND_END) {
      return false;
    }
    for (let i = 0; i < stack.length; i++) {
      if (stack[i].info.name === next.name) {
        return true;
      }
    }
    return false;
  }

  private emitText(parent: Frame, token: Token, next: Token | null): void {
    let raw: string = token.raw;
    if (parent.dropLeadingNewline) {
      parent.dropLeadingNewline = false;
      // jsoup 只吞掉紧跟 <pre>/<textarea>/<listing> 的单个 '\n'；"\r\n" 原样保留
      if (raw.startsWith('\n')) {
        raw = raw.substring(1);
      }
    }
    const normaliseWhite: boolean = !preserveWhitespaceAt(parent);
    const trimLikeBlock: boolean = parent.info.isBlock || parent.info.formatAsBlock;
    const siblingIndex: number = parent.childCount;
    const trimLeading: boolean = trimLikeBlock && siblingIndex === 0;
    const trimTrailing: boolean = trimLikeBlock && this.nextIsLastChild(next, this.stack);
    const decoded: string = decodeEntities(raw);
    const isBlank: boolean = isAllJsoupWhitespace(decoded);

    if (normaliseWhite) {
      let couldSkip: boolean = false;
      if (next !== null && next.kind === KIND_START) {
        const nextInfo: TagInfo = resolveTagInfo(next.name, parent.ns);
        const nextEffectivelyFirst: boolean = siblingIndex === 0 && isBlank;
        couldSkip = shouldIndentElement(nextInfo, parent, nextEffectivelyFirst);
      }
      if (!couldSkip && next !== null && next.kind === KIND_TEXT && isAllJsoupWhitespace(next.raw)) {
        couldSkip = true;
      }
      if (!couldSkip && siblingIndex > 0 && (parent.prevIsBlockElement || parent.prevKind === PREV_BR)) {
        couldSkip = true;
      }
      if (couldSkip && isBlank) {
        parent.childCount++;
        parent.prevKind = PREV_BLANKTEXT;
        parent.prevIsBlockElement = false;
        return;
      }
      if ((siblingIndex === 0 && parent.info.formatAsBlock && !isBlank) ||
        (siblingIndex > 0 && parent.prevKind === PREV_BR)) {
        this.indent(parent.depth + 1);
      }
    }

    this.out += token.data ? raw : escapeEntities(decoded, false, normaliseWhite, trimLeading, trimTrailing);
    parent.childCount++;
    parent.prevKind = isBlank ? PREV_BLANKTEXT : PREV_TEXT;
    parent.prevIsBlockElement = false;
  }

  private openElement(parent: Frame, token: Token): void {
    if (token.name === 'html' || token.name === 'head' || token.name === 'body') {
      return;
    }
    const info: TagInfo = resolveTagInfo(token.name, parent.ns);
    if (shouldIndentElement(info, parent, isEffectivelyFirst(parent))) {
      this.indent(parent.depth + 1);
    }
    const knownHtml: boolean = parent.ns === NS_HTML && KNOWN_TAGS.has(info.name);
    const voidElement: boolean = info.empty;
    const acknowledgedSelfClose: boolean = token.selfClose && !knownHtml;
    this.out += '<' + info.name;
    this.emitAttributes(token.attrs);
    if (!voidElement && acknowledgedSelfClose) {
      this.out += ' /';
    }
    this.out += '>';
    if (voidElement) {
      parent.childCount++;
      parent.prevKind = info.name === 'br' ? PREV_BR : PREV_ELEMENT;
      parent.prevIsBlockElement = info.isBlock;
      return;
    }
    if (acknowledgedSelfClose) {
      parent.childCount++;
      parent.prevKind = PREV_ELEMENT;
      parent.prevIsBlockElement = info.isBlock;
      return;
    }
    if (token.selfClose && knownHtml) {
      this.out += '</' + info.name + '>';
      parent.childCount++;
      parent.prevKind = PREV_ELEMENT;
      parent.prevIsBlockElement = info.isBlock;
      return;
    }
    let childNs: string = parent.ns;
    if (parent.ns === NS_SVG && (info.name === 'foreignobject' || info.name === 'desc')) {
      childNs = NS_HTML;
    } else if (info.name === 'svg') {
      childNs = NS_SVG;
    } else if (info.name === 'math') {
      childNs = NS_MATHML;
    }
    const frame: Frame = new Frame(info, childNs, parent.depth + 1, parent);
    frame.dropLeadingNewline = info.name === 'pre' || info.name === 'textarea' || info.name === 'listing';
    this.stack.push(frame);
  }

  private closeElement(name: string): void {
    if (name === 'html' || name === 'head' || name === 'body') {
      return;
    }
    let match: number = -1;
    for (let s = this.stack.length - 1; s >= 1; s--) {
      if (this.stack[s].info.name === name) {
        match = s;
        break;
      }
    }
    if (match < 0) {
      return;
    }
    while (this.stack.length - 1 >= match) {
      const frame: Frame = this.stack[this.stack.length - 1];
      this.stack.pop();
      this.closeFrame(frame);
    }
  }

  run(content: Token[]): string {
    for (let index = 0; index < content.length; index++) {
      const token: Token = content[index];
      const parent: Frame = this.top();
      const next: Token | null = index + 1 < content.length ? content[index + 1] : null;
      if (token.kind === KIND_TEXT) {
        this.emitText(parent, token, next);
        continue;
      }
      if (token.kind === KIND_COMMENT) {
        if (isEffectivelyFirst(parent) && parent.info.formatAsBlock) {
          this.indent(parent.depth + 1);
        }
        this.out += '<!--' + token.raw + '-->';
        parent.childCount++;
        parent.prevKind = PREV_COMMENT;
        parent.prevIsBlockElement = false;
        continue;
      }
      if (token.kind === KIND_CDATA) {
        this.out += '<![CDATA[' + token.raw + ']]>';
        parent.childCount++;
        parent.prevKind = PREV_CDATA;
        parent.prevIsBlockElement = false;
        continue;
      }
      if (token.kind === KIND_START) {
        this.openElement(parent, token);
        continue;
      }
      if (token.kind === KIND_END) {
        this.closeElement(token.name);
        continue;
      }
    }
    while (this.stack.length > 1) {
      const frame: Frame = this.stack[this.stack.length - 1];
      this.stack.pop();
      this.closeFrame(frame);
    }
    if (this.bodyFrame.childCount > 0) {
      this.indent(0);
    }
    this.out += '</body>';
    return this.out;
  }
}

/** 输入 xhtml/html 片段，输出与 jsoup body().outerHtml() 等价的块级换行结构（标签保留）。 */
export function prettyPrintBlockNewlines(html: string): string {
  const tokens: Token[] = tokenize(html);
  const body: BodyResult = extractBody(tokens);
  const serializer: Serializer = new Serializer(body.attrs);
  return serializer.run(body.content);
}