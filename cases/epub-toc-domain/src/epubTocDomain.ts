// 转写自 modules/book/src/main/java/me/ag2s/epublib 的 TableOfContents 族（本 case 的 15 文件闭包；
// includeLoc 3463 / coupledLoc 383 / manualExtractions 1 / unresolved 全 external）。
// 三层判定（arkts-three-layer-spec §2）：Q1 无画像素/算位置 -> 非第三层；Q2 目录树结构 + 引用行为 = 数据 -> 数据/模型 1:1 面。
// 类名 / 字段名 / 方法名逐字对齐上游；允许不同的只有内部实现（见 README「偏差与未转面」）。
// 转写面裁定（步 11b）：**闭包子集转写**——只转被测主体真正消费的声明；XmlStreamReader / BOMInputStream /
// ByteOrderMark / IOUtil / IOConsumer / XmlStreamReaderException 六个 util 文件不转（见 README）。

/** Constants.java:13 逐行转写：FRAGMENT_SEPARATOR_CHAR = '#'（本面用到的唯一常量）。 */
const FRAGMENT_SEPARATOR_CHAR: string = "#";

/** util/StringUtil.isBlank 逐行转写（isEmpty + Character.isWhitespace 循环；TS 无 char，用 charCodeAt 等价）。 */
export function isBlank(text: string | null): boolean {
  if (text === null || text.length === 0) {
    return true;
  }
  for (let i: number = 0; i < text.length; i++) {
    const c: number = text.charCodeAt(i);
    // Character.isWhitespace：空白系 + \u001C-\u001F，排除 \u00A0 \u2007 \u202F
    const isWs: boolean =
      (c === 0x09) || (c === 0x0a) || (c === 0x0b) || (c === 0x0c) || (c === 0x0d) ||
      (c >= 0x1c && c <= 0x1f) ||
      (c === 0x20) || (c === 0x1680) ||
      (c >= 0x2000 && c <= 0x2006) || (c >= 0x2008 && c <= 0x200a) ||
      (c === 0x2028) || (c === 0x2029) || (c === 0x205f) || (c === 0x3000);
    if (!isWs) {
      return false;
    }
  }
  return true;
}

/** domain/MediaType.java 1:1（name/defaultExtension/extensions + equals/toString；hashCode 是 JVM identity 语义，不纳入证据面）。 */
export class MediaType {
  private readonly name: string;
  private readonly defaultExtension: string;
  private readonly extensions: string[];

  constructor(name: string, defaultExtension: string, extensions: string[]) {
    this.name = name;
    this.defaultExtension = defaultExtension;
    this.extensions = extensions;
  }

  getName(): string {
    return this.name;
  }

  getDefaultExtension(): string {
    return this.defaultExtension;
  }

  getExtensions(): string[] {
    return this.extensions;
  }

  equals(otherMediaType: Object | null): boolean {
    if (!(otherMediaType instanceof MediaType)) {
      return false;
    }
    return this.name === (otherMediaType as MediaType).getName();
  }

  toString(): string {
    return this.name;
  }
}

/** domain/MediaTypes.java 1:1（20 个常量表 + mediaTypes 顺序 + mediaTypesByName 插入序 + determineMediaType/getMediaTypeByName）。 */
export class MediaTypes {
  static readonly XHTML: MediaType = new MediaType("application/xhtml+xml", ".xhtml", [".htm", ".html", ".xhtml"]);
  static readonly EPUB: MediaType = new MediaType("application/epub+zip", ".epub", [".epub"]);
  static readonly NCX: MediaType = new MediaType("application/x-dtbncx+xml", ".ncx", [".ncx"]);
  static readonly JAVASCRIPT: MediaType = new MediaType("text/javascript", ".js", [".js"]);
  static readonly CSS: MediaType = new MediaType("text/css", ".css", [".css"]);
  static readonly JPG: MediaType = new MediaType("image/jpeg", ".jpg", [".jpg", ".jpeg"]);
  static readonly PNG: MediaType = new MediaType("image/png", ".png", [".png"]);
  static readonly GIF: MediaType = new MediaType("image/gif", ".gif", [".gif"]);
  static readonly SVG: MediaType = new MediaType("image/svg+xml", ".svg", [".svg"]);
  static readonly WEBP: MediaType = new MediaType("image/webp", ".webp", [".webp"]);
  static readonly TTF: MediaType = new MediaType("application/x-truetype-font", ".ttf", [".ttf"]);
  static readonly OPENTYPE: MediaType = new MediaType("application/vnd.ms-opentype", ".otf", [".otf"]);
  static readonly WOFF: MediaType = new MediaType("application/font-woff", ".woff", [".woff"]);
  static readonly MP3: MediaType = new MediaType("audio/mpeg", ".mp3", [".mp3"]);
  static readonly OGG: MediaType = new MediaType("audio/ogg", ".ogg", [".ogg"]);
  static readonly MP4: MediaType = new MediaType("video/mp4", ".mp4", [".mp4"]);
  static readonly SMIL: MediaType = new MediaType("application/smil+xml", ".smil", [".smil"]);
  static readonly XPGT: MediaType = new MediaType("application/adobe-page-template+xml", ".xpgt", [".xpgt"]);
  static readonly PLS: MediaType = new MediaType("application/pls+xml", ".pls", [".pls"]);
  static readonly UNKNOWN: MediaType = new MediaType("application/octet-stream", "", [""]);

  static readonly mediaTypes: MediaType[] = [
    MediaTypes.XHTML, MediaTypes.EPUB, MediaTypes.JPG, MediaTypes.PNG, MediaTypes.GIF,
    MediaTypes.WEBP, MediaTypes.CSS, MediaTypes.SVG, MediaTypes.TTF, MediaTypes.NCX,
    MediaTypes.XPGT, MediaTypes.OPENTYPE, MediaTypes.WOFF, MediaTypes.SMIL, MediaTypes.PLS,
    MediaTypes.JAVASCRIPT, MediaTypes.MP3, MediaTypes.MP4, MediaTypes.OGG, MediaTypes.UNKNOWN,
  ];

  private static readonly mediaTypesByName: Map<string, MediaType> = MediaTypes.buildByName();

  /** LinkedHashMap 插入序 = mediaTypes 数组序（上游 static 块逐项 put）。 */
  private static buildByName(): Map<string, MediaType> {
    const byName: Map<string, MediaType> = new Map<string, MediaType>();
    for (let i: number = 0; i < MediaTypes.mediaTypes.length; i++) {
      byName.set(MediaTypes.mediaTypes[i].getName(), MediaTypes.mediaTypes[i]);
    }
    return byName;
  }

  /** MediaTypes.determineMediaType 逐行：按 values() 序遍历扩展名，endsWithIgnoreCase 命中即返回。 */
  static determineMediaType(filename: string | null): MediaType | null {
    MediaTypes.mediaTypesByName.forEach((mediaType: MediaType) => {
      // Map.forEach 无法提前 return；语义等价改写为 for-of（见 README「内部实现差异」）。
    });
    for (const mediaType of MediaTypes.mediaTypesByName.values()) {
      const extensions: string[] = mediaType.getExtensions();
      for (let i: number = 0; i < extensions.length; i++) {
        if (MediaTypes.endsWithIgnoreCase(filename, extensions[i])) {
          return mediaType;
        }
      }
    }
    return null;
  }

  static getMediaTypeByName(mediaTypeName: string | null): MediaType | null {
    if (mediaTypeName === null) {
      return null;
    }
    const found: MediaType | undefined = MediaTypes.mediaTypesByName.get(mediaTypeName);
    return found === undefined ? null : found;
  }

  /** util/StringUtil.endsWithIgnoreCase 逐行（isEmpty 先判 suffix 再判 source）。 */
  private static endsWithIgnoreCase(source: string | null, suffix: string | null): boolean {
    if (suffix === null || suffix.length === 0) {
      return true;
    }
    if (source === null || source.length === 0) {
      return false;
    }
    if (suffix.length > source.length) {
      return false;
    }
    return source.slice(source.length - suffix.length).toLowerCase().endsWith(suffix.toLowerCase());
  }
}

/** domain/Resource.java 的 identifier/title/href 面转写（data/Reader/stream 面不转，见 README「转写面（重要）」）。 */
export class Resource {
  private id: string | null = null;
  private title: string | null = null;
  private href: string;

  constructor(href: string) {
    // Resource(String href) = this(null, new byte[0], href, MediaTypes.determineMediaType(href))
    this.href = href;
  }

  getId(): string | null {
    return this.id;
  }

  setId(id: string | null): void {
    this.id = id;
  }

  getTitle(): string | null {
    return this.title;
  }

  setTitle(title: string | null): void {
    this.title = title;
  }

  getHref(): string {
    return this.href;
  }

  setHref(href: string): void {
    this.href = href;
  }

  getMediaType(): MediaType | null {
    return MediaTypes.determineMediaType(this.href);
  }

  getSize(): number {
    // data 在本转写面恒为空数组（new byte[0]）
    return 0;
  }
}

/** domain/ResourceReference.java 1:1。 */
export class ResourceReference {
  protected resource: Resource | null;

  constructor(resource: Resource | null) {
    this.resource = resource;
  }

  getResource(): Resource | null {
    return this.resource;
  }

  setResource(resource: Resource | null): void {
    this.resource = resource;
  }

  getResourceId(): string | null {
    const resource: Resource | null = this.resource;
    if (resource !== null) {
      return resource.getId();
    }
    return null;
  }
}

/** domain/TitledResourceReference.java 1:1（含 getResource() 写回 title 的上游副作用）。 */
export class TitledResourceReference extends ResourceReference {
  private fragmentId: string | null;
  private title: string | null;

  constructor(resource: Resource | null, title: string | null, fragmentId: string | null) {
    super(resource);
    this.title = title;
    this.fragmentId = fragmentId;
  }

  getFragmentId(): string | null {
    return this.fragmentId;
  }

  setFragmentId(fragmentId: string | null): void {
    this.fragmentId = fragmentId;
  }

  getTitle(): string | null {
    return this.title;
  }

  setTitle(title: string | null): void {
    this.title = title;
  }

  /** fragmentId 空白 -> resource.getHref()，否则 href + '#' + fragmentId。 */
  getCompleteHref(): string {
    if (isBlank(this.fragmentId)) {
      const resource: Resource | null = this.resource;
      return resource === null ? "" : resource.getHref();
    } else {
      const resource: Resource | null = this.resource;
      const base: string = resource === null ? "" : resource.getHref();
      return base + FRAGMENT_SEPARATOR_CHAR + this.fragmentId;
    }
  }

  setResourceWithFragment(resource: Resource | null, fragmentId: string | null): void {
    this.resource = resource;
    this.fragmentId = fragmentId;
  }

  setResource(resource: Resource | null): void {
    this.setResourceWithFragment(resource, null);
  }

  getResource(): Resource | null {
    // resource 为 null 时不设置标题（上游 getResource() 副作用）
    const resource: Resource | null = this.resource;
    if (resource !== null && this.title !== null) {
      resource.setTitle(this.title);
    }
    return resource;
  }
}

/** domain/TOCReference.java 1:1。 */
export class TOCReference extends TitledResourceReference {
  private children: string[] | null;
  private childrenRefs: TOCReference[] | null;

  constructor(title: string | null, resource: Resource | null, fragmentId: string | null, children: TOCReference[] | null) {
    super(resource, title, fragmentId);
    this.childrenRefs = children;
    this.children = null;
  }

  static of(title: string | null, resource: Resource | null): TOCReference {
    return new TOCReference(title, resource, null, new Array<TOCReference>());
  }

  static ofFragment(title: string | null, resource: Resource | null, fragmentId: string | null): TOCReference {
    return new TOCReference(title, resource, fragmentId, new Array<TOCReference>());
  }

  getChildren(): TOCReference[] | null {
    return this.childrenRefs;
  }

  addChildSection(childSection: TOCReference): TOCReference {
    let target: TOCReference[] | null = this.childrenRefs;
    if (target === null) {
      target = new Array<TOCReference>();
      this.childrenRefs = target;
    }
    target.push(childSection);
    return childSection;
  }

  setChildren(children: TOCReference[] | null): void {
    this.childrenRefs = children;
  }
}

/** domain/TableOfContents.java 1:1（addSection 两个重载 + addTOCReference + getAllUniqueResources + size + calculateDepth）。 */
export class TableOfContents {
  private static readonly DEFAULT_PATH_SEPARATOR: string = "/";
  private tocReferences: TOCReference[];

  constructor() {
    this.tocReferences = new Array<TOCReference>();
  }

  static of(tocReferences: TOCReference[]): TableOfContents {
    const toc: TableOfContents = new TableOfContents();
    toc.tocReferences = tocReferences;
    return toc;
  }

  getTocReferences(): TOCReference[] {
    return this.tocReferences;
  }

  setTocReferences(tocReferences: TOCReference[]): void {
    this.tocReferences = tocReferences;
  }

  /** addSection(resource, path) = addSection(resource, path, DEFAULT_PATH_SEPARATOR)。 */
  addSectionByPath(resource: Resource | null, path: string): TOCReference | null {
    return this.addSectionByPathSep(resource, path, TableOfContents.DEFAULT_PATH_SEPARATOR);
  }

  addSectionByPathSep(resource: Resource | null, path: string, pathSeparator: string): TOCReference | null {
    const pathElements: string[] = TableOfContents.javaSplit(path, pathSeparator);
    return this.addSection(resource, pathElements);
  }

  /** Java String.split(sep) 的 limit=0 语义：无匹配返回单元素数组，否则去尾部空串。 */
  private static javaSplit(text: string, sep: string): string[] {
    const parts: string[] = text.split(sep);
    if (parts.length === 1) {
      return parts;
    }
    let end: number = parts.length;
    while (end > 0 && parts[end - 1] === "") {
      end -= 1;
    }
    return parts.slice(0, end);
  }

  private static findTocReferenceByTitle(title: string, tocReferences: TOCReference[]): TOCReference | null {
    for (let i: number = 0; i < tocReferences.length; i++) {
      const tocReference: TOCReference = tocReferences[i];
      const refTitle: string | null = tocReference.getTitle();
      if (title === refTitle) {
        return tocReference;
      }
    }
    return null;
  }

  addSection(resource: Resource | null, pathElements: string[] | null): TOCReference | null {
    if (pathElements === null || pathElements.length === 0) {
      return null;
    }
    let result: TOCReference | null = null;
    let currentTocReferences: TOCReference[] = this.tocReferences;
    for (let i: number = 0; i < pathElements.length; i++) {
      const currentTitle: string = pathElements[i];
      result = TableOfContents.findTocReferenceByTitle(currentTitle, currentTocReferences);
      if (result === null) {
        result = TOCReference.of(currentTitle, null);
        currentTocReferences.push(result);
      }
      const children: TOCReference[] | null = result.getChildren();
      currentTocReferences = children === null ? new Array<TOCReference>() : children;
    }
    result.setResource(resource);
    return result;
  }

  addSectionIndexed(resource: Resource | null, pathElements: number[] | null, sectionTitlePrefix: string, sectionNumberSeparator: string): TOCReference | null {
    if (pathElements === null || pathElements.length === 0) {
      return null;
    }
    let result: TOCReference | null = null;
    let currentTocReferences: TOCReference[] = this.tocReferences;
    for (let i: number = 0; i < pathElements.length; i++) {
      const currentIndex: number = pathElements[i];
      // 上游边界：currentIndex > 0 && currentIndex < size-1 才取；其余 null 重建
      if (currentIndex > 0 && currentIndex < currentTocReferences.length - 1) {
        result = currentTocReferences[currentIndex];
      } else {
        result = null;
      }
      if (result === null) {
        this.paddTocReferences(currentTocReferences, pathElements, i, sectionTitlePrefix, sectionNumberSeparator);
        result = currentTocReferences[currentIndex];
      }
      const children: TOCReference[] | null = result.getChildren();
      currentTocReferences = children === null ? new Array<TOCReference>() : children;
    }
    result.setResource(resource);
    return result;
  }

  private paddTocReferences(currentTocReferences: TOCReference[], pathElements: number[], pathPos: number, sectionPrefix: string, sectionNumberSeparator: string): void {
    for (let i: number = currentTocReferences.length; i <= pathElements[pathPos]; i++) {
      const sectionTitle: string = this.createSectionTitle(pathElements, pathPos, i, sectionPrefix, sectionNumberSeparator);
      currentTocReferences.push(TOCReference.of(sectionTitle, null));
    }
  }

  private createSectionTitle(pathElements: number[], pathPos: number, lastPos: number, sectionPrefix: string, sectionNumberSeparator: string): string {
    let title: string = sectionPrefix;
    for (let i: number = 0; i < pathPos; i++) {
      if (i > 0) {
        title += sectionNumberSeparator;
      }
      title += String(pathElements[i] + 1);
    }
    if (pathPos > 0) {
      title += sectionNumberSeparator;
    }
    title += String(lastPos + 1);
    return title;
  }

  addTocReference(tocReference: TOCReference): TOCReference {
    this.tocReferences.push(tocReference);
    return tocReference;
  }

  getAllUniqueResources(): Resource[] {
    const uniqueHrefs: Set<string> = new Set<string>();
    const result: Resource[] = new Array<Resource>();
    this.collectUnique(uniqueHrefs, result, this.tocReferences);
    return result;
  }

  private collectUnique(uniqueHrefs: Set<string>, result: Resource[], tocReferences: TOCReference[]): void {
    for (let i: number = 0; i < tocReferences.length; i++) {
      const tocReference: TOCReference = tocReferences[i];
      const resource: Resource | null = tocReference.getResource();
      if (resource !== null && !uniqueHrefs.has(resource.getHref())) {
        uniqueHrefs.add(resource.getHref());
        result.push(resource);
      }
      this.collectUnique(uniqueHrefs, result, tocReference.getChildren() ?? new Array<TOCReference>());
    }
  }

  size(): number {
    return this.getTotalSize(this.tocReferences);
  }

  private getTotalSize(tocReferences: TOCReference[]): number {
    let result: number = tocReferences.length;
    for (let i: number = 0; i < tocReferences.length; i++) {
      result += this.getTotalSize(tocReferences[i].getChildren() ?? new Array<TOCReference>());
    }
    return result;
  }

  calculateDepth(): number {
    return this.calculateDepthOf(this.tocReferences, 0);
  }

  private calculateDepthOf(tocReferences: TOCReference[], currentDepth: number): number {
    let maxChildDepth: number = 0;
    for (let i: number = 0; i < tocReferences.length; i++) {
      const childDepth: number = this.calculateDepthOf(tocReferences[i].getChildren() ?? new Array<TOCReference>(), 1);
      if (childDepth > maxChildDepth) {
        maxChildDepth = childDepth;
      }
    }
    return currentDepth + maxChildDepth;
  }
}
