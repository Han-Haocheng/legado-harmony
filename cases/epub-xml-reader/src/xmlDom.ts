// JDK 替身（TS 侧承载，非上游转写面）：javax.xml.parsers.DocumentBuilderFactory / DocumentBuilder、
// org.xml.sax.EntityResolver / InputSource 与 classloader 资源表的最小子集。
// 仅覆盖 EpubProcessorSupport 读面断言所需的符号；XML 解析行为不在本案可证面（见 README）。

import { RuntimeException } from "./javaIo.ts";

export interface EntityResolver {
  resolveEntity(publicId: string | null, systemId: string): InputSource;
}

/** org.xml.sax.InputSource 替身：只承载资源文本（Java 侧是 getByteStream() 的字节流）。 */
export class InputSource {
  private readonly content: string | null;
  public constructor(content: string | null) {
    this.content = content;
  }
  public getContent(): string | null {
    return this.content;
  }
}

/** classloader 资源表替身：Java 侧为 getClassLoader().getResource / getResourceAsStream。 */
export class ClassResources {
  private static readonly table: Map<string, string> = new Map<string, string>();
  public static put(path: string, content: string): void {
    ClassResources.table.set(path, content);
  }
  public static clear(): void {
    ClassResources.table.clear();
  }
  public static get(path: string): string | null {
    const v: string | undefined = ClassResources.table.get(path);
    return v === undefined ? null : v;
  }
}

export class DocumentBuilder {
  private entityResolver: EntityResolver | null = null;
  public setEntityResolver(resolver: EntityResolver | null): void {
    this.entityResolver = resolver;
  }
  /** javax.xml.parsers.DocumentBuilder.parse(InputSource) 的替身：只处理 SYSTEM 外部实体解析（供接线断言）。 */
  public parse(inputSource: InputSource): string {
    const content: string | null = inputSource.getContent();
    if (content === null) {
      throw new RuntimeException("empty input");
    }
    const marker: string = "SYSTEM \"";
    const idx: number = content.indexOf(marker);
    if (idx >= 0) {
      const rest: string = content.substring(idx + marker.length);
      const end: number = rest.indexOf("\"");
      const systemId: string = end >= 0 ? rest.substring(0, end) : rest;
      if (this.entityResolver === null) {
        throw new RuntimeException("no entity resolver");
      }
      this.entityResolver.resolveEntity(null, systemId);
    }
    return "parsed";
  }
}

export class DocumentBuilderFactory {
  private namespaceAware: boolean = false;
  private validating: boolean = false;
  public static newInstance(): DocumentBuilderFactory {
    return new DocumentBuilderFactory();
  }
  public setNamespaceAware(value: boolean): void {
    this.namespaceAware = value;
  }
  public isNamespaceAware(): boolean {
    return this.namespaceAware;
  }
  public setValidating(value: boolean): void {
    this.validating = value;
  }
  public isValidating(): boolean {
    return this.validating;
  }
  public newDocumentBuilder(): DocumentBuilder {
    return new DocumentBuilder();
  }
}
