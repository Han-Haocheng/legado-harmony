// 转写自 modules/book/src/main/java/me/ag2s/epublib/domain/SpineReference.java + ResourceReference.java
// （Resource/MediaType/MediaTypes 为支撑面：本切片只转写场景触达的构造器与访问器，
//   其余公开面由 cases/epub-toc-domain 的转写声明覆盖，此处不重复——见 README 转写面）。

/** Java IllegalArgumentException（Resource 构造校验用；本切片场景不触达，防御性保留）。 */
export class IllegalArgumentException extends Error {
  public constructor(message: string) {
    super(message);
    this.name = "IllegalArgumentException";
  }
}

/** 支撑面：MediaType（本切片只用到 name 字段与常量 XHTML）。 */
export class MediaType {
  public readonly name: string;
  public readonly defaultExtension: string | null;

  public constructor(name: string, defaultExtension: string | null) {
    this.name = name;
    this.defaultExtension = defaultExtension;
  }
}

function mediaType(name: string, ext: string | null): MediaType {
  return new MediaType(name, ext);
}

/** 支撑面：MediaTypes 常量（场景只触达 XHTML）。 */
export class MediaTypes {
  public static readonly XHTML: MediaType = mediaType("application/xhtml+xml", ".xhtml");

  /** 上游 determineMediaType：按扩展名查表；本切片输入只有 .xhtml/.unknown 两形态。 */
  public static determineMediaType(href: string | null): MediaType {
    if (href === null) {
      throw new IllegalArgumentException("href cannot be null");
    }
    if (href.endsWith(".xhtml") || href.endsWith(".html") || href.endsWith(".htm")) {
      return MediaTypes.XHTML;
    }
    throw new IllegalArgumentException("Unknown href: " + href);
  }
}

/** 支撑面：Resource（场景触达面：两个构造器 + id/href/title 访问器）。 */
export class Resource {
  public id: string | null;
  public data: number[];
  public href: string;
  public mediaType: MediaType | null;
  public originalHref: string | null;
  public title: string | null;

  public constructor(hrefOrId: string | null, dataOrHref?: number[] | string, href2?: string, mediaType?: MediaType | null, originalHref?: string | null) {
    // Resource(String href)
    if (dataOrHref === undefined) {
      const href = hrefOrId as string;
      this.id = null;
      this.data = [];
      this.href = href;
      this.mediaType = MediaTypes.determineMediaType(href);
      this.originalHref = null;
      this.title = null;
      return;
    }
    // Resource(String id, byte[] data, String href, MediaType mediaType)
    const data = dataOrHref as number[];
    const href = href2 as string;
    this.id = hrefOrId;
    this.data = data.slice();
    this.href = href;
    this.mediaType = mediaType === undefined ? null : mediaType;
    this.originalHref = originalHref === undefined ? null : originalHref;
    this.title = null;
  }

  public getId(): string | null {
    return this.id;
  }

  public setId(id: string | null): void {
    this.id = id;
  }

  public getHref(): string {
    return this.href;
  }

  public setHref(href: string): void {
    this.href = href;
  }

  public getTitle(): string | null {
    return this.title;
  }

  public setTitle(title: string): void {
    this.title = title;
  }
}

/** ResourceReference（43 行全量）：resource 字段 + getResource/setResource。 */
export class ResourceReference {
  protected resource: Resource;

  public constructor(resource: Resource) {
    this.resource = resource;
  }

  public getResource(): Resource {
    return this.resource;
  }

  /** Besides setting the resource it also sets the fragmentId to null.（本类无 fragmentId，语义同上游） */
  public setResource(resource: Resource): void {
    this.resource = resource;
  }
}

/** SpineReference（52 行全量）：linear 默认 true。 */
export class SpineReference extends ResourceReference {
  private linear: boolean;

  public constructor(resource: Resource, linear?: boolean) {
    super(resource);
    // 上游双构造器：单参默认 linear=true。
    this.linear = linear === undefined ? true : linear;
  }

  public isLinear(): boolean {
    return this.linear;
  }

  public setLinear(linear: boolean): void {
    this.linear = linear;
  }
}
