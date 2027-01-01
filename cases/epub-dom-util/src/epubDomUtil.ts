// 转写自 modules/book/src/main/java/me/ag2s/epublib/epub/DOMUtil.java（178 行全量）
// + util/StringUtil.java 被消费面（isEmpty/isNotBlank，全量面见 cases/epub-string-util）。
// DOM 接口由 replay 侧平台替身（src/xml.ts，命名空间感知最小实现）提供；store-only 不含实现。

/** util/StringUtil.java 被 DOMUtil 消费的两个静态方法（isEmpty/isNotBlank）。 */
export class StringUtil {
  static isEmpty(text: string | null): boolean {
    return text === null || text === undefined || text.length === 0;
  }

  static isNotBlank(text: string | null): boolean {
    return !StringUtil.isBlank(text);
  }

  static isBlank(text: string | null): boolean {
    if (StringUtil.isEmpty(text)) {
      return true;
    }
    const s: string = text as string;
    for (let i: number = 0; i < s.length; i++) {
      const c: number = s.charCodeAt(i);
      const isWs: boolean =
        (c === 0x09) || (c === 0x0a) || (c === 0x0b) || (c === 0x0c) || (c === 0x0d) ||
        (c >= 0x1c && c <= 0x1f) ||
        (c === 0x20) || (c === 0x1680) ||
        (c >= 0x2000 && c <= 0x2006) || (c >= 0x2008 && c <= 0x200a) ||
        (c === 0x2028) || (c === 0x2029) || (c === 0x205f) || (c === 0x3000);
      if (!isWs) {
        return false;
      }
    }
    return true;
  }
}

/** org.w3c.dom 最小接口面（上游 DOMUtil / 读包链实际调用的方法）。 */
export interface DomNodeList {
  getLength(): number;
  nodeAt(index: number): DomNode | null;
}

export interface DomAttr {
  getNodeValue(): string;
}

export interface DomNamedNodeMap {
  getNamedItem(name: string): DomAttr | null;
  getLength(): number;
}

export interface DomNode {
  getNodeType(): number;
  getChildNodes(): DomNodeList;
  getTextContent(): string;
}

export interface DomText extends DomNode {
  getData(): string;
}

export interface DomElement extends DomNode {
  getLocalName(): string;
  getTagName(): string;
  getAttribute(name: string): string;
  getAttributeNS(namespace: string, localName: string): string;
  getAttributes(): DomNamedNodeMap;
  getOwnerDocument(): DomDocument | null;
  getElementsByTagName(name: string): DomNodeList;
  getElementsByTagNameNS(namespace: string, localName: string): DomNodeList;
}

export interface DomDocument extends DomNode {
  getDocumentElement(): DomElement | null;
  getElementsByTagName(name: string): DomNodeList;
  getElementsByTagNameNS(namespace: string, localName: string): DomNodeList;
}

const TEXT_NODE: number = 3;

function equalsIgnoreCase(a: string, b: string): boolean {
  return a.toLowerCase() === b.toLowerCase();
}

/** epub/DOMUtil.java 1:1（类名、方法名、参数与分支逐条对齐）。 */
export class DOMUtil {
  /** 先 getAttributeNS，空则回落 getAttribute(不带命名空间)。 */
  static getAttribute(element: DomElement, namespace: string, attribute: string): string {
    let result: string = element.getAttributeNS(namespace, attribute);
    if (StringUtil.isEmpty(result)) {
      result = element.getAttribute(attribute);
    }
    return result;
  }

  /** 某父元素下指定命名空间+标签名的全部后代元素，取其直接文本子节点（trim）。 */
  static getElementsTextChild(parentElement: DomElement, namespace: string, tagName: string): string[] {
    const elements: DomNodeList = parentElement.getElementsByTagNameNS(namespace, tagName);
    const result: string[] = [];
    for (let i: number = 0; i < elements.getLength(); i++) {
      result.push(DOMUtil.getTextChildrenContent(elements.nodeAt(i) as DomElement) as string);
    }
    return result;
  }

  /** 找第一个 findAttribute 忽略大小写等于 findAttributeValue 且 resultAttribute 非空白的元素。 */
  static getFindAttributeValue(
    document: DomDocument,
    namespace: string,
    elementName: string,
    findAttributeName: string,
    findAttributeValue: string,
    resultAttributeName: string,
  ): string | null {
    const metaTags: DomNodeList = document.getElementsByTagNameNS(namespace, elementName);
    for (let i: number = 0; i < metaTags.getLength(); i++) {
      const metaElement: DomElement = metaTags.nodeAt(i) as DomElement;
      if (
        equalsIgnoreCase(findAttributeValue, metaElement.getAttribute(findAttributeName))
        && StringUtil.isNotBlank(metaElement.getAttribute(resultAttributeName))
      ) {
        return metaElement.getAttribute(resultAttributeName);
      }
    }
    return null;
  }

  /** 命名空间优先，回退无命名空间标签名；两路都空返回 null（Element/Document 两重载合并为一实现）。 */
  static getElementsByTagNameNS(parentElement: DomElement | DomDocument, namespace: string, tagName: string): DomNodeList | null {
    let nodes: DomNodeList = parentElement.getElementsByTagNameNS(namespace, tagName);
    if (nodes.getLength() !== 0) {
      return nodes;
    }
    nodes = parentElement.getElementsByTagName(tagName);
    if (nodes.getLength() === 0) {
      return null;
    }
    return nodes;
  }

  /** 取第一个匹配元素（同上的命名空间回退），无则 null。 */
  static getFirstElementByTagNameNS(parentElement: DomElement, namespace: string, tagName: string): DomElement | null {
    let nodes: DomNodeList = parentElement.getElementsByTagNameNS(namespace, tagName);
    if (nodes.getLength() !== 0) {
      return nodes.nodeAt(0) as DomElement;
    }
    nodes = parentElement.getElementsByTagName(tagName);
    if (nodes.getLength() === 0) {
      return null;
    }
    return nodes.nodeAt(0) as DomElement;
  }

  /** 所有直接 TEXT 子节点拼接后 trim（null 入参返回 null）。 */
  static getTextChildrenContent(parentElement: DomElement | null): string | null {
    if (parentElement === null) {
      return null;
    }
    let result: string = "";
    const childNodes: DomNodeList = parentElement.getChildNodes();
    for (let i: number = 0; i < childNodes.getLength(); i++) {
      const node: DomNode | null = childNodes.nodeAt(i);
      if (node === null || node.getNodeType() !== TEXT_NODE) {
        continue;
      }
      result += (node as DomText).getData();
    }
    // Java String.trim() 去掉 <= U+0020 的两端字符；输入为 ASCII 空白，与 JS trim() 等价（README 已登记）。
    return result.trim();
  }
}
