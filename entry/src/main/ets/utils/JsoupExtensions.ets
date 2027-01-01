/**
 * 上游 utils/JsoupExtensions.kt（78 行）1:1 落地（B 档平台替身：org.jsoup DOM → 本地 lib/jsoup/Dom.ets 的 DomNode）。
 *
 * 逐项对应：
 *  - Element.textArray()（NodeTraversor 遍历 + appendNormalisedText + 块/br 换行 + trim(<= ' ') + splitNotBlank("\n")）
 *  - Element.findNS(tag, namespace) / Element.findNSPrefix(namespaceURI)
 *  - List<Element>.toElements()
 *  - private appendNormalisedText / preserveWhitespace / lastCharIsWhitespace
 *
 * 平台边界（known-deviations 四档「平台替身」）：
 *  - org.jsoup 在鸿蒙不可用 → 节点用本地 DomNode（htmlparser2/css-select 树，lib/jsoup/Dom.ets）；
 *    jsoup 的 Element/TextNode/CDataNode/Elements 对应 DomNode（type=tag|script|style|text|cdata|root）
 *    与 DomNode[]。本地 DomNode 无 isBlock 字段：按 jsoup Tag 语义（HTML 模式 BLOCK_TAGS、XML 模式全非块）
 *    在 isBlockNode 内计算（isXmlTree 判 XML 模式）。
 *  - Element.select("*|$tag") / select("[^xmlns:]") 在本地 css-select 无命名空间/属性前缀选择器：
 *    findNS / findNSPrefix 按等价规则自含 DFS（文档序、含自身与全部后代）实现，不另建 DOM。
 *  - Kotlin Char 级 trim { it <= ' ' } 保留；splitNotBlank 复用 utils/StringExtensions.ets#splitNotBlank。
 *  - 照抄上游 findNSPrefix 的 key.substring(6)：非 xmlns 前缀属性（key 长度 < 6）命中 namespaceURI 时抛
 *    StringIndexOutOfBoundsException（golden 钉住）。
 */
import { DomNode } from '../lib/jsoup/lib/DomBridge';
import {
  PRESERVE_WHITESPACE_TAGS,
  isBlockName,
  isXmlTree,
  nextSibling,
  parentOf,
} from '../lib/jsoup/Dom';
import { splitNotBlank } from './StringExtensions';

function isElementNode(node: DomNode | null): boolean {
  if (node === null || node === undefined) {
    return false;
  }
  return node.type === 'tag' || node.type === 'script' || node.type === 'style';
}

function isTextNode(node: DomNode | null): boolean {
  if (node === null || node === undefined) {
    return false;
  }
  return node.type === 'text' || node.type === 'cdata';
}

function isCdataNode(node: DomNode): boolean {
  return node.type === 'cdata';
}

function tagNameOf(node: DomNode): string {
  return node.name === undefined ? '' : String(node.name);
}

function attributesOf(node: DomNode): Record<string, string> {
  return node.attribs === undefined ? ({} as Record<string, string>) : node.attribs;
}

function childrenOfNode(node: DomNode): DomNode[] {
  return node.children === undefined ? [] : node.children;
}

function substringBefore(text: string, delimiter: string): string {
  const idx: number = text.indexOf(delimiter);
  return idx < 0 ? text : text.substring(0, idx);
}

function substringAfter(text: string, delimiter: string): string {
  const idx: number = text.indexOf(delimiter);
  return idx < 0 ? text : text.substring(idx + delimiter.length);
}

/** Kotlin String.trim { it <= ' ' }：去两端 code <= 0x20 的字符。 */
function trimLeSpace(text: string): string {
  let start: number = 0;
  let end: number = text.length;
  while (start < end && text.charCodeAt(start) <= 0x20) {
    start++;
  }
  while (end > start && text.charCodeAt(end - 1) <= 0x20) {
    end--;
  }
  return text.substring(start, end);
}

function isActuallyWhitespace(code: number): boolean {
  return code === 32 || code === 9 || code === 10 || code === 12 || code === 13 || code === 160;
}

function isInvisibleChar(code: number): boolean {
  return code === 8203 || code === 173;
}

/** 上游 lastCharIsWhitespace：只看最后一个字符是否为空格 ' '。 */
function lastCharIsWhitespace(sb: string): boolean {
  return sb.length > 0 && sb.charAt(sb.length - 1) === ' ';
}

/** jsoup StringUtil.appendNormalisedWhitespace 的逐字对应。 */
function appendNormalisedWhitespace(accum: string, str: string, stripLeading: boolean): string {
  let out: string = accum;
  let lastWasWhite: boolean = false;
  let reachedNonWhite: boolean = false;
  let i: number = 0;
  while (i < str.length) {
    const code: number = str.codePointAt(i) as number;
    const width: number = code > 0xffff ? 2 : 1;
    if (isActuallyWhitespace(code)) {
      if ((stripLeading && !reachedNonWhite) || lastWasWhite) {
        i += width;
        continue;
      }
      out += ' ';
      lastWasWhite = true;
    } else if (!isInvisibleChar(code)) {
      out += String.fromCodePoint(code);
      lastWasWhite = false;
      reachedNonWhite = true;
    }
    i += width;
  }
  return out;
}

/** 上游 private fun preserveWhitespace(node: Node?)：本元素及至多 5 层祖先（do-while i<6）。 */
function preserveWhitespace(node: DomNode | null): boolean {
  if (node !== null && node !== undefined && isElementNode(node)) {
    let el: DomNode | null = node;
    let i: number = 0;
    do {
      if (el === null || el === undefined) {
        break;
      }
      if (!isXmlTree(el) && PRESERVE_WHITESPACE_TAGS.has(tagNameOf(el))) {
        return true;
      }
      el = el.parent;
      i++;
    } while (i < 6 && el !== null && el !== undefined);
  }
  return false;
}

/** 上游 private fun appendNormalisedText(sb, textNode)。 */
function appendNormalisedText(accum: string, textNode: DomNode): string {
  const text: string = textNode.data === undefined ? '' : String(textNode.data);
  if (preserveWhitespace(parentOf(textNode)) || isCdataNode(textNode)) {
    return accum + text;
  }
  return appendNormalisedWhitespace(accum, text, lastCharIsWhitespace(accum));
}

/** 上游 Element.isBlock：HTML 模式的块级标签；XML 模式（jsoup xmlParser）所有标签均非块。 */
function isBlockNode(node: DomNode): boolean {
  return isElementNode(node) && !isXmlTree(node) && isBlockName(tagNameOf(node));
}

/** 上游 Element.textArray()：按 NodeVisitor(head/tail) 规则拼文本 → trim(<= ' ') → splitNotBlank("\n")。 */
export function textArray(element: DomNode): string[] {
  let sb: string = '';
  const visit = (node: DomNode): void => {
    if (isTextNode(node)) {
      sb = appendNormalisedText(sb, node);
    } else if (isElementNode(node)) {
      if (sb.length > 0 && (isBlockNode(node) || tagNameOf(node) === 'br')
        && !lastCharIsWhitespace(sb)) {
        sb += '\n';
      }
    }
    const children: DomNode[] = childrenOfNode(node);
    for (let i = 0; i < children.length; i++) {
      visit(children[i]);
    }
    if (isElementNode(node)) {
      const next: DomNode | null = nextSibling(node);
      if (isBlockNode(node) && next !== null && next !== undefined && isTextNode(next)
        && !lastCharIsWhitespace(sb)) {
        sb += '\n';
      }
    }
  };
  visit(element);
  const text: string = trimLeSpace(sb);
  return splitNotBlank(text, '\n');
}

/**
 * 上游 Element.findNS(tag, namespace)：select("*|$tag")（任意命名空间下 localName=tag，含自身）
 * 再按 namespace.contains(tagName().substringBefore(":")) 过滤。
 */
export function findNS(element: DomNode, tag: string, namespace: Set<string>): DomNode[] {
  const out: DomNode[] = [];
  const visit = (node: DomNode): void => {
    if (isElementNode(node)) {
      const name: string = tagNameOf(node);
      if (substringAfter(name, ':') === tag && namespace.has(substringBefore(name, ':'))) {
        out.push(node);
      }
    }
    const children: DomNode[] = childrenOfNode(node);
    for (let i = 0; i < children.length; i++) {
      visit(children[i]);
    }
  };
  visit(element);
  return out;
}

/**
 * 上游 Element.findNSPrefix(namespaceURI)：select("[^xmlns:]") 的元素（具有 xmlns: 前缀属性）上
 * 遍历全部属性，值等于 namespaceURI 的取 key.substring(6) 收进 HashSet。
 */
export function findNSPrefix(element: DomNode, namespaceURI: string): Set<string> {
  const out: Set<string> = new Set<string>();
  const visit = (node: DomNode): void => {
    if (isElementNode(node)) {
      const attribs: Record<string, string> = attributesOf(node);
      const keys: string[] = Object.keys(attribs);
      let hasXmlnsPrefix: boolean = false;
      for (let i = 0; i < keys.length; i++) {
        if (keys[i].startsWith('xmlns:')) {
          hasXmlnsPrefix = true;
          break;
        }
      }
      if (hasXmlnsPrefix) {
        for (let i = 0; i < keys.length; i++) {
          const key: string = keys[i];
          if (attribs[key] === namespaceURI) {
            if (key.length < 6) {
              // 上游 key.substring(6) 在 key 长度 < 6 时抛 StringIndexOutOfBoundsException（照抄）
              throw new RangeError('StringIndexOutOfBoundsException: Range [6, ' + key.length
                + ') out of bounds for length ' + key.length);
            }
            out.add(key.substring(6));
          }
        }
      }
    }
    const children: DomNode[] = childrenOfNode(node);
    for (let i = 0; i < children.length; i++) {
      visit(children[i]);
    }
  };
  visit(element);
  return out;
}

/** 上游 List<Element>.toElements() = Elements(this)（拆名自由函数；返回拷贝）。 */
export function toElements(elements: DomNode[]): DomNode[] {
  return elements.slice();
}
