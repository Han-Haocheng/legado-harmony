// XML 解析平台桥：store-only 只声明接口，replay 注入实现（JDK DOM 由 golden 侧承担）。
import type { DomDocument } from "./epubDomUtil.ts";

export interface XmlDocumentParser {
  parse(text: string): DomDocument;
}

let activeXmlParser: XmlDocumentParser | null = null;

export function setXmlDocumentParser(parser: XmlDocumentParser): void {
  activeXmlParser = parser;
}

export function parseXmlDocument(text: string): DomDocument {
  if (activeXmlParser === null) {
    throw new Error("XmlDocumentParser 未注入（replay.ts 必须在调用前 setXmlDocumentParser）");
  }
  return activeXmlParser.parse(text);
}
