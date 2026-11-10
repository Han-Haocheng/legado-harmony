// 复现 jsoup 1.16.2 Element.prettyPrint()（默认 outputSettings：prettyPrint=true,
// indentAmount=1, outline=false, syntax=html, escapeMode=base, charset=UTF-8）的
// **换行 / 空白结构**；不建 DOM、不做 HTML 规范树修复。
//
// 目标链路（上游 EpubFile.getBody + LocalBookSemanticHtml.plainText）：
//   xhtml -> Jsoup.parse(xhtml).body().outerHtml()   <- 本文件复现这一步的空白结构
//         -> HtmlFormatter.formatKeepImg -> unescapeHtml4  <- 标签剥离由 formatter 负责
//
// 逐条对应 jsoup 源码（tools/jsoup-src）：
//   Element.outerHtmlHead / outerHtmlTail / shouldIndent / isFormatAsBlock / isInlineable
//   Node.indent / Node.isEffectivelyFirst
//   TextNode.outerHtmlHead（trimLeading / trimTrailing / couldSkip）
//   Comment.outerHtmlHead / CDataNode / DataNode
//   Attributes.html + Attribute.htmlNoValidate（属性重写、布尔属性折叠）
//   Entities.escape / StringUtil.isWhitespace / Entities.unescape
//   Tag 的 block / inline / empty / formatAsInline / preserveWhitespace 五张表
//
// 明确不复现（属于树修复，且与正文换行无关；见 README「已知差异」）：
//   * 隐式闭合 p/li/td/tr、tbody 插入、foster parenting、</p> 造空 p、</br> 造 br
//   * head/body 完整插入模式状态机（只做 body 提取 + head 文本上提）
//   * 外来内容（svg/math）的属性/标签名大小写保留（adjustSvgAttributes）

import { JSOUP_BASE_ENTITY_NAMES, JSOUP_ENTITIES } from "./JsoupEntities.ts";

const ENTITIES: Map<string, string> = new Map<string, string>(Object.entries(JSOUP_ENTITIES));
/** Entities.isBaseNamedEntity：这些 HTML4 名字允许缺分号 */
const BASE_ENTITY_NAMES: Set<string> = new Set<string>(JSOUP_BASE_ENTITY_NAMES.split(" "));

// ---------------------------------------------------------------------------
// Tag 元数据（jsoup 1.16.2 Tag.java）
// ---------------------------------------------------------------------------

const BLOCK_TAGS = new Set<string>(("html head body frameset script noscript style meta link title frame " +
  "noframes section nav aside hgroup header footer p h1 h2 h3 h4 h5 h6 ul ol pre div blockquote hr address " +
  "figure figcaption form fieldset ins del dl dt dd li table caption thead tfoot tbody colgroup col tr th td " +
  "video audio canvas details menu plaintext template article main svg math center dir applet marquee listing").split(" "));

const INLINE_TAGS = new Set<string>(("object base font tt i b u big small em strong dfn code samp kbd var cite " +
  "abbr time acronym mark ruby rt rp rtc a img br wbr map q sub sup bdo iframe embed span input select textarea " +
  "label button optgroup option legend datalist keygen output progress meter area param source track summary " +
  "command device basefont bgsound menuitem data bdi s strike nobr rb text mi mo msup mn mtext").split(" "));

const EMPTY_TAGS = new Set<string>(("meta link base frame img br wbr embed hr input keygen col command device " +
  "area basefont bgsound menuitem param source track").split(" "));

const FORMAT_AS_INLINE_TAGS = new Set<string>(("title a p h1 h2 h3 h4 h5 h6 pre address li th td script style " +
  "ins del s").split(" "));

const PRESERVE_WS_TAGS = new Set<string>("pre plaintext title textarea".split(" "));

/** 与 jsoup Tags 注册表等价：出现在任意一张表里的名字即 known */
const KNOWN_TAGS = new Set<string>();
for (const set of [BLOCK_TAGS, INLINE_TAGS, EMPTY_TAGS, FORMAT_AS_INLINE_TAGS, PRESERVE_WS_TAGS]) {
  for (const name of set) KNOWN_TAGS.add(name);
}

/** jsoup namespaces 映射：非 html 命名空间里仍复用静态 Tag 的名字 */
const SVG_TAGS = new Set<string>("svg text".split(" "));
const MATHML_TAGS = new Set<string>("math mi mo msup mn mtext".split(" "));

const BOOLEAN_ATTRIBUTES = new Set<string>(("allowfullscreen async autofocus checked compact declare default " +
  "defer disabled formnovalidate hidden inert ismap itemscope multiple muted nohref noresize noshade novalidate " +
  "nowrap open readonly required reversed seamless selected sortable truespeed typemustmatch").split(" "));

type Ns = "html" | "svg" | "mathml";

interface TagInfo {
  readonly name: string;
  readonly isBlock: boolean;
  readonly formatAsBlock: boolean;
  readonly empty: boolean;
  readonly preserveWhitespace: boolean;
}

function htmlTagInfo(name: string): TagInfo {
  if (!KNOWN_TAGS.has(name)) {
    // Tag.valueOf 未命中 -> new Tag(...) 后 isBlock=false，formatAsBlock 保持默认 true
    return { name, isBlock: false, formatAsBlock: true, empty: false, preserveWhitespace: false };
  }
  let isBlock = BLOCK_TAGS.has(name);
  let formatAsBlock = isBlock;
  if (INLINE_TAGS.has(name)) { isBlock = false; formatAsBlock = false; }
  if (FORMAT_AS_INLINE_TAGS.has(name)) formatAsBlock = false;
  return {
    name, isBlock, formatAsBlock,
    empty: EMPTY_TAGS.has(name),
    preserveWhitespace: PRESERVE_WS_TAGS.has(name)
  };
}

/** 非 html 命名空间：只有 svg/math 映射表里的名字复用静态 Tag，其余按“未知标签” */
function foreignTagInfo(name: string, ns: Ns): TagInfo {
  if (ns === "svg" && SVG_TAGS.has(name)) return htmlTagInfo(name);
  if (ns === "mathml" && MATHML_TAGS.has(name)) return htmlTagInfo(name);
  return { name, isBlock: false, formatAsBlock: true, empty: false, preserveWhitespace: false };
}

function resolveTagInfo(name: string, ns: Ns): TagInfo {
  return ns === "html" ? htmlTagInfo(name) : foreignTagInfo(name, ns);
}

// ---------------------------------------------------------------------------
// 实体：解码（Tokeniser 字符引用）+ 重编码（Entities.escape）
// ---------------------------------------------------------------------------

function isJsoupWhitespace(cp: number): boolean {
  return cp === 0x20 || cp === 0x09 || cp === 0x0a || cp === 0x0c || cp === 0x0d;
}

function isAllJsoupWhitespace(text: string): boolean {
  for (const ch of text) {
    if (!isJsoupWhitespace(ch.codePointAt(0) as number)) return false;
  }
  return true;
}

/** Tokeniser.notCharRefCharsSorted：紧跟 '&' 时不能起头字符引用 */
const NOT_CHAR_REF: Set<string> = new Set<string>(["\t", "\n", "\r", "\f", " ", "<", "&"]);

/** Tokeniser.win1252Extensions：0x80-0x9F 的数值引用按 Windows-1252 解释 */
const WIN1252: number[] = [
  0x20ac, 0x0081, 0x201a, 0x0192, 0x201e, 0x2026, 0x2020, 0x2021,
  0x02c6, 0x2030, 0x0160, 0x2039, 0x0152, 0x008d, 0x017d, 0x008f,
  0x0090, 0x2018, 0x2019, 0x201c, 0x201d, 0x2022, 0x2013, 0x2014,
  0x02dc, 0x2122, 0x0161, 0x203a, 0x0153, 0x009d, 0x017e, 0x0178
];

/**
 * 与 jsoup Tokeniser.consumeCharacterReference 一致：
 * 数字引用（&#nnn / &#xhh）可缺分号；命名引用要求「base 名（HTML4）」或「full 名 + 分号」，
 * 不做前缀回退；属性值里如果后面紧跟字母/数字/=/-/_ 则不解码。
 */
export function decodeEntities(raw: string, inAttribute = false): string {
  if (raw.indexOf("&") < 0) return raw;
  let out = "";
  let i = 0;
  while (i < raw.length) {
    const amp = raw.indexOf("&", i);
    if (amp < 0) { out += raw.slice(i); break; }
    out += raw.slice(i, amp);
    const after = raw[amp + 1];
    if (after === undefined || NOT_CHAR_REF.has(after)) { out += "&"; i = amp + 1; continue; }
    if (after === "#") {
      let j = amp + 2;
      let hex = false;
      if (raw[j] === "x" || raw[j] === "X") { hex = true; j++; }
      const digitsStart = j;
      while (j < raw.length && (hex ? /[0-9a-fA-F]/.test(raw[j]) : /[0-9]/.test(raw[j]))) j++;
      if (j === digitsStart) { out += "&"; i = amp + 1; continue; }
      let cp = parseInt(raw.slice(digitsStart, j), hex ? 16 : 10);
      if (raw[j] === ";") j++;
      if (!isFinite(cp) || cp > 0x10ffff || (cp >= 0xd800 && cp <= 0xdfff)) cp = 0xfffd;
      else if (cp >= 0x80 && cp <= 0x9f) cp = WIN1252[cp - 0x80];
      out += String.fromCodePoint(cp);
      i = j;
      continue;
    }
    let j = amp + 1;
    while (j < raw.length && /[a-zA-Z]/.test(raw[j])) j++;
    while (j < raw.length && /[0-9]/.test(raw[j])) j++;
    const name = raw.slice(amp + 1, j);
    const looksLegit = raw[j] === ";";
    const value = ENTITIES.get(name);
    const found = BASE_ENTITY_NAMES.has(name) || (value !== undefined && looksLegit);
    if (name.length === 0 || !found || value === undefined) { out += "&"; i = amp + 1; continue; }
    if (inAttribute) {
      const nextCh = raw[j];
      if (nextCh !== undefined &&
        (/[a-zA-Z0-9]/.test(nextCh) || nextCh === "=" || nextCh === "-" || nextCh === "_")) {
        out += "&"; i = amp + 1; continue;
      }
    }
    out += value;
    i = looksLegit ? j + 1 : j;
  }
  return out;
}

/** Entities.escape（EscapeMode.base / UTF-8 / html syntax） */
export function escapeEntities(
  text: string, inAttribute: boolean, normaliseWhite: boolean, trimLeading: boolean, trimTrailing: boolean
): string {
  let out = "";
  let lastWasWhite = false;
  let reachedNonWhite = false;
  let skipped = false;
  for (const ch of text) {
    const cp = ch.codePointAt(0) as number;
    if (normaliseWhite) {
      if (isJsoupWhitespace(cp)) {
        if (trimLeading && !reachedNonWhite) continue;
        if (lastWasWhite) continue;
        if (trimTrailing) { skipped = true; continue; }
        out += " ";
        lastWasWhite = true;
        continue;
      }
      lastWasWhite = false;
      reachedNonWhite = true;
      if (skipped) { out += " "; skipped = false; }
    }
    switch (ch) {
      case "&": out += "&amp;"; break;
      case "\u00a0": out += "&nbsp;"; break;
      case "<": out += inAttribute ? "<" : "&lt;"; break;
      case ">": out += inAttribute ? ">" : "&gt;"; break;
      case '"': out += inAttribute ? "&quot;" : '"'; break;
      case "\t": case "\n": case "\r": out += ch; break;
      default:
        if (cp < 0x20) out += "&#x" + cp.toString(16) + ";";
        else out += ch;
    }
  }
  return out;
}

// ---------------------------------------------------------------------------
// 词法：token 数组（不做树）
// ---------------------------------------------------------------------------

interface Attr { name: string; value: string | null; }

type Token =
  | { t: "text"; raw: string; data: boolean }
  | { t: "start"; name: string; attrs: Attr[]; selfClose: boolean }
  | { t: "end"; name: string }
  | { t: "comment"; data: string }
  | { t: "cdata"; data: string }
  | { t: "doctype" }
  | { t: "xmldecl" };

const RAWTEXT_TAGS = new Set<string>("script style".split(" "));
const RCDATA_TAGS = new Set<string>("title textarea".split(" "));
const RAW_BODY_TAGS = new Set<string>("iframe noembed noframes xmp".split(" "));

function isLetter(ch: string): boolean {
  return (ch >= "a" && ch <= "z") || (ch >= "A" && ch <= "Z");
}

function skipWhitespace(html: string, i: number): number {
  while (i < html.length && isJsoupWhitespace(html.charCodeAt(i))) i++;
  return i;
}

function readTagName(html: string, i: number): { name: string; next: number } {
  const start = i;
  while (i < html.length) {
    const ch = html[i];
    if (isJsoupWhitespace(html.charCodeAt(i)) || ch === ">" || ch === "/") break;
    i++;
  }
  return { name: html.slice(start, i).toLowerCase(), next: i };
}

function readAttributes(html: string, i: number): { attrs: Attr[]; selfClose: boolean; next: number } {
  const attrs: Attr[] = [];
  let selfClose = false;
  while (i < html.length) {
    i = skipWhitespace(html, i);
    if (i >= html.length) break;
    const ch = html[i];
    if (ch === ">") { i++; break; }
    if (ch === "/") {
      if (html[i + 1] === ">") { selfClose = true; i += 2; break; }
      i++;
      continue;
    }
    const nameStart = i;
    while (i < html.length) {
      const c = html[i];
      if (isJsoupWhitespace(html.charCodeAt(i)) || c === "=" || c === ">" || c === "/") break;
      i++;
    }
    const name = html.slice(nameStart, i).toLowerCase();
    i = skipWhitespace(html, i);
    let value: string | null = null;
    if (html[i] === "=") {
      i++;
      i = skipWhitespace(html, i);
      const quote = html[i];
      if (quote === '"' || quote === "'") {
        const end = html.indexOf(quote, i + 1);
        if (end < 0) { value = html.slice(i + 1); i = html.length; }
        else { value = html.slice(i + 1, end); i = end + 1; }
      } else {
        const valueStart = i;
        while (i < html.length) {
          const c = html[i];
          if (isJsoupWhitespace(html.charCodeAt(i)) || c === ">") break;
          i++;
        }
        value = html.slice(valueStart, i);
      }
    }
    if (name.length > 0) attrs.push({ name, value });
  }
  return { attrs, selfClose, next: i };
}

function findCaseInsensitive(html: string, needle: string, from: number): number {
  return html.toLowerCase().indexOf(needle, from);
}

function tokenize(html: string): Token[] {
  const tokens: Token[] = [];
  const len = html.length;
  let i = 0;
  while (i < len) {
    const lt = html.indexOf("<", i);
    if (lt < 0) { tokens.push({ t: "text", raw: html.slice(i), data: false }); break; }
    if (lt > i) tokens.push({ t: "text", raw: html.slice(i, lt), data: false });
    i = lt;
    if (html.startsWith("<!--", i)) {
      const end = html.indexOf("-->", i + 4);
      tokens.push({ t: "comment", data: end < 0 ? html.slice(i + 4) : html.slice(i + 4, end) });
      i = end < 0 ? len : end + 3;
      continue;
    }
    if (html.startsWith("<![CDATA[", i)) {
      const end = html.indexOf("]]>", i + 9);
      tokens.push({ t: "cdata", data: end < 0 ? html.slice(i + 9) : html.slice(i + 9, end) });
      i = end < 0 ? len : end + 3;
      continue;
    }
    if (/^<!doctype/i.test(html.slice(i, i + 9))) {
      const end = html.indexOf(">", i);
      tokens.push({ t: "doctype" });
      i = end < 0 ? len : end + 1;
      continue;
    }
    if (html.startsWith("<!", i)) {
      const end = html.indexOf(">", i);
      tokens.push({ t: "comment", data: end < 0 ? html.slice(i + 2) : html.slice(i + 2, end) });
      i = end < 0 ? len : end + 1;
      continue;
    }
    if (html.startsWith("<?", i)) {
      const end = html.indexOf(">", i);
      tokens.push({ t: "xmldecl" });
      i = end < 0 ? len : end + 1;
      continue;
    }
    if (html.startsWith("</", i)) {
      const parsed = readTagName(html, i + 2);
      const end = html.indexOf(">", parsed.next);
      if (parsed.name.length > 0) tokens.push({ t: "end", name: parsed.name });
      i = end < 0 ? len : end + 1;
      continue;
    }
    if (isLetter(html[i + 1] ?? "")) {
      const parsed = readTagName(html, i + 1);
      const attrResult = readAttributes(html, parsed.next);
      tokens.push({ t: "start", name: parsed.name, attrs: attrResult.attrs, selfClose: attrResult.selfClose });
      i = attrResult.next;
      if (RAWTEXT_TAGS.has(parsed.name) || RCDATA_TAGS.has(parsed.name) || RAW_BODY_TAGS.has(parsed.name)) {
        const closeAt = findCaseInsensitive(html, "</" + parsed.name, i);
        const stop = closeAt < 0 ? len : closeAt;
        if (stop > i) tokens.push({ t: "text", raw: html.slice(i, stop), data: RAWTEXT_TAGS.has(parsed.name) });
        i = stop;
        continue;
      }
      if (parsed.name === "plaintext") {
        if (i < len) tokens.push({ t: "text", raw: html.slice(i), data: false });
        i = len;
        continue;
      }
      continue;
    }
    tokens.push({ t: "text", raw: "<", data: false });
    i = lt + 1;
  }
  return tokens;
}

// ---------------------------------------------------------------------------
// body 提取：<body> 之后到 </body>；无 body 标签时跳过 html/head 外壳
// ---------------------------------------------------------------------------

interface BodyResult { attrs: Attr[]; content: Token[]; }

const HEAD_ONLY_TAGS = new Set<string>("base link meta title style script noscript template".split(" "));

/** head 内的非空白文本会被 jsoup 上提到 body 开头（"in head" 插入模式遇到非空白字符即弹栈） */
function headPrefixTokens(tokens: Token[], bodyIndex: number): Token[] {
  const prefix: Token[] = [];
  let inHead = false;
  let headSeen = false;
  let headOnlyDepth = 0;
  for (let i = 0; i < bodyIndex; i++) {
    const token = tokens[i];
    if (token.t === "doctype" || token.t === "xmldecl" || token.t === "cdata") continue;
    if (token.t === "start") {
      if (token.name === "html") continue;
      if (headOnlyDepth > 0) { headOnlyDepth++; continue; }
      if (token.name === "head") { inHead = true; headSeen = true; continue; }
      if (inHead && HEAD_ONLY_TAGS.has(token.name)) { headOnlyDepth = 1; continue; }
      inHead = false;
      headSeen = true;
      prefix.push(token);
      continue;
    }
    if (token.t === "end") {
      if (token.name === "html") continue;
      if (headOnlyDepth > 0) { headOnlyDepth--; continue; }
      if (token.name === "head") { inHead = false; continue; }
      prefix.push(token);
      continue;
    }
    if (token.t === "text") {
      if (headOnlyDepth > 0) continue;
      // "before head" / "in head" 插入模式下空白字符被丢弃；非空白文本会弹栈进 body
      if (!headSeen && isAllJsoupWhitespace(token.raw)) continue;
      if (inHead && isAllJsoupWhitespace(token.raw)) continue;
      if (!inHead) headSeen = true;
      prefix.push(token);
      continue;
    }
    // 注释 / CDATA 在 body 之前属于 html/head 节点，不进 body
  }
  return prefix;
}

function extractBody(tokens: Token[]): BodyResult {
  const bodyIndex = tokens.findIndex((token) => token.t === "start" && token.name === "body");
  if (bodyIndex >= 0) {
    const bodyToken = tokens[bodyIndex] as { t: "start"; name: string; attrs: Attr[]; selfClose: boolean };
    const content: Token[] = headPrefixTokens(tokens, bodyIndex);
    let bodyClosed = false;
    for (let i = bodyIndex + 1; i < tokens.length; i++) {
      const token = tokens[i];
      if (token.t === "end" && token.name === "body") { bodyClosed = true; continue; }
      // "after body" 的注释挂在 html 节点上，不进 body
      if (token.t === "comment" && bodyClosed) continue;
      content.push(token);
    }
    return { attrs: bodyToken.attrs, content };
  }
  const content: Token[] = [];
  let inHead = false;
  for (const token of tokens) {
    if (token.t === "doctype" || token.t === "xmldecl") continue;
    if (token.t === "start") {
      if (token.name === "html" || token.name === "body") continue;
      if (token.name === "head") { inHead = true; continue; }
      if (inHead && HEAD_ONLY_TAGS.has(token.name)) continue;
      inHead = false;
      content.push(token);
      continue;
    }
    if (token.t === "end") {
      if (token.name === "html" || token.name === "body") continue;
      if (token.name === "head") { inHead = false; continue; }
      content.push(token);
      continue;
    }
    if (token.t === "text") {
      if (inHead) {
        if (isAllJsoupWhitespace(token.raw)) continue;
        inHead = false;
        content.push(token);
        continue;
      }
      content.push(token);
      continue;
    }
    if (!inHead) content.push(token);
  }
  return { attrs: [], content };
}

// ---------------------------------------------------------------------------
// 序列化：元素栈 + 每帧 sibling 状态
// ---------------------------------------------------------------------------

interface Frame {
  info: TagInfo;
  ns: Ns;
  depth: number;
  childCount: number;
  prevKind: "none" | "text" | "blanktext" | "element" | "br" | "comment" | "cdata";
  prevIsBlockElement: boolean;
  parent: Frame | null;
  dropLeadingNewline: boolean;
}

function preserveWhitespaceAt(frame: Frame): boolean {
  // Element.preserveWhitespace(node)：本元素 + 至多 5 层祖先
  let current: Frame | null = frame;
  for (let depth = 0; depth < 6 && current !== null; depth++) {
    if (current.info.preserveWhitespace) return true;
    current = current.parent;
  }
  return false;
}

function isEffectivelyFirst(frame: Frame): boolean {
  return frame.childCount === 0 || (frame.childCount === 1 && frame.prevKind === "blanktext");
}

function shouldIndentElement(info: TagInfo, parent: Frame, effectivelyFirst: boolean): boolean {
  const isFormatAsBlock = info.isBlock || parent.info.formatAsBlock;
  const isInlineable = !info.isBlock && parent.info.isBlock && !effectivelyFirst && info.name !== "br";
  return isFormatAsBlock && !isInlineable && !preserveWhitespaceAt(parent);
}

function serializeBody(bodyAttrs: Attr[], content: Token[]): string {
  let out = "";
  const indent = (depth: number): void => { out += "\n" + " ".repeat(depth); };

  const emitAttributes = (attrs: Attr[]): void => {
    const seen = new Set<string>();
    for (const attr of attrs) {
      if (seen.has(attr.name)) continue;
      seen.add(attr.name);
      out += " " + attr.name;
      if (attr.value === null) continue;
      const decoded = decodeEntities(attr.value, true);
      const collapse = decoded.length === 0 ||
        (decoded.toLowerCase() === attr.name && BOOLEAN_ATTRIBUTES.has(attr.name));
      if (collapse) continue;
      out += '="' + escapeEntities(decoded, true, false, false, false) + '"';
    }
  };

  const bodyFrame: Frame = {
    info: { name: "body", isBlock: true, formatAsBlock: true, empty: false, preserveWhitespace: false },
    ns: "html", depth: 0, childCount: 0, prevKind: "none", prevIsBlockElement: false,
    parent: null, dropLeadingNewline: false
  };
  const stack: Frame[] = [bodyFrame];

  out += "<body";
  emitAttributes(bodyAttrs);
  out += ">";

  const top = (): Frame => stack[stack.length - 1];

  const closeFrame = (frame: Frame): void => {
    const parent = frame.parent as Frame;
    if (frame.childCount > 0 && frame.info.formatAsBlock && !preserveWhitespaceAt(parent)) {
      indent(frame.depth);
    }
    out += "</" + frame.info.name + ">";
    parent.childCount++;
    parent.prevKind = frame.info.name === "br" ? "br" : "element";
    parent.prevIsBlockElement = frame.info.isBlock;
  };

  for (let index = 0; index < content.length; index++) {
    const token = content[index];
    const parent = top();

    if (token.t === "text") {
      const next = content[index + 1];
      let raw = token.raw;
      if (parent.dropLeadingNewline) {
        parent.dropLeadingNewline = false;
        // jsoup 只吞掉紧跟 <pre>/<textarea>/<listing> 的单个 '\n'；"\r\n" 原样保留
        if (raw.startsWith("\n")) raw = raw.slice(1);
      }
      const normaliseWhite = !preserveWhitespaceAt(parent);
      const trimLikeBlock = parent.info.isBlock || parent.info.formatAsBlock;
      const siblingIndex = parent.childCount;
      const trimLeading = trimLikeBlock && siblingIndex === 0;
      let nextIsLast = next === undefined;
      if (!nextIsLast && next.t === "end") {
        nextIsLast = stack.some((frame) => frame.info.name === next.name);
      }
      const trimTrailing = trimLikeBlock && nextIsLast;
      const decoded = decodeEntities(raw);
      const isBlank = isAllJsoupWhitespace(decoded);

      if (normaliseWhite) {
        let couldSkip = false;
        if (next !== undefined && next.t === "start") {
          const nextInfo = resolveTagInfo(next.name, parent.ns);
          const nextEffectivelyFirst = siblingIndex === 0 && isBlank;
          couldSkip = shouldIndentElement(nextInfo, parent, nextEffectivelyFirst);
        }
        if (!couldSkip && next !== undefined && next.t === "text" && isAllJsoupWhitespace(next.raw)) {
          couldSkip = true;
        }
        if (!couldSkip && siblingIndex > 0 && (parent.prevIsBlockElement || parent.prevKind === "br")) {
          couldSkip = true;
        }
        if (couldSkip && isBlank) {
          parent.childCount++;
          parent.prevKind = "blanktext";
          parent.prevIsBlockElement = false;
          continue;
        }
        if ((siblingIndex === 0 && parent.info.formatAsBlock && !isBlank) ||
          (siblingIndex > 0 && parent.prevKind === "br")) {
          indent(parent.depth + 1);
        }
      }

      out += token.data ? raw : escapeEntities(decoded, false, normaliseWhite, trimLeading, trimTrailing);
      parent.childCount++;
      parent.prevKind = isBlank ? "blanktext" : "text";
      parent.prevIsBlockElement = false;
      continue;
    }

    if (token.t === "comment") {
      if (isEffectivelyFirst(parent) && parent.info.formatAsBlock) indent(parent.depth + 1);
      out += "<!--" + token.data + "-->";
      parent.childCount++;
      parent.prevKind = "comment";
      parent.prevIsBlockElement = false;
      continue;
    }

    if (token.t === "cdata") {
      out += "<![CDATA[" + token.data + "]]>";
      parent.childCount++;
      parent.prevKind = "cdata";
      parent.prevIsBlockElement = false;
      continue;
    }

    if (token.t === "start") {
      if (token.name === "html" || token.name === "head" || token.name === "body") continue;
      const info = resolveTagInfo(token.name, parent.ns);
      if (shouldIndentElement(info, parent, isEffectivelyFirst(parent))) indent(parent.depth + 1);
      const inForeign = parent.ns !== "html" || info.name === "svg" || info.name === "math";
      const knownHtml = parent.ns === "html" && KNOWN_TAGS.has(info.name);
      const voidElement = info.empty;
      const acknowledgedSelfClose = token.selfClose && !knownHtml;
      out += "<" + info.name;
      emitAttributes(token.attrs);
      if (!voidElement && acknowledgedSelfClose) out += " /";
      out += ">";
      if (voidElement) {
        parent.childCount++;
        parent.prevKind = info.name === "br" ? "br" : "element";
        parent.prevIsBlockElement = info.isBlock;
        continue;
      }
      if (acknowledgedSelfClose) {
        // insertForeign + pop：<rect /> 无结束标签
        parent.childCount++;
        parent.prevKind = "element";
        parent.prevIsBlockElement = info.isBlock;
        continue;
      }
      if (token.selfClose && knownHtml) {
        // 已知非空标签写成 <div/>：insertEmpty + 立刻出栈 -> <div></div>
        out += "</" + info.name + ">";
        parent.childCount++;
        parent.prevKind = "element";
        parent.prevIsBlockElement = info.isBlock;
        continue;
      }
      const childNs: Ns =
        parent.ns === "svg" && (info.name === "foreignobject" || info.name === "desc") ? "html"
          : info.name === "svg" ? "svg"
            : info.name === "math" ? "mathml"
              : parent.ns;
      const frame: Frame = {
        info, ns: childNs, depth: parent.depth + 1, childCount: 0, prevKind: "none",
        prevIsBlockElement: false, parent,
        dropLeadingNewline: info.name === "pre" || info.name === "textarea" || info.name === "listing"
      };
      stack.push(frame);
      continue;
    }

    if (token.t === "end") {
      if (token.name === "html" || token.name === "head" || token.name === "body") continue;
      let match = -1;
      for (let s = stack.length - 1; s >= 1; s--) {
        if (stack[s].info.name === token.name) { match = s; break; }
      }
      if (match < 0) continue;
      while (stack.length - 1 >= match) closeFrame(stack.pop() as Frame);
      continue;
    }
    // doctype / xmldecl 不属于 body
  }

  while (stack.length > 1) closeFrame(stack.pop() as Frame);
  if (bodyFrame.childCount > 0) indent(0);
  out += "</body>";
  return out;
}

// ---------------------------------------------------------------------------
// 公开入口
// ---------------------------------------------------------------------------

/** 输入 xhtml/html 片段，输出与 jsoup body().outerHtml() 等价的块级换行结构（标签保留）。 */
export function prettyPrintBlockNewlines(html: string): string {
  const body = extractBody(tokenize(html));
  return serializeBody(body.attrs, body.content);
}
