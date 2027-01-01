// 转写自 modules/book/src/main/java/me/ag2s/epublib/epub/NCXDocumentV2.java + NCXDocumentV3.java（读面）。
// 写面（write/createNCXResource 族）按切片范围裁掉（见 README「转写面」）；写链在后续写出批覆盖。
import { DOMUtil } from "./epubDomUtil.ts";
import type { DomDocument, DomElement, DomNode, DomNodeList } from "./epubDomUtil.ts";
import { ResourceUtil } from "./epubResourceUtil.ts";
import { TableOfContents, TOCReference, substringBefore, substringBeforeLast, isNotBlank } from "./epubDomain.ts";
import type { EpubBook, Resource } from "./epubDomain.ts";
import type { EpubReaderRef } from "./epubPackageDocReaderTypes.ts";

const NAMESPACE_NCX: string = "http://www.daisy.org/z3986/2005/ncx/";
const NCX_PREFIX: string = "ncx";
const NCX_ITEM_ID: string = "ncx";
const DEFAULT_NCX_HREF: string = "toc.ncx";
const PREFIX_DTB: string = "dtb";
const NCX_TAGS = {
  ncx: "ncx", meta: "meta", navPoint: "navPoint", navMap: "navMap", navLabel: "navLabel",
  content: "content", text: "text", docTitle: "docTitle", docAuthor: "docAuthor", head: "head",
};
const NCX_ATTRIBUTES = { src: "src", name: "name", content: "content", id: "id", playOrder: "playOrder", clazz: "class", version: "version" };
const NCX_ATTRIBUTE_VALUES = { chapter: "chapter", version: "2005-1" };

function substringAfter(text: string, separator: string): string {
  if (text === null || text.length === 0) {
    return text;
  }
  const cPos: number = text.indexOf(separator);
  if (cPos < 0) {
    return "";
  }
  return text.substring(cPos + 1);
}

/** Java String.split("/") 等价（丢弃尾部空串，limit=0 语义）。 */
function splitSlash(path: string): string[] {
  const raw: string[] = path.split("/");
  while (raw.length > 0 && raw[raw.length - 1] === "") {
    raw.pop();
  }
  return raw;
}

/** java StringUtil.collapsePathDots 逐行转写。 */
function collapsePathDots(path: string): string {
  const parts: string[] = splitSlash(path);
  for (let i: number = 0; i < parts.length - 1; i++) {
    const currentDir: string = parts[i];
    if (currentDir.length === 0 || currentDir === ".") {
      parts.splice(i, 1);
      i -= 1;
    } else if (currentDir === "..") {
      parts.splice(i - 1, 1);
      parts.splice(i - 1, 1);
      i -= 2;
    }
  }
  let result: string = "";
  if (path.startsWith("/")) {
    result += "/";
  }
  for (let i: number = 0; i < parts.length; i++) {
    result += parts[i];
    if (i < parts.length - 1) {
      result += "/";
    }
  }
  return result;
}

function hexUpper(digit: number): string {
  return "0123456789ABCDEF".charAt(digit);
}

function utf8Decode(bytes: number[]): string {
  let out: string = "";
  let i: number = 0;
  while (i < bytes.length) {
    const b0: number = bytes[i];
    if (b0 < 0x80) {
      out += String.fromCharCode(b0);
      i += 1;
      continue;
    }
    let cp: number = 0xfffd;
    let len: number = 1;
    if (b0 >= 0xc0 && b0 < 0xe0 && i + 1 < bytes.length) {
      len = 2;
      cp = ((b0 & 0x1f) << 6) | (bytes[i + 1] & 0x3f);
    } else if (b0 >= 0xe0 && b0 < 0xf0 && i + 2 < bytes.length) {
      len = 3;
      cp = ((b0 & 0x0f) << 12) | ((bytes[i + 1] & 0x3f) << 6) | (bytes[i + 2] & 0x3f);
    } else if (b0 >= 0xf0 && b0 < 0xf8 && i + 3 < bytes.length) {
      len = 4;
      cp = ((b0 & 0x07) << 18) | ((bytes[i + 1] & 0x3f) << 12) | ((bytes[i + 2] & 0x3f) << 6) | (bytes[i + 3] & 0x3f);
    }
    out += String.fromCodePoint(cp);
    i += len;
  }
  return out;
}

/** java.net.URLDecoder.decode(s, "UTF-8") 等价助手。 */
function urlDecode(s: string): string {
  let out: string = "";
  let i: number = 0;
  while (i < s.length) {
    const c: string = s.charAt(i);
    if (c === "+") {
      out += " ";
      i += 1;
      continue;
    }
    if (c === "%" && i + 2 < s.length) {
      const bytes: number[] = [];
      let j: number = i;
      while (j + 2 < s.length && s.charAt(j) === "%") {
        const val: number = parseInt(s.substring(j + 1, j + 3), 16);
        if (isNaN(val)) {
          break;
        }
        bytes.push(val);
        j += 3;
      }
      if (bytes.length > 0) {
        out += utf8Decode(bytes);
        i = j;
        continue;
      }
    }
    out += c;
    i += 1;
  }
  return out;
}

/** EPUB2 NCX 目录读取（读面 1:1；写面裁剪）。 */
export class NCXDocumentV2 {
  static readonly NAMESPACE_NCX: string = NAMESPACE_NCX;
  static readonly PREFIX_NCX: string = NCX_PREFIX;
  static readonly NCX_ITEM_ID: string = NCX_ITEM_ID;
  static readonly DEFAULT_NCX_HREF: string = DEFAULT_NCX_HREF;
  static readonly PREFIX_DTB: string = PREFIX_DTB;

  static read(book: EpubBook, epubReader: EpubReaderRef | null): Resource | null {
    let ncxResource: Resource | null = null;
    if (book.getSpine().getTocResource() === null) {
      return null;
    }
    try {
      ncxResource = book.getSpine().getTocResource();
      if (ncxResource === null) {
        return null;
      }
      const ncxDocument: DomDocument | null = ResourceUtil.getAsDocument(ncxResource);
      if (ncxDocument === null) {
        return null;
      }
      const navMapElement: DomElement | null = DOMUtil.getFirstElementByTagNameNS(
        ncxDocument.getDocumentElement() as DomElement, NAMESPACE_NCX, NCX_TAGS.navMap);
      if (navMapElement === null) {
        return null;
      }
      const tableOfContents: TableOfContents = new TableOfContents(
        NCXDocumentV2.readTOCReferences(navMapElement.getChildNodes(), book));
      book.setTableOfContents(tableOfContents);
    } catch (e) {
      // 上游 catch Exception 后仍返回 ncxResource（TOC 不更新）。
    }
    return ncxResource;
  }

  static readTOCReferences(navpoints: DomNodeList | null, book: EpubBook): TOCReference[] {
    if (navpoints === null) {
      return [];
    }
    const result: TOCReference[] = [];
    for (let i: number = 0; i < navpoints.getLength(); i++) {
      const node: DomNode | null = navpoints.nodeAt(i);
      if (node === null || node.getNodeType() !== 1) {
        continue;
      }
      const element: DomElement = node as DomElement;
      if (element.getLocalName() !== NCX_TAGS.navPoint) {
        continue;
      }
      result.push(NCXDocumentV2.readTOCReference(element, book));
    }
    return result;
  }

  static readTOCReference(navpointElement: DomElement, book: EpubBook): TOCReference {
    const label: string | null = NCXDocumentV2.readNavLabel(navpointElement);
    const tocHref: string = (book.getSpine().getTocResource() as Resource).getHref() as string;
    let tocResourceRoot: string = substringBeforeLast(tocHref, "/") as string;
    if (tocResourceRoot.length === tocHref.length) {
      tocResourceRoot = "";
    } else {
      tocResourceRoot = tocResourceRoot + "/";
    }
    const navRef: string | null = NCXDocumentV2.readNavReference(navpointElement);
    const reference: string = collapsePathDots(tocResourceRoot + (navRef === null ? "null" : navRef));
    const href: string = substringBefore(reference, "#") as string;
    const fragmentId: string = substringAfter(reference, "#");
    const resource: Resource | null = book.getResources().getByHref(href);
    const result: TOCReference = new TOCReference(label, resource, fragmentId);
    const childTOCReferences: TOCReference[] = NCXDocumentV2.readTOCReferences(navpointElement.getChildNodes(), book);
    result.setChildren(childTOCReferences);
    return result;
  }

  private static readNavReference(navpointElement: DomElement): string | null {
    const contentElement: DomElement | null = DOMUtil.getFirstElementByTagNameNS(
      navpointElement, NAMESPACE_NCX, NCX_TAGS.content);
    if (contentElement === null) {
      return null;
    }
    let result: string = DOMUtil.getAttribute(contentElement, NAMESPACE_NCX, NCX_ATTRIBUTES.src);
    result = urlDecode(result);
    return result;
  }

  private static readNavLabel(navpointElement: DomElement): string | null {
    const navLabel: DomElement | null = DOMUtil.getFirstElementByTagNameNS(
      navpointElement, NAMESPACE_NCX, NCX_TAGS.navLabel);
    const textElement: DomElement | null = DOMUtil.getFirstElementByTagNameNS(
      navLabel as DomElement, NAMESPACE_NCX, NCX_TAGS.text);
    return DOMUtil.getTextChildrenContent(textElement);
  }
}

const NAMESPACE_XHTML: string = "http://www.w3.org/1999/xhtml";
const NAMESPACE_EPUB: string = "http://www.idpf.org/2007/ops";
const V3_LANGUAGE: string = "en";
const V3_PREFIX_XHTML: string = "html";
const V3_NCX_ITEM_ID: string = "htmltoc";
const V3_DEFAULT_NCX_HREF: string = "toc.xhtml";
const V3_NCX_PROPERTIES: string = "nav";
const XHTML_TAGS = {
  html: "html", head: "head", title: "title", meta: "meta", link: "link", body: "body",
  h1: "h1", h2: "h2", nav: "nav", ol: "ol", li: "li", a: "a", span: "span",
};
const XHTML_ATTRIBUTES = {
  xmlns: "xmlns", xmlns_epub: "xmlns:epub", lang: "lang", xml_lang: "xml:lang", rel: "rel",
  type: "type", epub_type: "epub:type", id: "id", role: "role", href: "href",
  http_equiv: "http-equiv", content: "content",
};
const XHTML_ATTR_VALUES = { Content_Type: "Content-Type", HTML_UTF8: "text/html; charset=utf-8", lang: "en", epub_type: "toc", role_toc: "doc-toc" };

/** EPUB3 nav 目录读取（读面 1:1；写面裁剪）。 */
export class NCXDocumentV3 {
  static readonly NAMESPACE_XHTML: string = NAMESPACE_XHTML;
  static readonly NAMESPACE_EPUB: string = NAMESPACE_EPUB;
  static readonly LANGUAGE: string = V3_LANGUAGE;
  static readonly PREFIX_XHTML: string = V3_PREFIX_XHTML;
  static readonly NCX_ITEM_ID: string = V3_NCX_ITEM_ID;
  static readonly DEFAULT_NCX_HREF: string = V3_DEFAULT_NCX_HREF;
  static readonly V3_NCX_PROPERTIES: string = V3_NCX_PROPERTIES;

  static read(book: EpubBook, epubReader: EpubReaderRef | null): Resource | null {
    let ncxResource: Resource | null = null;
    if (book.getSpine().getTocResource() === null) {
      return null;
    }
    try {
      ncxResource = book.getSpine().getTocResource();
      if (ncxResource === null) {
        return null;
      }
      if ((ncxResource.getHref() as string).endsWith(".ncx")) {
        return NCXDocumentV2.read(book, epubReader);
      }
      const ncxDocument: DomDocument | null = ResourceUtil.getAsDocument(ncxResource);
      if (ncxDocument === null) {
        return NCXDocumentV2.read(book, epubReader);
      }
      let navMapElement: DomElement | null = ncxDocument.getElementsByTagName(XHTML_TAGS.nav).nodeAt(0) as DomElement | null;
      if (navMapElement === null) {
        return NCXDocumentV2.read(book, epubReader);
      }
      navMapElement = navMapElement.getElementsByTagName(XHTML_TAGS.ol).nodeAt(0) as DomElement | null;
      // 上游此处直接 navMapElement.getTagName()（ol 缺失会 NPE 被外层 catch 吞掉，TOC 不更新）。
      const olElement: DomElement = navMapElement as DomElement;
      olElement.getTagName();
      const tableOfContents: TableOfContents = new TableOfContents(
        NCXDocumentV3.readTOCReferences(olElement.getChildNodes(), book));
      book.setTableOfContents(tableOfContents);
    } catch (e) {
      // 上游 catch Exception 后仍返回 ncxResource（TOC 不更新）。
    }
    return ncxResource;
  }

  private static doToc(n: DomNode | null, book: EpubBook): TOCReference[] {
    if (n === null || n.getNodeType() !== 1) {
      return [];
    }
    const el: DomElement = n as DomElement;
    const node: DomNode | null = el.getElementsByTagName(XHTML_TAGS.ol).nodeAt(0);
    if (node === null || node.getNodeType() !== 1) {
      return [];
    }
    return NCXDocumentV3.readTOCReferences(node.getChildNodes(), book);
  }

  static readTOCReferences(navpoints: DomNodeList | null, book: EpubBook): TOCReference[] {
    if (navpoints === null) {
      return [];
    }
    const result: TOCReference[] = [];
    for (let i: number = 0; i < navpoints.getLength(); i++) {
      const node: DomNode | null = navpoints.nodeAt(i);
      if (node === null || node.getNodeType() !== 1) {
        continue;
      }
      const el: DomElement = node as DomElement;
      if (el.getTagName() === XHTML_TAGS.li) {
        result.push(NCXDocumentV3.readTOCReference(el, book));
      }
    }
    return result;
  }

  static readTOCReference(navpointElement: DomElement, book: EpubBook): TOCReference {
    const label: string | null = NCXDocumentV3.readNavLabel(navpointElement);
    const tocHref: string = (book.getSpine().getTocResource() as Resource).getHref() as string;
    let tocResourceRoot: string = substringBeforeLast(tocHref, "/") as string;
    if (tocResourceRoot.length === tocHref.length) {
      tocResourceRoot = "";
    } else {
      tocResourceRoot = tocResourceRoot + "/";
    }
    const navRef: string | null = NCXDocumentV3.readNavReference(navpointElement);
    const reference: string = collapsePathDots(tocResourceRoot + (navRef === null ? "null" : navRef));
    const href: string = substringBefore(reference, "#") as string;
    const fragmentId: string = substringAfter(reference, "#");
    const resource: Resource | null = book.getResources().getByHref(href);
    const result: TOCReference = new TOCReference(label, resource, fragmentId);
    const childTOCReferences: TOCReference[] = NCXDocumentV3.doToc(navpointElement, book);
    result.setChildren(childTOCReferences);
    return result;
  }

  private static readNavReference(navpointElement: DomElement): string | null {
    const contentElement: DomElement | null = DOMUtil.getFirstElementByTagNameNS(navpointElement, "", XHTML_TAGS.a);
    if (contentElement === null) {
      return null;
    }
    let result: string = DOMUtil.getAttribute(contentElement, "", XHTML_ATTRIBUTES.href);
    result = urlDecode(result);
    return result;
  }

  private static readNavLabel(navpointElement: DomElement): string | null {
    let labelElement: DomElement | null = DOMUtil.getFirstElementByTagNameNS(navpointElement, "", "a");
    // 上游此处 assert null 后直接 getTextContent：a 缺失会 NPE 并被 read 外层 catch 吞掉（TOC 不更新）。
    let label: string = (labelElement as DomElement).getTextContent();
    if (isNotBlank(label)) {
      return label;
    }
    labelElement = DOMUtil.getFirstElementByTagNameNS(navpointElement, "", "span");
    label = (labelElement as DomElement).getTextContent();
    return label;
  }
}
