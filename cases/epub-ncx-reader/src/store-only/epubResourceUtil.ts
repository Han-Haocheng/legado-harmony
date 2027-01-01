// 转写自 modules/book/src/main/java/me/ag2s/epublib/util/ResourceUtil.java 的 XML 读面（getAsDocument）。
// 上游 getAsDocument → EpubProcessorSupport.createDocumentBuilder → Resource.getReader → XmlStreamReader
// 的 IO/编码链未转写（见 README 转写面），TS 侧改由 XmlDocumentParser 桥解析 Resource.data。
import type { DomDocument } from "./epubDomUtil.ts";
import { Resource } from "./epubDomain.ts";
import { parseXmlDocument } from "./epubXmlBridge.ts";

export class ResourceUtil {
  static getAsDocument(resource: Resource | null): DomDocument | null {
    if (resource === null) {
      return null;
    }
    const data: string | null = resource.getData();
    if (data === null) {
      return null;
    }
    return parseXmlDocument(data);
  }
}
