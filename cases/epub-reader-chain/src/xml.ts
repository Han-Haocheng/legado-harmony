// Mini XML DOM parser for replay side only (NOT in store-only; adapt-arkts never scans this file).
// 平台替身：TS 复算侧对 JDK 命名空间感知 DOM 的最小等价实现；只覆盖本案 harness 输入的 XML 子集。

export class XmlAttr {
  name: string;
  localName: string;
  prefix: string | null;
  namespaceURI: string | null;
  value: string;

  constructor(name: string, localName: string, prefix: string | null, namespaceURI: string | null, value: string) {
    this.name = name;
    this.localName = localName;
    this.prefix = prefix;
    this.namespaceURI = namespaceURI;
    this.value = value;
  }

  getName(): string {
    return this.name;
  }

  getLocalName(): string {
    return this.localName;
  }

  getNodeValue(): string {
    return this.value;
  }

  getValue(): string {
    return this.value;
  }
}

export class XmlNamedNodeMap {
  private items: XmlAttr[];

  constructor(items: XmlAttr[]) {
    this.items = items;
  }

  getNamedItem(name: string): XmlAttr | null {
    for (const attr of this.items) {
      if (attr.name === name) {
        return attr;
      }
    }
    return null;
  }

  getLength(): number {
    return this.items.length;
  }

  attrAt(index: number): XmlAttr | null {
    return index >= 0 && index < this.items.length ? this.items[index] : null;
  }
}

export class XmlNodeList {
  private items: XmlNode[];

  constructor(items: XmlNode[]) {
    this.items = items;
  }

  getLength(): number {
    return this.items.length;
  }

  nodeAt(index: number): XmlNode | null {
    return index >= 0 && index < this.items.length ? this.items[index] : null;
  }
}

export class XmlNode {
  static readonly ELEMENT_NODE: number = 1;
  static readonly TEXT_NODE: number = 3;
  static readonly DOCUMENT_NODE: number = 9;

  nodeType: number;
  ownerDocument: XmlDocument | null;
  parentNode: XmlNode | null;

  constructor(nodeType: number, ownerDocument: XmlDocument | null) {
    this.nodeType = nodeType;
    this.ownerDocument = ownerDocument;
    this.parentNode = null;
  }

  getNodeType(): number {
    return this.nodeType;
  }

  getNodeName(): string {
    return "";
  }

  getParentNode(): XmlNode | null {
    return this.parentNode;
  }

  getOwnerDocument(): XmlDocument | null {
    return this.ownerDocument;
  }

  getChildNodes(): XmlNodeList {
    return new XmlNodeList([]);
  }

  getTextContent(): string {
    return "";
  }
}

export class XmlText extends XmlNode {
  data: string;

  constructor(data: string, ownerDocument: XmlDocument | null) {
    super(3, ownerDocument);
    this.data = data;
  }

  getData(): string {
    return this.data;
  }

  getNodeName(): string {
    return "#text";
  }

  getTextContent(): string {
    return this.data;
  }

  cloneNode(): XmlNode {
    const copy = new XmlText(this.data, this.ownerDocument);
    copy.parentNode = this.parentNode;
    return copy;
  }
}

export class XmlCdata extends XmlNode {
  data: string;

  constructor(data: string, ownerDocument: XmlDocument | null) {
    super(4, ownerDocument);
    this.data = data;
  }

  getData(): string {
    return this.data;
  }

  getNodeName(): string {
    return "#cdata-section";
  }

  getTextContent(): string {
    return this.data;
  }
}

export class XmlElement extends XmlNode {
  tagName: string;
  localName: string;
  prefix: string | null;
  namespaceURI: string | null;
  private attributes: XmlAttr[];
  private children: XmlNode[];
  private nsMap: Map<string, string>;

  constructor(tagName: string, localName: string, prefix: string | null, namespaceURI: string | null, ownerDocument: XmlDocument | null, nsMap: Map<string, string>) {
    super(1, ownerDocument);
    this.tagName = tagName;
    this.localName = localName;
    this.prefix = prefix;
    this.namespaceURI = namespaceURI;
    this.attributes = [];
    this.children = [];
    this.nsMap = nsMap;
  }

  getNodeName(): string {
    return this.tagName;
  }

  getTagName(): string {
    return this.tagName;
  }

  getLocalName(): string {
    return this.localName;
  }

  getPrefix(): string | null {
    return this.prefix;
  }

  getNamespaceURI(): string | null {
    return this.namespaceURI;
  }

  appendChild(node: XmlNode): void {
    node.parentNode = this;
    this.children.push(node);
  }

  getChildNodes(): XmlNodeList {
    return new XmlNodeList(this.children);
  }

  addAttr(attr: XmlAttr): void {
    this.attributes.push(attr);
  }

  getAttributes(): XmlNamedNodeMap {
    return new XmlNamedNodeMap(this.attributes);
  }

  getAttribute(name: string): string {
    for (const attr of this.attributes) {
      if (attr.name === name) {
        return attr.value;
      }
    }
    return "";
  }

  getAttributeNS(namespace: string | null, localName: string): string {
    for (const attr of this.attributes) {
      if (attr.namespaceURI === namespace && attr.localName === localName) {
        return attr.value;
      }
    }
    return "";
  }

  setAttribute(name: string, value: string): void {
    for (const attr of this.attributes) {
      if (attr.name === name) {
        attr.value = value;
        return;
      }
    }
    this.attributes.push(new XmlAttr(name, name, null, null, value));
  }

  cloneNode(deep: boolean): XmlNode {
    const copy = new XmlElement(this.tagName, this.localName, this.prefix, this.namespaceURI, this.ownerDocument, this.nsMap);
    for (const attr of this.attributes) {
      copy.attributes.push(new XmlAttr(attr.name, attr.localName, attr.prefix, attr.namespaceURI, attr.value));
    }
    if (deep) {
      for (const child of this.children) {
        if (child instanceof XmlElement) {
          copy.appendChild(child.cloneNode(true));
        } else if (child instanceof XmlText) {
          copy.appendChild(child.cloneNode());
        }
      }
    }
    return copy;
  }

  getElementsByTagName(name: string): XmlNodeList {
    const out: XmlNode[] = [];
    collectByTagName(this, name, out);
    return new XmlNodeList(out);
  }

  getElementsByTagNameNS(namespace: string | null, localName: string): XmlNodeList {
    const out: XmlNode[] = [];
    collectByTagNameNS(this, namespace, localName, out);
    return new XmlNodeList(out);
  }

  getTextContent(): string {
    const out: string[] = [];
    collectText(this, out);
    return out.join("");
  }
}

function collectByTagName(parent: XmlNode, name: string, out: XmlNode[]): void {
  const childNodes = parent.getChildNodes();
  for (let i = 0; i < childNodes.getLength(); i++) {
    const node = childNodes.nodeAt(i);
    if (node === null || !(node instanceof XmlElement)) {
      continue;
    }
    if (name === "*" || node.tagName === name) {
      out.push(node);
    }
    collectByTagName(node, name, out);
  }
}

function collectByTagNameNS(parent: XmlNode, namespace: string | null, localName: string, out: XmlNode[]): void {
  const childNodes = parent.getChildNodes();
  for (let i = 0; i < childNodes.getLength(); i++) {
    const node = childNodes.nodeAt(i);
    if (node === null || !(node instanceof XmlElement)) {
      continue;
    }
    const nsOk: boolean = namespace === "*" || node.namespaceURI === namespace;
    const localOk: boolean = localName === "*" || node.localName === localName;
    if (nsOk && localOk) {
      out.push(node);
    }
    collectByTagNameNS(node, namespace, localName, out);
  }
}

function collectText(node: XmlNode, out: string[]): void {
  if (node instanceof XmlText) {
    out.push(node.data);
    return;
  }
  if (node instanceof XmlCdata) {
    out.push(node.data);
    return;
  }
  const childNodes = node.getChildNodes();
  for (let i = 0; i < childNodes.getLength(); i++) {
    const child = childNodes.nodeAt(i);
    if (child !== null) {
      collectText(child, out);
    }
  }
}

export class XmlDocument extends XmlNode {
  documentElement: XmlElement | null;

  constructor() {
    super(9, null);
    this.documentElement = null;
  }

  getNodeName(): string {
    return "#document";
  }

  getDocumentElement(): XmlElement | null {
    return this.documentElement;
  }

  createElement(tagName: string): XmlElement {
    const idx: number = tagName.indexOf(":");
    const prefix: string | null = idx > 0 ? tagName.substring(0, idx) : null;
    const local: string = idx > 0 ? tagName.substring(idx + 1) : tagName;
    return new XmlElement(tagName, local, prefix, null, this, new Map<string, string>());
  }

  getElementsByTagName(name: string): XmlNodeList {
    const out: XmlNode[] = [];
    if (this.documentElement !== null) {
      if (name === "*" || this.documentElement.tagName === name) {
        out.push(this.documentElement);
      }
      collectByTagName(this.documentElement, name, out);
    }
    return new XmlNodeList(out);
  }

  getElementsByTagNameNS(namespace: string | null, localName: string): XmlNodeList {
    const out: XmlNode[] = [];
    if (this.documentElement !== null) {
      const nsOk: boolean = namespace === "*" || this.documentElement.namespaceURI === namespace;
      const localOk: boolean = localName === "*" || this.documentElement.localName === localName;
      if (nsOk && localOk) {
        out.push(this.documentElement);
      }
      collectByTagNameNS(this.documentElement, namespace, localName, out);
    }
    return new XmlNodeList(out);
  }
}

function decodeEntities(text: string): string {
  let out: string = "";
  let i: number = 0;
  while (i < text.length) {
    const ch: string = text.charAt(i);
    if (ch !== "&") {
      out += ch;
      i++;
      continue;
    }
    const semi: number = text.indexOf(";", i);
    if (semi < 0) {
      out += ch;
      i++;
      continue;
    }
    const body: string = text.substring(i + 1, semi);
    let decoded: string | null = null;
    if (body === "amp") decoded = "&";
    else if (body === "lt") decoded = "<";
    else if (body === "gt") decoded = ">";
    else if (body === "quot") decoded = "\"";
    else if (body === "apos") decoded = "'";
    else if (body.length > 1 && body.charAt(0) === "#") {
      let code: number = -1;
      if (body.charAt(1) === "x" || body.charAt(1) === "X") {
        code = parseInt(body.substring(2), 16);
      } else {
        code = parseInt(body.substring(1), 10);
      }
      if (!isNaN(code)) decoded = String.fromCodePoint(code);
    }
    if (decoded === null) {
      out += "&" + body + ";";
    } else {
      out += decoded;
    }
    i = semi + 1;
  }
  return out;
}

class XmlParser {
  src: string;
  pos: number;
  doc: XmlDocument;
  stack: XmlElement[];
  nsStack: Map<string, string>[];

  constructor(src: string) {
    this.src = src;
    this.pos = 0;
    this.doc = new XmlDocument();
    this.stack = [];
    this.nsStack = [new Map<string, string>()];
  }

  parse(): XmlDocument {
    while (this.pos < this.src.length) {
      if (this.src.charAt(this.pos) === "<") {
        this.parseMarkup();
      } else {
        this.parseText();
      }
    }
    if (this.stack.length !== 0) {
      throw new Error("XML: unclosed element '" + this.stack[this.stack.length - 1].tagName + "'");
    }
    if (this.doc.documentElement === null) {
      throw new Error("XML: no document element");
    }
    return this.doc;
  }

  private currentParent(): XmlNode {
    if (this.stack.length === 0) {
      return this.doc;
    }
    return this.stack[this.stack.length - 1];
  }

  private appendNode(node: XmlNode): void {
    if (this.stack.length === 0) {
      if (node instanceof XmlElement) {
        if (this.doc.documentElement !== null) {
          throw new Error("XML: multiple root elements");
        }
        this.doc.documentElement = node;
        node.parentNode = this.doc;
      }
      return;
    }
    this.stack[this.stack.length - 1].appendChild(node);
  }

  private parseText(): void {
    const next: number = this.src.indexOf("<", this.pos);
    const end: number = next < 0 ? this.src.length : next;
    if (this.stack.length > 0) {
      const raw: string = this.src.substring(this.pos, end);
      const text: string = decodeEntities(raw);
      if (text.length > 0) {
        const parent = this.stack[this.stack.length - 1];
        const childNodes = parent.getChildNodes();
        const last = childNodes.getLength() > 0 ? childNodes.nodeAt(childNodes.getLength() - 1) : null;
        if (last instanceof XmlText) {
          last.data += text;
        } else {
          this.appendNode(new XmlText(text, this.doc));
        }
      }
    }
    this.pos = end;
  }

  private parseMarkup(): void {
    if (this.src.startsWith("<!--", this.pos)) {
      const end: number = this.src.indexOf("-->", this.pos + 4);
      if (end < 0) throw new Error("XML: unterminated comment");
      this.pos = end + 3;
      return;
    }
    if (this.src.startsWith("<![CDATA[", this.pos)) {
      const end: number = this.src.indexOf("]]>", this.pos + 9);
      if (end < 0) throw new Error("XML: unterminated CDATA");
      const data: string = this.src.substring(this.pos + 9, end);
      if (this.stack.length > 0 && data.length > 0) {
        this.appendNode(new XmlCdata(data, this.doc));
      }
      this.pos = end + 3;
      return;
    }
    if (this.src.startsWith("<?", this.pos)) {
      const end: number = this.src.indexOf("?>", this.pos + 2);
      if (end < 0) throw new Error("XML: unterminated PI");
      this.pos = end + 2;
      return;
    }
    if (this.src.startsWith("<!DOCTYPE", this.pos)) {
      let depth: number = 0;
      let i: number = this.pos + 9;
      while (i < this.src.length) {
        const c: string = this.src.charAt(i);
        if (c === "[") depth++;
        else if (c === "]") depth--;
        else if (c === ">" && depth <= 0) {
          this.pos = i + 1;
          return;
        }
        i++;
      }
      throw new Error("XML: unterminated DOCTYPE");
    }
    if (this.src.startsWith("</", this.pos)) {
      const end: number = this.src.indexOf(">", this.pos + 2);
      const name: string = this.src.substring(this.pos + 2, end).trim();
      const top = this.stack.pop();
      if (top === undefined || top.tagName !== name) {
        throw new Error("XML: mismatched end tag </" + name + ">");
      }
      this.nsStack.pop();
      this.pos = end + 1;
      return;
    }
    this.parseStartTag();
  }

  private parseStartTag(): void {
    let i: number = this.pos + 1;
    let nameEnd: number = i;
    while (nameEnd < this.src.length && !isXmlSpace(this.src.charAt(nameEnd)) && this.src.charAt(nameEnd) !== ">" && this.src.charAt(nameEnd) !== "/") {
      nameEnd++;
    }
    const qname: string = this.src.substring(i, nameEnd);
    const rawAttrs: string[][] = [];
    i = nameEnd;
    let selfClosing: boolean = false;
    while (i < this.src.length) {
      while (i < this.src.length && isXmlSpace(this.src.charAt(i))) i++;
      if (this.src.charAt(i) === ">") {
        i++;
        break;
      }
      if (this.src.charAt(i) === "/" && this.src.charAt(i + 1) === ">") {
        selfClosing = true;
        i += 2;
        break;
      }
      let aStart: number = i;
      while (i < this.src.length && this.src.charAt(i) !== "=" && !isXmlSpace(this.src.charAt(i))) i++;
      const aName: string = this.src.substring(aStart, i);
      while (i < this.src.length && isXmlSpace(this.src.charAt(i))) i++;
      if (this.src.charAt(i) !== "=") throw new Error("XML: expected '=' after attr " + aName);
      i++;
      while (i < this.src.length && isXmlSpace(this.src.charAt(i))) i++;
      const quote: string = this.src.charAt(i);
      if (quote !== "\"" && quote !== "'") throw new Error("XML: expected quote for attr " + aName);
      i++;
      const vEnd: number = this.src.indexOf(quote, i);
      if (vEnd < 0) throw new Error("XML: unterminated attr value");
      const aValue: string = decodeEntities(this.src.substring(i, vEnd));
      rawAttrs.push([aName, aValue]);
      i = vEnd + 1;
    }
    this.pos = i;

    const parentNs: Map<string, string> = this.nsStack[this.nsStack.length - 1];
    const nsMap: Map<string, string> = new Map<string, string>();
    parentNs.forEach((value: string, key: string) => { nsMap.set(key, value); });
    for (const pair of rawAttrs) {
      if (pair[0] === "xmlns") {
        nsMap.set("", pair[1]);
      } else if (pair[0].startsWith("xmlns:")) {
        nsMap.set(pair[0].substring(6), pair[1]);
      }
    }
    const qIdx: number = qname.indexOf(":");
    const prefix: string | null = qIdx > 0 ? qname.substring(0, qIdx) : null;
    const localName: string = qIdx > 0 ? qname.substring(qIdx + 1) : qname;
    let namespaceURI: string | null = null;
    if (prefix === null) {
      const def = nsMap.get("");
      namespaceURI = def === undefined ? null : def;
    } else {
      const bound = nsMap.get(prefix);
      namespaceURI = bound === undefined ? null : bound;
    }
    const el = new XmlElement(qname, localName, prefix, namespaceURI, this.doc, nsMap);
    for (const pair of rawAttrs) {
      const aName: string = pair[0];
      const aValue: string = pair[1];
      if (aName === "xmlns" || aName.startsWith("xmlns:")) {
        const local: string = aName === "xmlns" ? "xmlns" : aName.substring(6);
        const declPrefix: string | null = aName === "xmlns" ? null : "xmlns";
        el.addAttr(new XmlAttr(aName, local, declPrefix, "http://www.w3.org/2000/xmlns/", aValue));
        continue;
      }
      const aIdx: number = aName.indexOf(":");
      const aPrefix: string | null = aIdx > 0 ? aName.substring(0, aIdx) : null;
      const aLocal: string = aIdx > 0 ? aName.substring(aIdx + 1) : aName;
      let aNs: string | null = null;
      if (aPrefix !== null) {
        const bound = nsMap.get(aPrefix);
        aNs = bound === undefined ? null : bound;
      }
      el.addAttr(new XmlAttr(aName, aLocal, aPrefix, aNs, aValue));
    }
    this.appendNode(el);
    if (!selfClosing) {
      this.stack.push(el);
      this.nsStack.push(nsMap);
    }
  }
}

function isXmlSpace(c: string): boolean {
  return c === " " || c === "\t" || c === "\n" || c === "\r";
}

export function parseXml(xml: string): XmlDocument {
  return new XmlParser(xml).parse();
}
