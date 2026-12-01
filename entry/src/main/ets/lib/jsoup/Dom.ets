/**
 * jsoup 兼容的 DOM 层：在 htmlparser2 解析出的树上实现 jsoup 的取值语义。
 *
 * 为什么需要这一层：书源规则语义是照着 jsoup 写的（Element.text()/ownText()/
 * textNodes()/outerHtml()/select() 的空白归一化、块级标签补空格、prettyPrint 缩进、
 * 实体转义、:eq/:gt/:lt 的兄弟索引语义）。htmlparser2 + css-select 只提供解析与选择，
 * 值语义必须自己补齐，否则同一个 @text 会得到不同的字符串。
 *
 * 算法出处（jsoup 1.16.2 源码）：
 *   Element.text() / TextAccumulator / appendNormalisedText / ownText / textNodes
 *   Element.outerHtmlHead/Tail、TextNode.outerHtmlHead、Entities.escape、Attributes.html
 *   Element.data()、Tag.isBlock/formatAsBlock/isInline/emptyTags/preserveWhitespaceTags
 */
import { parseHtmlNative, selectAllNative } from './lib/DomBridge';
import { DomNode } from './lib/DomBridge';
import { trimAscii } from '../../service/source/engine/Utils';

export const BLOCK_TAGS = new Set<string>([
  'html', 'head', 'body', 'frameset', 'script', 'noscript', 'style', 'meta', 'link', 'title', 'frame',
  'noframes', 'section', 'nav', 'aside', 'hgroup', 'header', 'footer', 'p', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6',
  'ul', 'ol', 'pre', 'div', 'blockquote', 'hr', 'address', 'figure', 'figcaption', 'form', 'fieldset', 'ins',
  'del', 'dl', 'dt', 'dd', 'li', 'table', 'caption', 'thead', 'tfoot', 'tbody', 'colgroup', 'col', 'tr', 'th',
  'td', 'video', 'audio', 'canvas', 'details', 'menu', 'plaintext', 'template', 'article', 'main',
  'svg', 'math', 'center', 'dir', 'applet', 'marquee', 'listing',
]);

export const INLINE_TAGS = new Set<string>([
  'object', 'base', 'font', 'tt', 'i', 'b', 'u', 'big', 'small', 'em', 'strong', 'dfn', 'code', 'samp', 'kbd',
  'var', 'cite', 'abbr', 'time', 'acronym', 'mark', 'ruby', 'rt', 'rp', 'rtc', 'a', 'img', 'br', 'wbr', 'map', 'q',
  'sub', 'sup', 'bdo', 'iframe', 'embed', 'span', 'input', 'select', 'textarea', 'label', 'button', 'optgroup',
  'option', 'legend', 'datalist', 'keygen', 'output', 'progress', 'meter', 'area', 'param', 'source', 'track',
  'summary', 'command', 'device', 'basefont', 'bgsound', 'menuitem', 'data', 'bdi', 's', 'strike', 'nobr', 'rb',
  'text',
]);

export const EMPTY_TAGS = new Set<string>([
  'meta', 'link', 'base', 'frame', 'img', 'br', 'wbr', 'embed', 'hr', 'input', 'keygen', 'col', 'command',
  'device', 'area', 'basefont', 'bgsound', 'menuitem', 'param', 'source', 'track',
]);

export const FORMAT_AS_INLINE_TAGS = new Set<string>([
  'title', 'a', 'p', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'pre', 'address', 'li', 'th', 'td', 'script', 'style',
  'ins', 'del', 's',
]);

export const PRESERVE_WHITESPACE_TAGS = new Set<string>(['pre', 'plaintext', 'title', 'textarea']);

export type AnyNode = DomNode;
export type ElementNode = DomNode;
export type DocumentNode = DomNode;
/**
 * 可空节点：父节点/兄弟节点/查找结果可能不存在。
 * ArkTS 严格空安全下 DomNode 不含 null，这些位置用 MaybeNode 表达，
 * 函数体里用早返回把类型收窄回 DomNode（不用非空断言）。
 */
export type MaybeNode = DomNode | null;

// ---------------- 基础访问 ----------------

export function isElement(node: Object | null): boolean {
  if (node === null || node === undefined) return false;
  const dom: DomNode = node as DomNode;
  return dom.type === 'tag' || dom.type === 'script' || dom.type === 'style';
}

export function isText(node: Object | null): boolean {
  if (node === null || node === undefined) return false;
  const dom: DomNode = node as DomNode;
  return dom.type === 'text';
}

export function isComment(node: Object | null): boolean {
  if (node === null || node === undefined) return false;
  const dom: DomNode = node as DomNode;
  return dom.type === 'comment';
}

export function nameOf(node: MaybeNode): string {
  // 调用点都先做过 isElement 判定；这里的 null 兜底只为满足严格空安全（运行期不会走到）
  if (node === null || node === undefined) return '';
  return node.name === undefined ? '' : String(node.name).toLowerCase();
}

export function parentOf(node: MaybeNode): MaybeNode {
  return node === null || node === undefined ? null : node.parent;
}

export function childrenOf(node: MaybeNode): AnyNode[] {
  if (node === null || node === undefined || node.children === undefined) return [];
  return node.children;
}

export function attrOf(node: AnyNode, key: string): string {
  if (node === null || node === undefined) return '';
  const attribs = node.attribs;
  if (attribs === undefined || attribs === null) return '';
  const v = attribs[key];
  return v === undefined || v === null ? '' : String(v);
}

export function hasAttr(node: AnyNode, key: string): boolean {
  if (node === null || node === undefined) return false;
  const attribs = node.attribs;
  if (attribs === undefined || attribs === null) return false;
  return attribs[key] !== undefined;
}

export function siblingIndex(node: MaybeNode): number {
  if (node === null || node === undefined) return 0;
  const p = parentOf(node);
  if (p === null) return 0;
  return childrenOf(p).indexOf(node);
}

/** jsoup Element.elementSiblingIndex()：只数元素兄弟 */
export function elementSiblingIndex(node: MaybeNode): number {
  if (node === null || node === undefined) return 0;
  const p = parentOf(node);
  if (p === null) return 0;
  let n = 0;
  for (const c of childrenOf(p)) {
    if (c === node) return n;
    if (isElement(c)) n++;
  }
  return n;
}

export function prevSibling(node: MaybeNode): MaybeNode {
  if (node === null || node === undefined) return null;
  const p = parentOf(node);
  if (p === null) return null;
  const idx = childrenOf(p).indexOf(node);
  return idx > 0 ? childrenOf(p)[idx - 1] : null;
}

export function nextSibling(node: MaybeNode): MaybeNode {
  if (node === null || node === undefined) return null;
  const p = parentOf(node);
  if (p === null) return null;
  const arr = childrenOf(p);
  const idx = arr.indexOf(node);
  return idx >= 0 && idx + 1 < arr.length ? arr[idx + 1] : null;
}

/** jsoup 的 DataNode：script/style 的文本按数据节点处理（不参与 text()） */
export function isDataNode(node: MaybeNode): boolean {
  if (!isText(node)) return false;
  const p = parentOf(node);
  if (p === null) return false;
  const n = nameOf(p);
  return n === 'script' || n === 'style';
}

export function isBlockName(name: string): boolean {
  return BLOCK_TAGS.has(name);
}

export function formatAsBlockName(name: string): boolean {
  return BLOCK_TAGS.has(name) && !FORMAT_AS_INLINE_TAGS.has(name);
}

export function isInlineName(name: string): boolean {
  return INLINE_TAGS.has(name);
}

export function isBlockElement(node: AnyNode): boolean {
  return isElement(node) && isBlockName(nameOf(node));
}

export function formatAsBlockElement(node: AnyNode): boolean {
  return isElement(node) && formatAsBlockName(nameOf(node));
}

/** jsoup Element.preserveWhitespace(node)：本元素及至多 5 层祖先 */
export function preserveWhitespace(node: MaybeNode): boolean {
  if (!isElement(node)) return false;
  let el: MaybeNode = node;
  for (let i = 0; i < 7 && el !== null && el !== undefined; i++) {
    if (PRESERVE_WHITESPACE_TAGS.has(nameOf(el))) return true;
    el = parentOf(el);
  }
  return false;
}

// ---------------- 空白归一化 ----------------

function isWhitespaceCp(c: number): boolean {
  return c === 32 || c === 9 || c === 10 || c === 12 || c === 13;
}

function isActuallyWhitespace(c: number): boolean {
  return c === 32 || c === 9 || c === 10 || c === 12 || c === 13 || c === 160;
}

function isInvisibleChar(c: number): boolean {
  return c === 8203 || c === 173;
}

export function isBlankString(s: string): boolean {
  for (let i = 0; i < s.length; i++) {
    const c = s.charCodeAt(i);
    if (!isWhitespaceCp(c)) return false;
  }
  return true;
}

function appendNormalisedWhitespace(accum: string, str: string, stripLeading: boolean): string {
  let lastWasWhite = false;
  let reachedNonWhite = false;
  let out = accum;
  const len = str.length;
  let i = 0;
  while (i < len) {
    const c = str.codePointAt(i) as number;
    const width = c > 0xffff ? 2 : 1;
    if (isActuallyWhitespace(c)) {
      if ((stripLeading && !reachedNonWhite) || lastWasWhite) {
        i += width;
        continue;
      }
      out += ' ';
      lastWasWhite = true;
    } else if (!isInvisibleChar(c)) {
      out += String.fromCodePoint(c);
      lastWasWhite = false;
      reachedNonWhite = true;
    }
    i += width;
  }
  return out;
}

function lastCharIsWhitespace(accum: string): boolean {
  if (accum.length === 0) return false;
  return isActuallyWhitespace(accum.charCodeAt(accum.length - 1));
}

function appendNormalisedText(accum: string, textNode: AnyNode): string {
  const text = String(textNode.data === undefined ? '' : textNode.data);
  if (preserveWhitespace(parentOf(textNode))) return accum + text;
  return appendNormalisedWhitespace(accum, text, lastCharIsWhitespace(accum));
}

// ---------------- text / ownText / textNodes / data ----------------

export function textOf(root: MaybeNode): string {
  let accum = '';
  const visit = (node: MaybeNode): void => {
    if (node === null || node === undefined) return;
    if (isText(node)) {
      if (!isDataNode(node)) accum = appendNormalisedText(accum, node);
      return;
    }
    if (isElement(node)) {
      if (accum.length > 0 && (isBlockName(nameOf(node)) || nameOf(node) === 'br') && !lastCharIsWhitespace(accum)) {
        accum += ' ';
      }
      for (const child of childrenOf(node)) visit(child);
      const next = nextSibling(node);
      const nextIsInlineElement = isElement(next) && !formatAsBlockName(nameOf(next));
      if (isBlockName(nameOf(node)) && (isText(next) || nextIsInlineElement) && !lastCharIsWhitespace(accum)) {
        accum += ' ';
      }
    }
  };
  visit(root);
  return trimAscii(accum);
}

export function ownTextOf(root: MaybeNode): string {
  let accum = '';
  for (const child of childrenOf(root)) {
    if (isText(child)) {
      if (!isDataNode(child)) accum = appendNormalisedText(accum, child);
    } else if (isElement(child) && nameOf(child) === 'br' && !lastCharIsWhitespace(accum)) {
      accum += ' ';
    }
  }
  return trimAscii(accum);
}

/** jsoup textNodes()：只返回直接子文本节点 */
export function directTextNodes(root: MaybeNode): string[] {
  const out: string[] = [];
  for (const child of childrenOf(root)) {
    if (isText(child)) out.push(String(child.data === undefined ? '' : child.data));
  }
  return out;
}

/** jsoup Element.data()：DataNode + Comment + CData 的内容串接 */
export function dataOf(root: MaybeNode): string {
  let out = '';
  const visit = (node: MaybeNode): void => {
    if (node === null || node === undefined) return;
    if (isDataNode(node)) {
      out += String(node.data === undefined ? '' : node.data);
    } else if (isComment(node)) {
      out += String(node.data === undefined ? '' : node.data);
    }
    if (isElement(node) || node.type === 'root') {
      for (const child of childrenOf(node)) visit(child);
    }
  };
  visit(root);
  return out;
}

// ---------------- 实体转义与序列化（jsoup 1.16.2） ----------------

export interface OutputSettings {
  prettyPrint: boolean;
  outline: boolean;
  indentAmount: number;
}

export function defaultSettings(): OutputSettings {
  const s: OutputSettings = { prettyPrint: true, outline: false, indentAmount: 1 };
  return s;
}

function escapeEntities(
  str: string,
  inAttribute: boolean,
  normaliseWhite: boolean,
  stripLeadingWhite: boolean,
  trimTrailing: boolean
): string {
  let out = '';
  let lastWasWhite = false;
  let reachedNonWhite = false;
  let skipped = false;
  const len = str.length;
  let i = 0;
  while (i < len) {
    const c = str.codePointAt(i) as number;
    const width = c > 0xffff ? 2 : 1;
    if (normaliseWhite) {
      if (isWhitespaceCp(c)) {
        if (stripLeadingWhite && !reachedNonWhite) {
          i += width;
          continue;
        }
        if (lastWasWhite) {
          i += width;
          continue;
        }
        if (trimTrailing) {
          skipped = true;
          i += width;
          continue;
        }
        out += ' ';
        lastWasWhite = true;
        i += width;
        continue;
      }
      lastWasWhite = false;
      reachedNonWhite = true;
      if (skipped) {
        out += ' ';
        skipped = false;
      }
    }
    if (c === 38) out += '&amp;';
    else if (c === 160) out += '&nbsp;';
    else if (c === 60) out += inAttribute ? '<' : '&lt;';
    else if (c === 62) out += inAttribute ? '>' : '&gt;';
    else if (c === 34) out += inAttribute ? '&quot;' : '"';
    else if (c === 9 || c === 10 || c === 13) out += String.fromCodePoint(c);
    else if (c < 0x20) out += '&#' + c + ';';
    else out += String.fromCodePoint(c);
    i += width;
  }
  return out;
}

/**
 * jsoup 1.16.2 org/jsoup/nodes/Attribute.java:19-24 的 booleanAttributes 原文（30 项，升序表）。
 * 上游用 Arrays.binarySearch(booleanAttributes, Normalizer.lowerCase(key)) 判定，这里用同内容 Set，
 * 判定口径一致（大小写不敏感）。
 */
const BOOLEAN_ATTRIBUTES: Set<string> = new Set<string>([
  'allowfullscreen', 'async', 'autofocus', 'checked', 'compact', 'declare', 'default', 'defer', 'disabled',
  'formnovalidate', 'hidden', 'inert', 'ismap', 'itemscope', 'multiple', 'muted', 'nohref', 'noresize',
  'noshade', 'novalidate', 'nowrap', 'open', 'readonly', 'required', 'reversed', 'seamless', 'selected',
  'sortable', 'truespeed', 'typemustmatch',
]);

function isBooleanAttribute(key: string): boolean {
  return BOOLEAN_ATTRIBUTES.has(key.toLowerCase());
}

/**
 * jsoup 1.16.2 Attribute.shouldCollapseAttribute：
 *
 *   out.syntax() == Syntax.html &&
 *     (val == null || (val.isEmpty() || val.equalsIgnoreCase(key)) && isBooleanAttribute(key))
 *
 * 即只有 boolean 属性白名单里的「空值 / 值等于键名」才折叠成裸属性；普通属性（data-*、class、id…）
 * 一律写成 key="val"，htmlparser2 里缺失值归一成 ""，所以 data-x="" 必须保留 =""。
 *
 * 本端没有独立的 Syntax 开关：序列化器用 prettyPrint=false 表达 XML（空元素写 " />"，见 elementHead，
 * 与 jsoup 的 Syntax.xml 分支一致，outerHtmlOf 也只在 XML 树上关掉 prettyPrint），
 * 因此「HTML 语法」判定就是 prettyPrint=true，XML 下永不折叠（与上游一致）。
 * 上游的 val == null 分支在本端不可达：htmlparser2 的属性值恒为字符串，缺失即 ""。
 */
function shouldCollapseAttribute(key: string, val: string, settings: OutputSettings): boolean {
  if (!settings.prettyPrint) {
    return false;
  }
  const emptyOrDefault: boolean = val.length === 0 || val.toLowerCase() === key.toLowerCase();
  return emptyOrDefault && isBooleanAttribute(key);
}

function attributesHtml(node: MaybeNode, settings: OutputSettings): string {
  let out = '';
  if (node === null || node === undefined) return out;
  const attribs = node.attribs;
  if (attribs === undefined || attribs === null) return out;
  const keys = Object.keys(attribs);
  for (const key of keys) {
    const val = attribs[key] === undefined || attribs[key] === null ? '' : String(attribs[key]);
    out += ' ' + key;
    if (!shouldCollapseAttribute(key, val, settings)) {
      out += '="' + escapeEntities(val, true, false, false, false) + '"';
    }
  }
  return out;
}

function indent(depth: number, settings: OutputSettings): string {
  let out = '\n';
  const n = settings.indentAmount * depth;
  for (let i = 0; i < n; i++) out += ' ';
  return out;
}

function isEffectivelyFirst(node: MaybeNode): boolean {
  const idx = siblingIndex(node);
  if (idx === 0) return true;
  if (idx === 1) {
    const before = prevSibling(node);
    if (before === null || before === undefined) return false;
    if (!isText(before)) return false;
    if (isBlankString(String(before.data === undefined ? '' : before.data))) return true;
  }
  return false;
}

function isFormatAsBlock(node: MaybeNode, settings: OutputSettings): boolean {
  const parent = parentOf(node);
  return isBlockName(nameOf(node)) || (parent !== null && formatAsBlockName(nameOf(parent))) || settings.outline;
}

function isInlineable(node: MaybeNode, settings: OutputSettings): boolean {
  if (!isInlineName(nameOf(node))) return false;
  const parent = parentOf(node);
  return (parent === null || isBlockName(nameOf(parent))) && !isEffectivelyFirst(node) && !settings.outline &&
    nameOf(node) !== 'br';
}

function shouldIndent(node: MaybeNode, settings: OutputSettings): boolean {
  return settings.prettyPrint && isFormatAsBlock(node, settings) && !isInlineable(node, settings) &&
    !preserveWhitespace(parentOf(node));
}

function isSelfClosing(node: MaybeNode): boolean {
  return EMPTY_TAGS.has(nameOf(node));
}

function elementHead(node: MaybeNode, depth: number, settings: OutputSettings, accumEmpty: boolean): string {
  let out = '';
  if (shouldIndent(node, settings)) {
    if (!accumEmpty) out += indent(depth, settings);
  }
  out += '<' + nameOf(node);
  out += attributesHtml(node, settings);
  if (childrenOf(node).length === 0 && (settings.prettyPrint === false || isSelfClosing(node))) {
    out += settings.prettyPrint === false ? ' />' : '>';
  } else {
    out += '>';
  }
  return out;
}

function elementTail(node: MaybeNode, depth: number, settings: OutputSettings): string {
  if (childrenOf(node).length === 0 && isSelfClosing(node)) return '';
  let out = '';
  const kids = childrenOf(node);
  const parent = parentOf(node);
  if (settings.prettyPrint && kids.length > 0 &&
      ((formatAsBlockName(nameOf(node)) && !preserveWhitespace(parent)) ||
       (settings.outline && (kids.length > 1 || (kids.length === 1 && isElement(kids[0])))))) {
    out += indent(depth, settings);
  }
  out += '</' + nameOf(node) + '>';
  return out;
}

function textNodeHtml(node: MaybeNode, depth: number, settings: OutputSettings): string {
  if (node === null || node === undefined) return '';
  if (isDataNode(node)) {
    return String(node.data === undefined ? '' : node.data);
  }
  const parent = parentOf(node);
  const normaliseWhite = settings.prettyPrint && !preserveWhitespace(parent);
  const trimLikeBlock = parent !== null && (isBlockName(nameOf(parent)) || formatAsBlockName(nameOf(parent)));
  let trimLeading = false;
  let trimTrailing = false;
  let out = '';
  const value = String(node.data === undefined ? '' : node.data);
  if (normaliseWhite) {
    trimLeading = (trimLikeBlock && siblingIndex(node) === 0) || (parent !== null && parent.type === 'root');
    trimTrailing = trimLikeBlock && nextSibling(node) === null;
    const next = nextSibling(node);
    const prev = prevSibling(node);
    const blank = isBlankString(value);
    const nextIsBlankText = next !== null && next !== undefined && isText(next) &&
      isBlankString(String(next.data === undefined ? '' : next.data));
    const couldSkip = (isElement(next) && shouldIndent(next, settings)) || nextIsBlankText ||
      (isElement(prev) && (isBlockName(nameOf(prev)) || nameOf(prev) === 'br'));
    if (couldSkip && blank) return '';
    if ((siblingIndex(node) === 0 && parent !== null && formatAsBlockName(nameOf(parent)) && !blank) ||
        (settings.outline && siblingIndex(node) > 0 && !blank) ||
        (siblingIndex(node) > 0 && isElement(prev) && nameOf(prev) === 'br')) {
      out += indent(depth, settings);
    }
  }
  out += escapeEntities(value, false, normaliseWhite, trimLeading, trimTrailing);
  return out;
}

/**
 * jsoup Element.outerHtml()：html 用 prettyPrint=true/indentAmount=1，xml 用 prettyPrint=false。
 *
 * settings 是**可选覆盖**（默认 null = 完全保留上面的 jsoup 规则，现有调用方零改动）：
 * 本地书正文链路要「HTML 解析语义 + 不产出排版缩进」，由调用方显式传 { prettyPrint: false }。
 * 之所以需要这个口子：排版缩进只应由下游 prettyPrintBlockNewlines 做一次（它完全重 tokenize、
 * 丢掉输入排版空白），这里再缩进一次等于两套排版叠加。
 */
export function outerHtmlOf(node: MaybeNode, overrideSettings: OutputSettings | null = null): string {
  let resolvedSettings: OutputSettings;
  if (overrideSettings === null) {
    resolvedSettings = defaultSettings();
    resolvedSettings.prettyPrint = !isXmlTree(node);
  } else {
    resolvedSettings = overrideSettings;
  }
  const settings = resolvedSettings;
  let out = '';
  const walk = (n: MaybeNode, depth: number): void => {
    if (n === null || n === undefined) return;
    if (isElement(n)) {
      out += elementHead(n, depth, settings, out.length === 0);
      for (const child of childrenOf(n)) walk(child, depth + 1);
      out += elementTail(n, depth, settings);
      return;
    }
    if (isText(n)) {
      out += textNodeHtml(n, depth, settings);
      return;
    }
    if (isComment(n)) {
      out += '<!--' + String(n.data === undefined ? '' : n.data) + '-->';
      return;
    }
    if (n.type === 'root') {
      for (const child of childrenOf(n)) walk(child, depth);
    }
  };
  walk(node, 0);
  return out;
}

/**
 * jsoup Elements.outerHtml()（也就是 Elements.toString() 的实现）：逐个元素 outerHtml，
 * 非首个元素前插 "\n"。书源规则 html 分支的 getElement() 返回 Elements，上游能把它直接喂回
 * setContent() 靠的就是这条契约，因此它属于字符串化语义的一部分，放在 DOM 层共享。
 */
export function elementsOuterHtml(elements: AnyNode[]): string {
  let out = '';
  for (const el of elements) {
    if (out.length !== 0) out += '\n';
    out += outerHtmlOf(el);
  }
  return out;
}

// ---------------- 解析与选择 ----------------

/** 上游 AnalyzeByJSoup.parse：解析 + 一次与 jsoup 语义对齐的归一化（见 normalizeTree） */
export function parseHtml(html: string): DocumentNode {
  const doc = parseHtmlNative(html);
  normalizeTree(doc);
  return doc;
}

/**
 * 归一化：拆开嵌套 a 元素。
 * 真站点里 <a href=x>文本<a/> 这种非法写法，jsoup（HTML5 收养算法）会把内层 a 及其后内容
 * 提升为兄弟节点；htmlparser2 会把它留成子节点，导致后续 textNodes 全被吞进内层 a。
 * 这里处理「内层 a 是直接子节点」这一种（覆盖实测语料），更深的嵌套按整体外提近似。
 */
function normalizeTree(doc: MaybeNode): void {
  const walk = (node: MaybeNode): void => {
    const kids = childrenOf(node).slice();
    for (const child of kids) {
      if (!isElement(child)) continue;
      if (nameOf(child) === 'a') splitNestedAnchors(child);
      walk(child);
    }
  };
  walk(doc);
}

function splitNestedAnchors(anchor: MaybeNode): void {
  if (anchor === null || anchor === undefined) return;
  for (let guard = 0; guard < 32; guard++) {
    let nested: MaybeNode = null;
    const find = (node: MaybeNode): void => {
      for (const child of childrenOf(node)) {
        if (!isElement(child)) continue;
        if (nameOf(child) === 'a') {
          nested = child;
          return;
        }
        find(child);
        if (nested !== null) return;
      }
    };
    find(anchor);
    if (nested === null) return;
    const parent = parentOf(anchor);
    if (parent === null) return;
    let directChild: MaybeNode = nested;
    while (directChild !== null && parentOf(directChild) !== anchor) directChild = parentOf(directChild);
    if (directChild === null) return;
    const idx = childrenOf(anchor).indexOf(directChild);
    if (idx < 0) return;
    const moved = childrenOf(anchor).splice(idx);
    for (const node of moved) node.parent = parent;
    const anchorIdx = childrenOf(parent).indexOf(anchor);
    childrenOf(parent).splice(anchorIdx + 1, 0, ...moved);
  }
}

export function isXmlTree(node: MaybeNode): boolean {
  let cur: MaybeNode = node;
  while (cur !== null && cur !== undefined) {
    if (cur.xmlMode === true) return true;
    if (cur.xmlMode === false) return false;
    cur = cur.parent;
  }
  return false;
}


/**
 * jsoup 的 [attr~=regex] 是正则匹配，css-select 的 ~= 是 CSS 分词匹配。
 * 对只由字面量交替组成的正则（书源里的绝大多数），等价改写为 :is([attr*=a],[attr*=b])。
 * 含正则元字符的复杂正则降级为 [attr]（存在性），在 README 的参数化边界里说明。
 */

/** jsoup Element.select(selector)：结果包含 root 自身（若匹配），按文档顺序 */
export function selectElements(root: AnyNode, selector: string): AnyNode[] {
  return selectAllNative(selector, root, isXmlTree(root));
}

/** Document 级选择 */
export function selectInDocument(doc: DocumentNode, selector: string): AnyNode[] {
  return selectAllNative(selector, doc, isXmlTree(doc));
}

