// 转写自 modules/book/src/main/java/me/ag2s/epublib/epub/PackageDocumentReader.java（508 行全量）。
// DOM 接口 ./epubDomUtil.ts；ResourceUtil.getAsDocument 走 XmlDocumentParser 桥；URI/URLDecoder/
// URLEncoder 由本文件内等价助手承担（见 README「转写面」与「差异登记」）。
import { DOMUtil } from "./epubDomUtil.ts";
import type { DomDocument, DomElement, DomNodeList } from "./epubDomUtil.ts";
import { PackageDocumentMetadataReader } from "./epubMetadataReader.ts";
import { ResourceUtil } from "./epubResourceUtil.ts";
import { encode as urlEncodeUtilEncode, utf8Bytes } from "./epubUrlEncodeUtil.ts";
import type { EpubBook, Guide, Resource, MediaType } from "./epubDomain.ts";
import {
  GuideReference, Resources, Spine, SpineReference, MediaTypes, isBlank, isNotBlank, substringBefore,
} from "./epubDomain.ts";

/** 占位：上游参数类型 EpubReader 在本切片方法体零触达（整类转写见 epub-reader-chain）。 */
export interface EpubReaderRef {
}

const NAMESPACE_OPF: string = "http://www.idpf.org/2007/opf";
const PREFIX_OPF: string = "";
const OPF_TAGS = {
  manifest: "manifest", item: "item", guide: "guide", reference: "reference",
  spine: "spine", itemref: "itemref", meta: "meta", metadata: "metadata", packageTag: "package",
};
const OPF_ATTRIBUTES = {
  id: "id", href: "href", media_type: "media-type", properties: "properties", type: "type",
  title: "title", toc: "toc", idref: "idref", linear: "linear", name: "name", content: "content",
  event: "event", role: "role", scheme: "scheme", uniqueIdentifier: "unique-identifier",
  version: "version", property: "property",
};
const OPF_VALUES = { no: "no", meta_cover: "cover", reference_cover: "cover" };
const DCTAGS_TITLE: string = "title";
const VERSION_ATTR: string = "version";
const OEBPS_DEFAULT_OPF: string = "OEBPS/content.opf";
const POSSIBLE_NCX_ITEM_IDS: string[] = ["toc", "ncx", "ncxtoc", "htmltoc"];
const namespaceRegex: RegExp = / s?mlns="/g;

function equalsIgnoreCase(a: string | null, b: string | null): boolean {
  if (a === null || b === null) {
    return a === b;
  }
  return a.toLowerCase() === b.toLowerCase();
}

function hexUpper(digit: number): string {
  return "0123456789ABCDEF".charAt(digit);
}

/** java.net.URLEncoder.encode(s, "UTF-8")：非 unreserved 按 UTF-8 字节 %XX，空格转 '+'。 */
function urlEncodeJava(s: string): string {
  const bytes: number[] = utf8Bytes(s);
  let out: string = "";
  for (const b of bytes) {
    const unreserved: boolean = (b >= 0x61 && b <= 0x7a) || (b >= 0x41 && b <= 0x5a)
      || (b >= 0x30 && b <= 0x39) || b === 0x2e || b === 0x2d || b === 0x2a || b === 0x5f;
    if (unreserved) {
      out += String.fromCharCode(b);
    } else if (b === 0x20) {
      out += "+";
    } else {
      out += "%" + hexUpper((b >> 4) & 0xf) + hexUpper(b & 0xf);
    }
  }
  return out;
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

/** java.net.URLDecoder.decode(s, "UTF-8")：'+' -> 空格，%XX 按 UTF-8 字节解码。 */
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

/** java.net.URI 相对解析的等价助手（无 scheme/authority 的路径级 resolve + 点段归一）。 */
function normalizeUriPath(path: string): string {
  const leading: boolean = path.startsWith("/");
  const parts: string[] = path.split("/");
  const out: string[] = [];
  for (const p of parts) {
    if (p === "" || p === ".") {
      continue;
    }
    if (p === "..") {
      if (out.length > 0 && out[out.length - 1] !== "..") {
        out.pop();
      } else if (!leading) {
        out.push("..");
      }
      continue;
    }
    out.push(p);
  }
  let s: string = out.join("/");
  if (leading) {
    s = "/" + s;
  }
  return s;
}

function uriResolve(base: string, ref: string): string {
  if (/^[A-Za-z][A-Za-z0-9+.-]*:/.test(ref)) {
    return ref;
  }
  let refPath: string = ref;
  let refFrag: string = "";
  let refQuery: string = "";
  const hashIdx: number = refPath.indexOf("#");
  if (hashIdx >= 0) {
    refFrag = refPath.substring(hashIdx);
    refPath = refPath.substring(0, hashIdx);
  }
  const qIdx: number = refPath.indexOf("?");
  if (qIdx >= 0) {
    refQuery = refPath.substring(qIdx);
    refPath = refPath.substring(0, qIdx);
  }
  let basePath: string = base;
  const bh: number = basePath.indexOf("#");
  if (bh >= 0) basePath = basePath.substring(0, bh);
  const bq: number = basePath.indexOf("?");
  if (bq >= 0) basePath = basePath.substring(0, bq);
  let merged: string;
  if (refPath.length === 0) {
    merged = basePath;
  } else if (refPath.charAt(0) === "/") {
    merged = refPath;
  } else {
    const lastSlash: number = basePath.lastIndexOf("/");
    const prefix: string = lastSlash >= 0 ? basePath.substring(0, lastSlash + 1) : "";
    merged = prefix + refPath;
  }
  return normalizeUriPath(merged) + refQuery + refFrag;
}

/** EPUB opf package document 读取器（1:1 转写）。 */
export class PackageDocumentReader {
  static read(packageResource: Resource, epubReader: EpubReaderRef | null, book: EpubBook, resources: Resources): void {
    const original: string = packageResource.getData() as string;
    const repaired: string = original.replace(namespaceRegex, " xmlns=\"");
    packageResource.setData(repaired);
    const packageDocument: DomDocument | null = ResourceUtil.getAsDocument(packageResource);
    if (packageDocument === null) {
      return;
    }
    const packageHref: string = packageResource.getHref() as string;
    const packagePath: string = packageHref;
    PackageDocumentReader.readGuide(packageDocument, epubReader, book, resources);
    const idMapping: Map<string, string> = new Map<string, string>();
    const root: DomElement = packageDocument.getDocumentElement() as DomElement;
    const version: string = DOMUtil.getAttribute(root, PREFIX_OPF, VERSION_ATTR);
    const manifestResources: Resources = PackageDocumentReader.readManifest(
      packageDocument, packageHref, packagePath, epubReader, resources, idMapping);
    book.setResources(manifestResources);
    book.setVersion(version);
    PackageDocumentReader.readCover(packageDocument, packagePath, book);
    book.setMetadata(PackageDocumentMetadataReader.readMetadata(packageDocument));
    book.setSpine(PackageDocumentReader.readSpine(packageDocument, book.getResources(), idMapping));
    if (book.getCoverPage() === null && book.getSpine().size() > 0) {
      book.setCoverPage(book.getSpine().getResource(0));
    }
  }

  private static ensureImageInfo(
    resources: Resources,
    manifestElement: DomElement,
    packagePath: string,
    packageDocument: DomDocument,
  ): DomElement[] {
    const fixedElements: DomElement[] = [];
    const originItemHrefSet: Set<string> = new Set<string>();
    const originItemElements: DomNodeList = manifestElement.getElementsByTagNameNS(NAMESPACE_OPF, OPF_TAGS.item);
    for (let i: number = 0; i < originItemElements.getLength(); i++) {
      const itemElement: DomElement = originItemElements.nodeAt(i) as DomElement;
      const cloned: DomElement = itemElement.cloneNode(false) as DomElement;
      let href: string = DOMUtil.getAttribute(cloned, NAMESPACE_OPF, OPF_ATTRIBUTES.href);
      const resolvedHref: string = PackageDocumentReader.resolvePath(packagePath, href);
      cloned.setAttribute("href", resolvedHref);
      fixedElements.push(cloned);
      href = urlDecode(resolvedHref);
      originItemHrefSet.add(href);
    }
    for (const resource of resources.getAll()) {
      const currentMediaType: MediaType | null = resource.getMediaType();
      if (!MediaTypes.isImage(currentMediaType)) {
        continue;
      }
      let imageHref: string = resource.getHref() as string;
      if (originItemHrefSet.has(imageHref)) {
        continue;
      }
      const itemEl: DomElement = packageDocument.createElement("item");
      itemEl.setAttribute("id", resource.getId() as string);
      imageHref = urlEncodeJava(imageHref);
      itemEl.setAttribute("href", imageHref.split("+").join("%20"));
      itemEl.setAttribute("media-type", (currentMediaType as MediaType).getName() as string);
      fixedElements.push(itemEl);
    }
    return fixedElements;
  }

  private static readManifest(
    packageDocument: DomDocument,
    packageHref: string,
    packagePath: string,
    epubReader: EpubReaderRef | null,
    resources: Resources,
    idMapping: Map<string, string>,
  ): Resources {
    const manifestElement: DomElement | null = DOMUtil.getFirstElementByTagNameNS(
      packageDocument.getDocumentElement() as DomElement, NAMESPACE_OPF, OPF_TAGS.manifest);
    const result: Resources = new Resources();
    if (manifestElement === null) {
      return result;
    }
    const ensuredElements: DomElement[] = PackageDocumentReader.ensureImageInfo(
      resources, manifestElement, packagePath, packageDocument);
    for (const itemElement of ensuredElements) {
      const id: string = DOMUtil.getAttribute(itemElement, NAMESPACE_OPF, OPF_ATTRIBUTES.id);
      let href: string = DOMUtil.getAttribute(itemElement, NAMESPACE_OPF, OPF_ATTRIBUTES.href);
      href = urlDecode(href);
      const mediaTypeName: string = DOMUtil.getAttribute(itemElement, NAMESPACE_OPF, OPF_ATTRIBUTES.media_type);
      const resource: Resource | null = resources.remove(href);
      if (resource === null) {
        continue;
      }
      resource.setId(id);
      const properties: string = DOMUtil.getAttribute(itemElement, NAMESPACE_OPF, OPF_ATTRIBUTES.properties);
      resource.setProperties(properties);
      const mediaType: MediaType | null = MediaTypes.getMediaTypeByName(mediaTypeName);
      if (mediaType !== null) {
        resource.setMediaType(mediaType);
      }
      result.add(resource);
      idMapping.set(id, resource.getId() as string);
    }
    return result;
  }

  private static readGuide(
    packageDocument: DomDocument,
    epubReader: EpubReaderRef | null,
    book: EpubBook,
    resources: Resources,
  ): void {
    const guideElement: DomElement | null = DOMUtil.getFirstElementByTagNameNS(
      packageDocument.getDocumentElement() as DomElement, NAMESPACE_OPF, OPF_TAGS.guide);
    if (guideElement === null) {
      return;
    }
    const guide: Guide = book.getGuide();
    const guideReferences: DomNodeList = guideElement.getElementsByTagNameNS(NAMESPACE_OPF, OPF_TAGS.reference);
    for (let i: number = 0; i < guideReferences.getLength(); i++) {
      const referenceElement: DomElement = guideReferences.nodeAt(i) as DomElement;
      const resourceHref: string = DOMUtil.getAttribute(referenceElement, NAMESPACE_OPF, OPF_ATTRIBUTES.href);
      if (isBlank(resourceHref)) {
        continue;
      }
      const resource: Resource | null = resources.getByHref(substringBefore(resourceHref, "#") as string);
      if (resource === null) {
        continue;
      }
      const type: string = DOMUtil.getAttribute(referenceElement, NAMESPACE_OPF, OPF_ATTRIBUTES.type);
      if (isBlank(type)) {
        continue;
      }
      const title: string = DOMUtil.getAttribute(referenceElement, NAMESPACE_OPF, OPF_ATTRIBUTES.title);
      if (equalsIgnoreCase(GuideReference.COVER, type)) {
        continue;
      }
      const hashPos: number = resourceHref.indexOf("#");
      const fragmentId: string = hashPos >= 0 ? resourceHref.substring(hashPos + 1) : "";
      const reference: GuideReference = new GuideReference(resource, type, title, fragmentId);
      guide.addReference(reference);
    }
  }

  static fixHrefs(packageHref: string, resourcesByHref: Resources): Resources {
    const lastSlashPos: number = packageHref.lastIndexOf("/");
    if (lastSlashPos < 0) {
      return resourcesByHref;
    }
    const result: Resources = new Resources();
    for (const resource of resourcesByHref.getAll()) {
      if (isNotBlank(resource.getHref()) && (resource.getHref() as string).length > lastSlashPos) {
        resource.setHref((resource.getHref() as string).substring(lastSlashPos + 1));
      }
      result.add(resource);
    }
    return result;
  }

  private static readSpine(packageDocument: DomDocument, resources: Resources, idMapping: Map<string, string>): Spine {
    const spineElement: DomElement | null = DOMUtil.getFirstElementByTagNameNS(
      packageDocument.getDocumentElement() as DomElement, NAMESPACE_OPF, OPF_TAGS.spine);
    if (spineElement === null) {
      return PackageDocumentReader.generateSpineFromResources(resources);
    }
    const result: Spine = new Spine();
    const tocResourceId: string = DOMUtil.getAttribute(spineElement, NAMESPACE_OPF, OPF_ATTRIBUTES.toc);
    result.setTocResource(PackageDocumentReader.findTableOfContentsResource(tocResourceId, resources));
    const spineNodes: DomNodeList | null = DOMUtil.getElementsByTagNameNS(packageDocument, NAMESPACE_OPF, OPF_TAGS.itemref);
    if (spineNodes === null) {
      return result;
    }
    const spineReferences: SpineReference[] = [];
    for (let i: number = 0; i < spineNodes.getLength(); i++) {
      const spineItem: DomElement = spineNodes.nodeAt(i) as DomElement;
      const itemref: string = DOMUtil.getAttribute(spineItem, NAMESPACE_OPF, OPF_ATTRIBUTES.idref);
      if (isBlank(itemref)) {
        continue;
      }
      const mappedId: string | undefined = idMapping.get(itemref);
      const id: string = mappedId === undefined ? itemref : mappedId;
      const resource: Resource | null = resources.getByIdOrHref(id);
      if (resource === null) {
        continue;
      }
      const spineReference: SpineReference = new SpineReference(resource);
      if (equalsIgnoreCase(OPF_VALUES.no, DOMUtil.getAttribute(spineItem, NAMESPACE_OPF, OPF_ATTRIBUTES.linear))) {
        spineReference.setLinear(false);
      }
      spineReferences.push(spineReference);
    }
    result.setSpineReferences(spineReferences);
    return result;
  }

  private static generateSpineFromResources(resources: Resources): Spine {
    const result: Spine = new Spine();
    const resourceHrefs: string[] = resources.getAllHrefs();
    resourceHrefs.sort((a: string, b: string): number => {
      const al: string = a.toLowerCase();
      const bl: string = b.toLowerCase();
      if (al < bl) return -1;
      if (al > bl) return 1;
      return 0;
    });
    for (const resourceHref of resourceHrefs) {
      const resource: Resource = resources.getByHref(resourceHref) as Resource;
      if (resource.getMediaType() === MediaTypes.NCX) {
        result.setTocResource(resource);
      } else if (resource.getMediaType() === MediaTypes.XHTML) {
        result.addSpineReference(new SpineReference(resource));
      }
    }
    return result;
  }

  static findTableOfContentsResource(tocResourceId: string, resources: Resources): Resource | null {
    let tocResource: Resource | null = resources.getByProperties("nav");
    if (tocResource !== null) {
      return tocResource;
    }
    if (isNotBlank(tocResourceId)) {
      tocResource = resources.getByIdOrHref(tocResourceId);
    }
    if (tocResource !== null) {
      return tocResource;
    }
    tocResource = resources.findFirstResourceByMediaType(MediaTypes.NCX);
    if (tocResource === null) {
      for (const possibleNcxItemId of POSSIBLE_NCX_ITEM_IDS) {
        tocResource = resources.getByIdOrHref(possibleNcxItemId);
        if (tocResource !== null) {
          break;
        }
        tocResource = resources.getByIdOrHref(possibleNcxItemId.toUpperCase());
        if (tocResource !== null) {
          break;
        }
      }
    }
    return tocResource;
  }

  static findCoverHrefs(packageDocument: DomDocument, packagePath: string): Set<string> {
    const result: Set<string> = new Set<string>();
    const coverResourceId: string | null = DOMUtil.getFindAttributeValue(packageDocument, NAMESPACE_OPF,
      OPF_TAGS.meta, OPF_ATTRIBUTES.name, OPF_VALUES.meta_cover, OPF_ATTRIBUTES.content);
    if (isNotBlank(coverResourceId)) {
      const coverHref: string | null = DOMUtil.getFindAttributeValue(packageDocument, NAMESPACE_OPF,
        OPF_TAGS.item, OPF_ATTRIBUTES.id, coverResourceId as string, OPF_ATTRIBUTES.href);
      if (isNotBlank(coverHref)) {
        result.add(PackageDocumentReader.resolvePath(packagePath, coverHref as string));
      } else {
        result.add(PackageDocumentReader.resolvePath(packagePath, coverResourceId as string));
      }
    }
    const coverHref2: string | null = DOMUtil.getFindAttributeValue(packageDocument, NAMESPACE_OPF,
      OPF_TAGS.reference, OPF_ATTRIBUTES.type, OPF_VALUES.reference_cover, OPF_ATTRIBUTES.href);
    if (isNotBlank(coverHref2)) {
      result.add(PackageDocumentReader.resolvePath(packagePath, coverHref2 as string));
    }
    return result;
  }

  private static resolvePath(parentPath: string, href: string): string {
    const encoded: string = urlEncodeUtilEncode(href);
    const resolved: string = uriResolve(parentPath, encoded);
    return urlDecode(resolved);
  }

  private static readCover(packageDocument: DomDocument, packagePath: string, book: EpubBook): void {
    const coverHrefs: Set<string> = PackageDocumentReader.findCoverHrefs(packageDocument, packagePath);
    for (const coverHref of coverHrefs) {
      const resource: Resource | null = book.getResources().getByHref(coverHref);
      if (resource === null) {
        continue;
      }
      if (resource.getMediaType() === MediaTypes.XHTML) {
        book.setCoverPage(resource);
      } else if (MediaTypes.isBitmapImage(resource.getMediaType())) {
        book.setCoverImage(resource);
      }
    }
  }
}
