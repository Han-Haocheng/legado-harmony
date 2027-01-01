// 转写自 modules/book/src/main/java/me/ag2s/epublib/epub/PackageDocumentMetadataReader.java（225 行全量）。
// DOM 接口来自 ./epubDomUtil.ts；Metadata/Author/Date/Identifier/QName/QNameMap 来自 ./metadata.ts（同上游）。
import { DOMUtil, StringUtil } from "./epubDomUtil.ts";
import type { DomDocument, DomElement, DomNode, DomNodeList } from "./epubDomUtil.ts";
import { Author, Date as EpubDate, Identifier, Metadata, QName, QNameMap } from "./metadata.ts";

const NAMESPACE_OPF: string = "http://www.idpf.org/2007/opf";
const NAMESPACE_DUBLIN_CORE: string = "http://purl.org/dc/elements/1.1/";

const DCTags = {
  title: "title", creator: "creator", subject: "subject", description: "description",
  publisher: "publisher", contributor: "contributor", date: "date", type: "type",
  format: "format", identifier: "identifier", source: "source", language: "language",
  relation: "relation", coverage: "coverage", rights: "rights",
};

const OPFTags = {
  metadata: "metadata", meta: "meta", packageTag: "package",
};

const OPFAttributes = {
  name: "name", content: "content", property: "property", uniqueIdentifier: "unique-identifier",
  scheme: "scheme", event: "event", role: "role", id: "id",
};

/** EPUB PackageDocumentMetadataReader 1:1（读 OPF metadata → Metadata）。 */
export class PackageDocumentMetadataReader {
  static readMetadata(packageDocument: DomDocument): Metadata {
    const result: Metadata = new Metadata();
    const root: DomElement | null = packageDocument.getDocumentElement();
    if (root === null) {
      return result;
    }
    const metadataElement: DomElement | null = DOMUtil.getFirstElementByTagNameNS(
      root, NAMESPACE_OPF, OPFTags.metadata);
    if (metadataElement === null) {
      return result;
    }
    result.setTitles(DOMUtil.getElementsTextChild(metadataElement, NAMESPACE_DUBLIN_CORE, DCTags.title) as string[]);
    result.setPublishers(DOMUtil.getElementsTextChild(metadataElement, NAMESPACE_DUBLIN_CORE, DCTags.publisher) as string[]);
    result.setDescriptions(DOMUtil.getElementsTextChild(metadataElement, NAMESPACE_DUBLIN_CORE, DCTags.description) as string[]);
    result.setRights(DOMUtil.getElementsTextChild(metadataElement, NAMESPACE_DUBLIN_CORE, DCTags.rights) as string[]);
    result.setTypes(DOMUtil.getElementsTextChild(metadataElement, NAMESPACE_DUBLIN_CORE, DCTags.type) as string[]);
    result.setSubjects(DOMUtil.getElementsTextChild(metadataElement, NAMESPACE_DUBLIN_CORE, DCTags.subject) as string[]);
    result.setIdentifiers(PackageDocumentMetadataReader.readIdentifiers(metadataElement));
    result.setAuthors(PackageDocumentMetadataReader.readCreators(metadataElement));
    result.setContributors(PackageDocumentMetadataReader.readContributors(metadataElement));
    result.setDates(PackageDocumentMetadataReader.readDates(metadataElement));
    result.setOtherProperties(PackageDocumentMetadataReader.readOtherProperties(metadataElement));
    result.setMetaAttributes(PackageDocumentMetadataReader.readMetaProperties(metadataElement));
    const languageTag: DomElement | null = DOMUtil.getFirstElementByTagNameNS(
      metadataElement, NAMESPACE_DUBLIN_CORE, DCTags.language);
    if (languageTag !== null) {
      result.setLanguage(DOMUtil.getTextChildrenContent(languageTag) as string);
    }
    return result;
  }

  private static readOtherProperties(metadataElement: DomElement): QNameMap {
    const result: QNameMap = new QNameMap();
    const metaTags: DomNodeList = metadataElement.getElementsByTagName(OPFTags.meta);
    for (let i: number = 0; i < metaTags.getLength(); i++) {
      const metaNode: DomNode = metaTags.nodeAt(i) as DomNode;
      const attrs = (metaNode as DomElement).getAttributes();
      const property = attrs.getNamedItem(OPFAttributes.property);
      if (property !== null) {
        const name: string = property.getNodeValue();
        const value: string = metaNode.getTextContent();
        result.put(new QName(name), value);
      }
    }
    return result;
  }

  private static readMetaProperties(metadataElement: DomElement): Map<string, string> {
    const result: Map<string, string> = new Map<string, string>();
    const metaTags: DomNodeList = metadataElement.getElementsByTagName(OPFTags.meta);
    for (let i: number = 0; i < metaTags.getLength(); i++) {
      const metaElement: DomElement = metaTags.nodeAt(i) as DomElement;
      const name: string = metaElement.getAttribute(OPFAttributes.name);
      const value: string = metaElement.getAttribute(OPFAttributes.content);
      result.set(name, value);
    }
    return result;
  }

  private static getBookIdId(document: DomDocument | null): string | null {
    if (document === null) {
      return null;
    }
    const root: DomElement | null = document.getDocumentElement();
    if (root === null) {
      return null;
    }
    const packageElement: DomElement | null = DOMUtil.getFirstElementByTagNameNS(
      root, NAMESPACE_OPF, OPFTags.packageTag);
    if (packageElement === null) {
      return null;
    }
    return DOMUtil.getAttribute(packageElement, NAMESPACE_OPF, OPFAttributes.uniqueIdentifier);
  }

  private static readCreators(metadataElement: DomElement): Author[] {
    return PackageDocumentMetadataReader.readAuthors(DCTags.creator, metadataElement);
  }

  private static readContributors(metadataElement: DomElement): Author[] {
    return PackageDocumentMetadataReader.readAuthors(DCTags.contributor, metadataElement);
  }

  private static readAuthors(authorTag: string, metadataElement: DomElement): Author[] {
    const elements: DomNodeList = metadataElement.getElementsByTagNameNS(NAMESPACE_DUBLIN_CORE, authorTag);
    const result: Author[] = [];
    for (let i: number = 0; i < elements.getLength(); i++) {
      const authorElement: DomElement = elements.nodeAt(i) as DomElement;
      const author: Author | null = PackageDocumentMetadataReader.createAuthor(authorElement);
      if (author !== null) {
        result.push(author);
      }
    }
    return result;
  }

  private static readDates(metadataElement: DomElement): EpubDate[] {
    const elements: DomNodeList = metadataElement.getElementsByTagNameNS(NAMESPACE_DUBLIN_CORE, DCTags.date);
    const result: EpubDate[] = [];
    for (let i: number = 0; i < elements.getLength(); i++) {
      const dateElement: DomElement = elements.nodeAt(i) as DomElement;
      try {
        const date: EpubDate = EpubDate.fromStringEventCode(
          DOMUtil.getTextChildrenContent(dateElement),
          DOMUtil.getAttribute(dateElement, NAMESPACE_OPF, OPFAttributes.event));
        result.push(date);
      } catch (e) {
        // 上游 catch IllegalArgumentException 仅记日志后跳过；TS 侧静默跳过同语义。
      }
    }
    return result;
  }

  private static createAuthor(authorElement: DomElement): Author | null {
    const authorString: string | null = DOMUtil.getTextChildrenContent(authorElement);
    if (StringUtil.isBlank(authorString)) {
      return null;
    }
    const text: string = authorString as string;
    const spacePos: number = text.lastIndexOf(" ");
    let result: Author;
    if (spacePos < 0) {
      result = Author.fromSingleName(text);
    } else {
      result = new Author(text.substring(0, spacePos), text.substring(spacePos + 1));
    }
    result.setRole(DOMUtil.getAttribute(authorElement, NAMESPACE_OPF, OPFAttributes.role));
    return result;
  }

  private static readIdentifiers(metadataElement: DomElement): Identifier[] {
    const identifierElements: DomNodeList = metadataElement.getElementsByTagNameNS(
      NAMESPACE_DUBLIN_CORE, DCTags.identifier);
    if (identifierElements.getLength() === 0) {
      return [];
    }
    const bookIdId: string | null = PackageDocumentMetadataReader.getBookIdId(metadataElement.getOwnerDocument());
    const result: Identifier[] = [];
    for (let i: number = 0; i < identifierElements.getLength(); i++) {
      const identifierElement: DomElement = identifierElements.nodeAt(i) as DomElement;
      const schemeName: string = DOMUtil.getAttribute(identifierElement, NAMESPACE_OPF, OPFAttributes.scheme);
      const identifierValue: string | null = DOMUtil.getTextChildrenContent(identifierElement);
      if (StringUtil.isBlank(identifierValue)) {
        continue;
      }
      const identifier: Identifier = new Identifier(schemeName, identifierValue);
      if (identifierElement.getAttribute("id") === bookIdId) {
        identifier.setBookId(true);
      }
      result.push(identifier);
    }
    return result;
  }
}
