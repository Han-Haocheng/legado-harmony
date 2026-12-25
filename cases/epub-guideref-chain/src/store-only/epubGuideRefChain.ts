// 转写自 modules/book/src/main/java/me/ag2s/epublib/domain/{GuideReference,TitledResourceReference,ResourceReference}.java
// 支撑面：Resource（触达子集）/ MediaType / MediaTypes（XHTML + determineMediaType）/
// Constants.FRAGMENT_SEPARATOR_CHAR / StringUtil.isBlank+isNotBlank。

/** Constants.FRAGMENT_SEPARATOR_CHAR 同值常量。 */
export const FRAGMENT_SEPARATOR_CHAR: string = "#";

export class IllegalArgumentException extends Error {
  public constructor(message: string) {
    super(message);
    this.name = "IllegalArgumentException";
  }
}

// —— StringUtil 触达面 ——
/** 上游 StringUtil.isBlank：null/空串/全空白（含全型空格）为 true。 */
export function isBlank(str: string | null): boolean {
  if (str === null || str.length === 0) {
    return true;
  }
  for (let i: number = 0; i < str.length; i++) {
    if (!isJavaWhitespace(str.charAt(i))) {
      return false;
    }
  }
  return true;
}

export function isNotBlank(str: string | null): boolean {
  return !isBlank(str);
}

const WHITESPACE_CODES: number[] = [0x09, 0x0a, 0x0b, 0x0c, 0x0d, 0x1c, 0x1d, 0x1e, 0x1f, 0x20];

/** Character.isWhitespace 的 ASCII 子集 + 全型空格（本切片输入域内等价）。 */
export function isJavaWhitespace(ch: string): boolean {
  const code: number = ch.charCodeAt(0);
  if (WHITESPACE_CODES.indexOf(code) >= 0) {
    return true;
  }
  return code === 0x3000 || (code >= 0x2000 && code <= 0x2006) || (code >= 0x2008 && code <= 0x200a);
}

// —— MediaType / MediaTypes 支撑面 ——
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

export class MediaTypes {
  public static readonly XHTML: MediaType = mediaType("application/xhtml+xml", ".xhtml");

  /** 本切片输入域：.xhtml/.html/.htm 命中 XHTML，其余抛 IAE（上游全表在 epub-media-types case）。 */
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

// —— Resource 触达子集 ——
export class Resource {
  public id: string | null;
  public data: number[];
  public href: string;
  public mediaType: MediaType | null;
  public originalHref: string | null;
  public title: string | null;

  public constructor(hrefOrId: string | null, dataOrHref?: number[] | string, href2?: string, mediaType?: MediaType | null, originalHref?: string | null) {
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

  public getHref(): string {
    return this.href;
  }

  public getTitle(): string | null {
    return this.title;
  }

  public setTitle(title: string): void {
    this.title = title;
  }
}

// —— ResourceReference（43 行全量）——
export class ResourceReference {
  protected resource: Resource;

  public constructor(resource: Resource) {
    this.resource = resource;
  }

  public getResource(): Resource {
    return this.resource;
  }

  public setResource(resource: Resource): void {
    this.resource = resource;
  }

  public getResourceId(): string | null {
    if (this.resource !== null) {
      return this.resource.getId();
    }
    return null;
  }
}

// —— TitledResourceReference（91 行全量）——
export class TitledResourceReference extends ResourceReference {
  private fragmentId: string | null;
  private title: string | null;

  /** @Deprecated 单参构造（语义 = (resource, null)）。 */
  public constructor(resource: Resource);
  public constructor(resource: Resource, title: string | null);
  public constructor(resource: Resource, title: string | null, fragmentId: string | null);
  public constructor(resource: Resource | null, title?: string | null, fragmentId?: string | null) {
    super(resource as Resource);
    this.resource = resource as Resource;
    this.title = title === undefined ? null : title;
    this.fragmentId = fragmentId === undefined ? null : fragmentId;
  }

  public getFragmentId(): string | null {
    return this.fragmentId;
  }

  public setFragmentId(fragmentId: string | null): void {
    this.fragmentId = fragmentId;
  }

  public getTitle(): string | null {
    return this.title;
  }

  public setTitle(title: string): void {
    this.title = title;
  }

  /** blank fragmentId → 裸 href；否则 href + '#' + fragmentId。 */
  public getCompleteHref(): string | null {
    if (isBlank(this.fragmentId)) {
      return this.resource.getHref();
    }
    return this.resource.getHref() + FRAGMENT_SEPARATOR_CHAR + this.fragmentId;
  }

  /** resource 为 null 时不设置标题（上游注释语义）。 */
  public getResource(): Resource {
    if (this.resource !== null && this.title !== null) {
      this.resource.setTitle(this.title);
    }
    return this.resource;
  }

  public setResource(resource: Resource, fragmentId?: string | null): void {
    if (fragmentId === undefined) {
      // setResource(Resource)：fragmentId 置 null。
      this.resource = resource;
      this.fragmentId = null;
      return;
    }
    this.resource = resource;
    this.fragmentId = fragmentId;
  }

  public setResource2(resource: Resource): void {
    this.setResource(resource, null);
  }
}

// —— GuideReference（100 行全量）——
export class GuideReference extends TitledResourceReference {
  public static readonly COVER: string = "cover";
  public static readonly TITLE_PAGE: string = "title-page";
  public static readonly TOC: string = "toc";
  public static readonly INDEX: string = "index";
  public static readonly GLOSSARY: string = "glossary";
  public static readonly ACKNOWLEDGEMENTS: string = "acknowledgements";
  public static readonly BIBLIOGRAPHY: string = "bibliography";
  public static readonly COLOPHON: string = "colophon";
  public static readonly COPYRIGHT_PAGE: string = "copyright-page";
  public static readonly DEDICATION: string = "dedication";
  public static readonly EPIGRAPH: string = "epigraph";
  public static readonly FOREWORD: string = "foreword";
  public static readonly LOI: string = "loi";
  public static readonly LOT: string = "lot";
  public static readonly NOTES: string = "notes";
  public static readonly PREFACE: string = "preface";
  public static readonly TEXT: string = "text";

  private type: string | null;

  public constructor(resource: Resource | null);
  public constructor(resource: Resource | null, title: string | null);
  public constructor(resource: Resource | null, type: string | null, title: string | null);
  public constructor(resource: Resource | null, type: string | null, title: string | null, fragmentId: string | null);
  public constructor(resource: Resource | null, type?: string | null, title?: string | null, fragmentId?: string | null) {
    if (type === undefined) {
      // GuideReference(Resource)：单参 → (resource, null title)。
      super(resource as Resource | null, null, null);
      this.type = null;
      return;
    }
    if (title === undefined) {
      // GuideReference(Resource, String title)：双参。
      super(resource as Resource | null, type, null);
      this.type = null;
      return;
    }
    // GuideReference(Resource, String type, String title[, String fragmentId])。
    super(resource as Resource | null, title === undefined ? null : title, fragmentId === undefined ? null : fragmentId);
    this.type = isNotBlank(type) ? (type as string).toLowerCase() : null;
  }

  public getType(): string | null {
    return this.type;
  }

  public setType(type: string): void {
    this.type = type;
  }
}
