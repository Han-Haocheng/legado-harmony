// 转写自 modules/book/src/main/java/me/ag2s/epublib/epub/EpubProcessorSupport.java
// （pin 2e2c63c3a7d2，139 行）。写面 createXmlSerializer(...) 依赖 org.xmlpull 裁 D（见 README「转写面」）。
// 平台替身：android.util.Log（空实现，日志不参与 golden 断言）；javax.xml.parsers / org.xml.sax 由 xmlDom.ts 承载。

import type { DocumentBuilder } from "./xmlDom.ts";
import { DocumentBuilderFactory } from "./xmlDom.ts";
import type { EntityResolver, InputSource } from "./xmlDom.ts";
import { ClassResources, InputSource as InputSourceCtor } from "./xmlDom.ts";
import { RuntimeException } from "./javaIo.ts";

/** 平台替身：android.util.Log 仅保留 e(tag, msg) 空实现。 */
export class Log {
  public static e(tag: string, msg: string | null): void {
  }
}

class EntityResolverImpl implements EntityResolver {
  private previousLocation: string | null = null;

  public resolveEntity(publicId: string | null, systemId: string): InputSourceCtor {
    let resourcePath: string;
    if (systemId.startsWith("http:")) {
      const afterScheme: string = systemId.substring("http://".length);
      const slash: number = afterScheme.indexOf("/");
      const host: string = slash >= 0 ? afterScheme.substring(0, slash) : afterScheme;
      const path: string = slash >= 0 ? afterScheme.substring(slash) : "";
      resourcePath = "dtd/" + host + path;
      this.previousLocation = resourcePath.substring(0, resourcePath.lastIndexOf("/"));
    } else {
      const prev: string = this.previousLocation === null ? "null" : this.previousLocation;
      resourcePath = prev + systemId.substring(systemId.lastIndexOf("/"));
    }
    if (ClassResources.get(resourcePath) === null) {
      throw new RuntimeException("remote resource is not cached : [" + systemId + "] cannot continue");
    }
    return new InputSourceCtor(ClassResources.get(resourcePath));
  }
}

export class EpubProcessorSupport {
  private static readonly TAG: string = "me.ag2s.epublib.epub.EpubProcessorSupport";
  protected static documentBuilderFactory: DocumentBuilderFactory | null = null;

  static {
    EpubProcessorSupport.init();
  }

  private static init(): void {
    const factory: DocumentBuilderFactory = DocumentBuilderFactory.newInstance();
    factory.setNamespaceAware(true);
    factory.setValidating(false);
    EpubProcessorSupport.documentBuilderFactory = factory;
  }

  public static getEntityResolver(): EntityResolver {
    return new EntityResolverImpl();
  }

  public getDocumentBuilderFactory(): DocumentBuilderFactory {
    const f: DocumentBuilderFactory | null = EpubProcessorSupport.documentBuilderFactory;
    if (f === null) {
      throw new RuntimeException("documentBuilderFactory is null");
    }
    return f;
  }

  public static createDocumentBuilder(): DocumentBuilder | null {
    let result: DocumentBuilder | null = null;
    try {
      const f: DocumentBuilderFactory | null = EpubProcessorSupport.documentBuilderFactory;
      if (f === null) {
        throw new RuntimeException("documentBuilderFactory is null");
      }
      result = f.newDocumentBuilder();
      result.setEntityResolver(EpubProcessorSupport.getEntityResolver());
    } catch (error) {
      const e: Error = error as Error;
      Log.e(EpubProcessorSupport.TAG, e.message);
    }
    return result;
  }
}
