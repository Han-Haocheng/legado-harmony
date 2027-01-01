// Kotlin 源: app/src/main/java/io/legado/app/model/localBook/LocalBookSemanticHtml.kt
//   批 1（既有）：plainText / plainTextMapped —— kt:24-34，逐行等价转写，本批未改。
//   批 2（本批）：cutChapterBody(53-72) / findByIdOrName(74-77) / trimBefore(79-92) /
//                 trimAfter(94-114)，及其依赖的 decodeFragment(338-340)。
//
// 实现载体（2026-12-01 裁定）：复用 lib/jsoup/Dom.ets（htmlparser2 + css-select，jsoup 的取值/序列化
// 语义已在该文件逐条对齐），不再自造解析器、也不扩 JsoupShim（它只有「按 title 取文本」的能力）。
//   * 解析走 HTML 模式：入口先剥 XML 声明。DomBridge.js:56-66 见到 "<?xml" 会切 xmlMode，
//     而上游 Jsoup.parse 是 HTML 解析（标签小写、实体解码）；剥掉声明才与上游同语义。
//   * 序列化固定 prettyPrint=false：排版缩进只由下游 prettyPrintBlockNewlines
//     （BlockNewline.ets:1078，完全重 tokenize + 重序列化、丢弃输入排版空白）做一次；
//     这里再缩进一次等于两套排版叠加。
//
// 平台替身与失效范围（C 类，登记在 docs/known-deviations.md「本地书」节）：
//   1. body 缺失兜底：取子树第一个 name=='body'，没有就以文档 root 充当 body。
//      推导，非实测。依据 DomBridge.js:55-68 的选项集合不含 HTML5 树构建选项 → htmlparser2
//      不会合成缺失的 html/body；上游 Jsoup.parse 永远合成 body()。残差：差异仅出现在
//      「正文落在 body 之外」的畸形 xhtml 上。
//   2. DOM 解析抛错时回落到文本级 EpubFragmentText.cutChapterBodyText（其替身可证/失效范围见该文件头）。
//      调用方只认本文件导出的 cutChapterBodyHtml 一个入口，不得自行选择实现。
//
// 与 JVM 语义显式对齐的地方（本批新增部分）：
//   a. jsoup 1.16.2 Evaluator：Id.matches = id.equals(element.id())，大小写敏感、不 trim；
//      AttributeWithValue.matches = hasAttr(key) && value.equalsIgnoreCase(attr(key).trim())，
//      大小写不敏感 + 值 trim。两个分支语义不同，本文件分开实现。
//   b. 遍历顺序：Collector.collect 是文档序（先序 DFS），取第 0 个；本文件两条查找路径同序。
//   c. trimAfter 的空祖先判定用 Kotlin String.isBlank()（Character.isWhitespace || isSpaceChar），
//      不是 jsoup 的 StringUtil.isBlank（后者不含 NBSP 等 isSpaceChar 字符）——见 kotlinIsBlank。

import { TextProjection } from "../../domain/model/TextProjection";
import { formatKeepImgMapped } from "../../utils/HtmlFormatter";
import { replaceMapped, replaceMappedLiteral, unescapeHtml4Mapped } from "../../utils/TextProjectionExtensions";
import {
  AnyNode,
  MaybeNode,
  OutputSettings,
  attrOf,
  childrenOf,
  isElement,
  nameOf,
  outerHtmlOf,
  parentOf,
  parseHtml,
  selectElements,
  siblingIndex,
  textOf,
} from "../../lib/jsoup/Dom";
import { cutChapterBodyText } from "../../service/epub/EpubFragmentText";

const XML_DECL_REGEX: RegExp = /<\?xml[^>]*>/;
const DOCTYPE_REGEX: RegExp = /<!DOCTYPE[^>]*>/;
/** 只剥文件开头的 XML 声明（DomBridge 只按前缀判断 xmlMode） */
const XML_DECL_PREFIX_REGEX: RegExp = /^\uFEFF?\s*<\?xml[^>]*\?>/;
const HIDDEN_STYLE_SELECTOR: string = "[style*=display:none]";
const EMPTY_ELEMENT_SELECTOR: string = "img, image, hr";
const BODY_TAG: string = "body";
/** 序列化设置：HTML 模式 + 不产出排版缩进（jsoup 默认是 prettyPrint=true/indentAmount=1） */
const NO_INDENT_SETTINGS: OutputSettings = { prettyPrint: false, outline: false, indentAmount: 1 };

/** The pre-rich-channel local-book transport. Decoding happens once at this boundary. */
export function plainText(html: string, decodeEntities: boolean = true): string {
  return plainTextMapped(html, decodeEntities, null);
}

export function plainTextMapped(html: string, decodeEntities: boolean, projection: TextProjection | null): string {
  const text: string = formatKeepImgMapped(html, null, projection);
  if (decodeEntities) {
    const escaped: string = replaceMappedLiteral(text, "&lt;img", "&lt; img", projection, true);
    return unescapeHtml4Mapped(escaped, projection);
  }
  const withoutXml: string = replaceMapped(text, XML_DECL_REGEX, "", projection);
  return replaceMapped(withoutXml, DOCTYPE_REGEX, "", projection);
}

// ---------------- fragment 截取（kt:53-114） ----------------

/**
 * 上游 decodeFragment（kt:338-340）：URI fragment 是百分号编码，字面 '+' 不是表单空格。
 * Kotlin 是 runCatching{URLDecoder.decode(fragment.replace("+","%2B"),"UTF-8")}.getOrDefault(fragment)，
 * 解码失败原样返回——这里 catch URIError 后返回入参，同语义。
 */
export function decodeFragment(fragment: string): string {
  try {
    return decodeURIComponent(fragment.replace(/\+/g, "%2B"));
  } catch {
    return fragment;
  }
}

/** Java String.equalsIgnoreCase：逐字符大小写折叠比较（本端按整串折叠，等价）。 */
function equalsIgnoreCase(left: string, right: string): boolean {
  return left.toLowerCase() === right.toLowerCase();
}

/**
 * Kotlin String.isBlank()：Character.isWhitespace(c) || Character.isSpaceChar(c)。
 * 与 jsoup StringUtil.isBlank 的差别在 U+00A0 / U+2007 / U+202F / U+2028/9 这些
 * 「isSpaceChar 但非 isWhitespace」的字符：Kotlin 认为可空白，jsoup 不认为。
 * trimAfter 的空祖先判定用的是 Kotlin 版（kt:108），所以这里按 Kotlin 口径实现。
 */
function isBlankCodePoint(code: number): boolean {
  if (code === 0x09 || code === 0x0a || code === 0x0b || code === 0x0c || code === 0x0d) return true;
  if (code >= 0x1c && code <= 0x20) return true;
  if (code === 0xa0 || code === 0x1680 || code === 0x2028 || code === 0x2029) return true;
  if (code === 0x202f || code === 0x205f || code === 0x3000) return true;
  if (code >= 0x2000 && code <= 0x200a) return true;
  return false;
}

export function kotlinIsBlank(text: string): boolean {
  for (let i: number = 0; i < text.length; i++) {
    if (!isBlankCodePoint(text.charCodeAt(i))) return false;
  }
  return true;
}

/**
 * jsoup getElementsByAttributeValue 的取值比较（Evaluator.AttributeWithValue）：
 * hasAttr(key) && value.equalsIgnoreCase(attr(key).trim())。
 * 缺属性时 attrOf 返回空串，与上游 hasAttr 为 false 等价（调用方保证 value 非空白）。
 */
function attrValueMatches(node: AnyNode, key: string, value: string, ignoreCase: boolean, trimValue: boolean): boolean {
  const raw: string = attrOf(node, key);
  const current: string = trimValue ? raw.trim() : raw;
  return ignoreCase ? equalsIgnoreCase(current, value) : current === value;
}

/** 文档序（先序 DFS，含 root 自身）取第一个满足条件的元素；jsoup Collector.collect 同序。 */
function findFirstElement(root: MaybeNode, key: string, value: string, ignoreCase: boolean, trimValue: boolean): MaybeNode {
  if (root === null || root === undefined) return null;
  if (isElement(root) && attrValueMatches(root, key, value, ignoreCase, trimValue)) {
    return root;
  }
  const kids: AnyNode[] = childrenOf(root);
  for (let i: number = 0; i < kids.length; i++) {
    const hit: MaybeNode = findFirstElement(kids[i], key, value, ignoreCase, trimValue);
    if (hit !== null) return hit;
  }
  return null;
}

/** jsoup Element.getElementById(fragmentId)：id.equals(element.id())，大小写敏感、不 trim。 */
function findById(body: MaybeNode, fragmentId: string): MaybeNode {
  return findFirstElement(body, "id", fragmentId, false, false);
}

/** jsoup getElementsByAttributeValue("name", fragmentId)：大小写不敏感 + 值 trim。 */
function findByAttrName(body: MaybeNode, fragmentId: string): MaybeNode {
  return findFirstElement(body, "name", fragmentId, true, true);
}

/** 上游 findByIdOrName（kt:74-77）：先按 id，再按 name。 */
export function findByIdOrName(body: MaybeNode, fragmentId: string): MaybeNode {
  const byId: MaybeNode = findById(body, fragmentId);
  if (byId !== null) return byId;
  return findByAttrName(body, fragmentId);
}

/** jsoup Node.remove()：从父节点子列表摘掉并把 parent 置 null。 */
function removeNode(node: MaybeNode): void {
  if (node === null || node === undefined) return;
  const parent: MaybeNode = parentOf(node);
  if (parent === null) return;
  const siblings: AnyNode[] = childrenOf(parent);
  const index: number = siblings.indexOf(node);
  if (index < 0) return;
  siblings.splice(index, 1);
  node.parent = null;
}

/** 上游 trimBefore（kt:79-92）：从 startEl 逐级向上，删掉每一级里它前面的全部兄弟，止于 body。 */
function trimBefore(startEl: MaybeNode, body: MaybeNode): void {
  let current: MaybeNode = startEl;
  while (current !== null && current !== body) {
    const parent: MaybeNode = parentOf(current);
    if (parent === null) break;
    const index: number = siblingIndex(current);
    if (index > 0) {
      const nodes: AnyNode[] = childrenOf(parent);
      for (let i: number = index - 1; i >= 0; i--) {
        removeNode(nodes[i]);
      }
    }
    current = parent;
  }
}

/**
 * 上游 trimAfter（kt:94-114）：
 *   1) 从 endEl 逐级向上删掉每一级里它后面的全部兄弟；
 *   2) 删掉 endEl 自身；
 *   3) 从 endEl 的父节点向上，把「文本空白且不含 img/image/hr」的空壳祖先一并删掉。
 */
function trimAfter(endEl: MaybeNode, body: MaybeNode): void {
  let current: MaybeNode = endEl;
  while (current !== null && current !== body) {
    const parent: MaybeNode = parentOf(current);
    if (parent === null) break;
    const nodes: AnyNode[] = childrenOf(parent);
    const index: number = siblingIndex(current);
    for (let i: number = nodes.length - 1; i > index; i--) {
      removeNode(nodes[i]);
    }
    current = parent;
  }
  let ancestor: MaybeNode = parentOf(endEl);
  removeNode(endEl);
  while (ancestor !== null && ancestor !== body &&
    kotlinIsBlank(textOf(ancestor)) &&
    selectElements(ancestor, EMPTY_ELEMENT_SELECTOR).length === 0) {
    const up: MaybeNode = parentOf(ancestor);
    removeNode(ancestor);
    ancestor = up;
  }
}

/**
 * 上游 cutChapterBody（kt:53-72）。
 * 边界：id 为空/空白则不截该端；endId 与 startId 相同则不截尾（上游 endId != startId）；
 * 找不到元素时不做任何裁剪（trimBefore/trimAfter 都不调用，上游同）。
 * 末行 body.select("[style*=display:none]").remove() 是上游的一部分，本实现一并做。
 */
export function cutChapterBody(body: MaybeNode, startFragmentId: string | null, endFragmentId: string | null): void {
  if (body === null || body === undefined) return;
  const startId: string | null = startFragmentId === null ? null : decodeFragment(startFragmentId);
  const endId: string | null = endFragmentId === null ? null : decodeFragment(endFragmentId);
  const startEl: MaybeNode = startId !== null && !kotlinIsBlank(startId) ? findByIdOrName(body, startId) : null;
  const endEl: MaybeNode = endId !== null && !kotlinIsBlank(endId) && endId !== startId
    ? findByIdOrName(body, endId)
    : null;
  if (startEl !== null) {
    trimBefore(startEl, body);
  }
  if (endEl !== null) {
    // 上游：endEl.parent() 为 null 时重新查一次（DOM 可能已被 trimBefore 摘走）
    const attached: MaybeNode = parentOf(endEl) === null ? findByIdOrName(body, endId as string) : endEl;
    if (attached !== null) {
      trimAfter(attached, body);
    }
  }
  const hidden: AnyNode[] = selectElements(body, HIDDEN_STYLE_SELECTOR);
  for (let i: number = 0; i < hidden.length; i++) {
    removeNode(hidden[i]);
  }
}

function findFirstTag(root: MaybeNode, tagName: string): MaybeNode {
  if (root === null || root === undefined) return null;
  if (isElement(root) && nameOf(root) === tagName) return root;
  const kids: AnyNode[] = childrenOf(root);
  for (let i: number = 0; i < kids.length; i++) {
    const hit: MaybeNode = findFirstTag(kids[i], tagName);
    if (hit !== null) return hit;
  }
  return null;
}

/** 取子树第一个 body；没有就以文档 root 充当 body（C 类替身，见文件头第 1 条）。 */
export function findBodyOrRoot(doc: MaybeNode): MaybeNode {
  const body: MaybeNode = findFirstTag(doc, BODY_TAG);
  return body === null ? doc : body;
}

/** 剥掉文件开头的 XML 声明，让 DomBridge 走 HTML 解析（与上游 Jsoup.parse 同语义）。 */
function stripXmlDeclaration(raw: string): string {
  return raw.replace(XML_DECL_PREFIX_REGEX, "");
}

/**
 * 统一入口：按 fragment 截取一段 xhtml，返回未做排版的 xhtml 片段。
 *
 * 调用方（service/EpubBookParser.readChapterHtml）只认这个名字：
 *   * 正常路径：剥 XML 声明 → HTML 模式解析 → 取 body → DOM 级截取 → prettyPrint=false 序列化；
 *   * DOM 解析抛错：回落 EpubFragmentText.cutChapterBodyText（文本级替身）。
 * 找不到 body 的畸形文件走 root 充当 body（替身失效范围见文件头）。
 */
export function cutChapterBodyHtml(raw: string, startFragmentId: string | null, endFragmentId: string | null): string {
  if (raw.length === 0) return raw;
  try {
    const doc: MaybeNode = parseHtml(stripXmlDeclaration(raw));
    const body: MaybeNode = findBodyOrRoot(doc);
    if (body === null || body === undefined) {
      return cutChapterBodyText(raw, startFragmentId, endFragmentId);
    }
    cutChapterBody(body, startFragmentId, endFragmentId);
    return outerHtmlOf(body, NO_INDENT_SETTINGS);
  } catch {
    return cutChapterBodyText(raw, startFragmentId, endFragmentId);
  }
}

const ALLOWED_IMG_ATTRS: string[] = ['src', 'alt', 'width', 'height', 'class', 'style'];

/**
 * 上游 LocalBookSemanticHtml.sanitizeImage(img, preserveAppearance)（kt:125-138，M-3 补口）：
 * 只保留语义图片属性（白名单），丢事件处理器与布局 hack。
 * 本端 DomNode.attribs 是可写 Record：清空 = 换新 Record（ArkTS 不用 delete）。
 */
export function sanitizeImage(img: AnyNode, preserveAppearance: boolean = true): void {
  if (!preserveAppearance) {
    if (Object.keys(img.attribs).length > 1) {
      const src: string = attrOf(img, 'src');
      const cleared: Record<string, string> = {};
      cleared['src'] = src;
      img.attribs = cleared;
    }
    return;
  }
  const kept: string[][] = [];
  for (let i = 0; i < ALLOWED_IMG_ATTRS.length; i++) {
    const key: string = ALLOWED_IMG_ATTRS[i];
    const value: string = attrOf(img, key);
    if (value.length > 0) {
      kept.push([key, value]);
    }
  }
  const src: string = attrOf(img, 'src');
  const cleaned: Record<string, string> = {};
  if (src.length > 0) {
    cleaned['src'] = src;
  }
  for (let i = 0; i < kept.length; i++) {
    const pair: string[] = kept[i];
    if (pair[0] !== 'src') {
      cleaned[pair[0]] = pair[1];
    }
  }
  img.attribs = cleaned;
}
