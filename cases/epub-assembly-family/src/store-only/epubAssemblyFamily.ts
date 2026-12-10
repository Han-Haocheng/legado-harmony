// 转写自 modules/book/src/main/java/me/ag2s/epublib 的装配族（本 case 的 13 文件闭包；
// includeLoc 2430 / coupledLoc 0 / manualExtractions 1 stub + 1 replacement / unresolved 全 external）。
// 三层判定（arkts-three-layer-spec §2）：Q1 无画像素/算位置 -> 非第三层；Q2 资源索引 + 装配结构 = 数据 -> 数据/模型 1:1 面。
// 类名 / 字段名 / 方法名逐字对齐上游；允许不同的只有内部实现（见 README「差异登记」）。
// 转写面裁定（步 11b）：**闭包子集转写**——只转被测主体真正消费的声明；Resource.getReader 的
// XmlStreamReader IO 面在闭包内已被裁剪（prepare.mjs），TS 版 getReader 按同签名 throw（见 README）。
// TableOfContents / TOCReference / TitledResourceReference / ResourceReference / Resource(id/title/href 面) /
// MediaType / MediaTypes 与 cases/epub-toc-domain/src/epubTocDomain.ts 同源转写（同一上游 1:1 面，判据同源）。

/** Constants.java:13 逐行转写：FRAGMENT_SEPARATOR_CHAR = '#'。 */
const FRAGMENT_SEPARATOR_CHAR: string = "#";

/** util/StringUtil.isEmpty 逐行转写。 */
function isEmpty(text: string | null): boolean {
  return text === null || text === undefined || text.length === 0;
}

/** util/StringUtil.isBlank 逐行转写（isEmpty + Character.isWhitespace 循环；TS 用 charCodeAt 等价）。 */
export function isBlank(text: string | null): boolean {
  if (isEmpty(text)) {
    return true;
  }
  for (let i: number = 0; i < (text as string).length; i++) {
    const c: number = (text as string).charCodeAt(i);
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

/** StringUtil.isNotBlank。 */
export function isNotBlank(text: string | null): boolean {
  return !isBlank(text);
}

/** util/StringUtil.substringBefore(char)。 */
export function substringBefore(text: string | null, separator: string): string | null {
  if (isEmpty(text)) {
    return text;
  }
  const sepPos: number = (text as string).indexOf(separator);
  if (sepPos < 0) {
    return text;
  }
  return (text as string).substring(0, sepPos);
}

/** util/StringUtil.substringBeforeLast(char)。 */
export function substringBeforeLast(text: string | null, separator: string): string | null {
  if (isEmpty(text)) {
    return text;
  }
  const cPos: number = (text as string).lastIndexOf(separator);
  if (cPos < 0) {
    return text;
  }
  return (text as string).substring(0, cPos);
}

/** util/StringUtil.substringAfterLast(char)。 */
export function substringAfterLast(text: string | null, separator: string): string {
  if (isEmpty(text)) {
    return "";
  }
  const cPos: number = (text as string).lastIndexOf(separator);
  if (cPos < 0) {
    return "";
  }
  return (text as string).substring(cPos + 1);
}

/** util/StringUtil.substringAfter(char)。 */
function substringAfter(text: string, separator: string): string {
  if (isEmpty(text)) {
    return "";
  }
  const cPos: number = text.indexOf(separator);
  if (cPos < 0) {
    return "";
  }
  return text.substring(cPos + 1);
}

/** util/StringUtil.startsWithIgnoreCase。 */
function startsWithIgnoreCase(source: string | null, prefix: string): boolean {
  if (isEmpty(prefix)) {
    return true;
  }
  if (isEmpty(source)) {
    return false;
  }
  if (prefix.length > (source as string).length) {
    return false;
  }
  return (source as string).substring(0, prefix.length).toLowerCase().startsWith(prefix.toLowerCase());
}

/** util/StringUtil.endsWithIgnoreCase。 */
function endsWithIgnoreCase(source: string | null, suffix: string): boolean {
  if (isEmpty(suffix)) {
    return true;
  }
  if (isEmpty(source)) {
    return false;
  }
  if (suffix.length > (source as string).length) {
    return false;
  }
  return (source as string).substring((source as string).length - suffix.length).toLowerCase().endsWith(suffix.toLowerCase());
}

/** util/StringUtil.toString(Object...)：null 值打印 <null>，其余加单引号。 */
function stringUtilToString(keyValues: (string | number | null)[]): string {
  const result: string[] = [];
  result.push("[");
  for (let i: number = 0; i < keyValues.length; i += 2) {
    if (i > 0) {
      result.push(", ");
    }
    result.push(String(keyValues[i]));
    result.push(": ");
    const value: string | number | null = i + 1 < keyValues.length ? keyValues[i + 1] : null;
    if (value === null) {
      result.push("<null>");
    } else {
      result.push("'" + String(value) + "'");
    }
  }
  result.push("]");
  return result.join("");
}

/** Character.isJavaIdentifierStart 的 ASCII 等价（本切片输入全 ASCII；README 已登记）。 */
function isJavaIdentifierStart(c: string): boolean {
  return (c >= "A" && c <= "Z") || (c >= "a" && c <= "z") || c === "_" || c === "$";
}

/** domain/MediaType.java 1:1。 */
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

/** domain/MediaTypes.java 1:1。 */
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

  private static buildByName(): Map<string, MediaType> {
    const byName: Map<string, MediaType> = new Map<string, MediaType>();
    for (let i: number = 0; i < MediaTypes.mediaTypes.length; i++) {
      byName.set(MediaTypes.mediaTypes[i].getName(), MediaTypes.mediaTypes[i]);
    }
    return byName;
  }

  static isBitmapImage(mediaType: MediaType | null): boolean {
    return mediaType === MediaTypes.JPG || mediaType === MediaTypes.PNG ||
      mediaType === MediaTypes.GIF || mediaType === MediaTypes.WEBP;
  }

  static isImage(mediaType: MediaType | null): boolean {
    return mediaType === MediaTypes.JPG || mediaType === MediaTypes.PNG ||
      mediaType === MediaTypes.GIF || mediaType === MediaTypes.SVG || mediaType === MediaTypes.WEBP;
  }

  static determineMediaType(filename: string): MediaType | null {
    for (const mediaType of MediaTypes.mediaTypesByName.values()) {
      const extensions: string[] = mediaType.getExtensions();
      for (let i: number = 0; i < extensions.length; i++) {
        if (endsWithIgnoreCase(filename, extensions[i])) {
          return mediaType;
        }
      }
    }
    return null;
  }

  static getMediaTypeByName(mediaTypeName: string): MediaType | null {
    const found: MediaType | undefined = MediaTypes.mediaTypesByName.get(mediaTypeName);
    return found === undefined ? null : found;
  }
}

/** domain/Resource.java 1:1（getReader 为已裁剪 IO 面的同签名替身）。 */
export class Resource {
  private id: string | null;
  private title: string | null = null;
  private href: string | null;
  private properties: string | null = null;
  protected readonly originalHref: string | null;
  private mediaType: MediaType | null;
  private inputEncoding: string | null;
  protected data: string;

  // Java 主构造 Resource(String id, byte[] data, String href, MediaType mediaType, String inputEncoding)；
  // 4 参重载 = inputEncoding 补 CHARACTER_ENCODING；1/2 参重载（href/字节数组面）不经本构造（见 README 未覆盖清单）。
  constructor(id: string | null, data: string, href: string | null, mediaType: MediaType | null, inputEncoding: string | null = "UTF-8") {
    this.id = id;
    this.data = data;
    this.href = href;
    this.originalHref = href;
    this.mediaType = mediaType;
    this.inputEncoding = inputEncoding;
  }

  getReader(): never {
    throw new Error("getReader: trimmed IO surface (XmlStreamReader chain excluded from closure)");
  }

  getSize(): number {
    return this.data.length;
  }

  close(): void {
  }

  getData(): string {
    return this.data;
  }

  setData(data: string): void {
    this.data = data;
  }

  getTitle(): string | null {
    return this.title;
  }

  setTitle(title: string | null): void {
    this.title = title;
  }

  getId(): string | null {
    return this.id;
  }

  setId(id: string): void {
    this.id = id;
  }

  getHref(): string | null {
    return this.href;
  }

  setHref(href: string | null): void {
    this.href = href;
  }

  getInputEncoding(): string | null {
    return this.inputEncoding;
  }

  setInputEncoding(encoding: string | null): void {
    this.inputEncoding = encoding;
  }

  getMediaType(): MediaType | null {
    return this.mediaType;
  }

  setMediaType(mediaType: MediaType | null): void {
    this.mediaType = mediaType;
  }

  getProperties(): string | null {
    return this.properties;
  }

  setProperties(properties: string | null): void {
    this.properties = properties;
  }

  equals(resourceObject: Object | null): boolean {
    if (!(resourceObject instanceof Resource)) {
      return false;
    }
    return this.href === (resourceObject as Resource).getHref();
  }

  toString(): string {
    return stringUtilToString([
      "id", this.id,
      "title", this.title,
      "encoding", this.inputEncoding,
      "mediaType", this.mediaType === null ? null : this.mediaType.toString(),
      "href", this.href,
      "size", this.data === null ? 0 : this.data.length,
    ]);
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
    if (this.resource !== null) {
      return this.resource.getId();
    }
    return null;
  }
}

/** domain/TitledResourceReference.java 1:1。 */
export class TitledResourceReference extends ResourceReference {
  private fragmentId: string | null;
  private title: string | null;

  constructor(resource: Resource | null, title: string | null, fragmentId: string | null = null) {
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

  getCompleteHref(): string | null {
    if (isBlank(this.fragmentId)) {
      return (this.resource as Resource).getHref();
    }
    return (this.resource as Resource).getHref() + FRAGMENT_SEPARATOR_CHAR + this.fragmentId;
  }

  getResource(): Resource | null {
    if (this.resource !== null && this.title !== null) {
      (this.resource as Resource).setTitle(this.title);
    }
    return this.resource;
  }

  setResource(resource: Resource | null, fragmentId?: string | null): void {
    super.setResource(resource);
    this.fragmentId = fragmentId === undefined ? null : fragmentId;
  }
}

/** domain/TOCReference.java 1:1。 */
export class TOCReference extends TitledResourceReference {
  private children: TOCReference[];

  constructor(name: string | null, resource: Resource | null, fragmentId?: string | null, children?: TOCReference[]) {
    super(resource, name, fragmentId === undefined ? null : fragmentId);
    this.children = children === undefined ? new Array<TOCReference>() : children;
  }

  getChildren(): TOCReference[] {
    return this.children;
  }

  addChildSection(childSection: TOCReference): TOCReference {
    this.children.push(childSection);
    return childSection;
  }

  setChildren(children: TOCReference[]): void {
    this.children = children;
  }
}

/** domain/TableOfContents.java 1:1（三个 addSection 族 + addTOCReference + getAllUniqueResources + size + calculateDepth）。 */
export class TableOfContents {
  static readonly DEFAULT_PATH_SEPARATOR: string = "/";

  private tocReferences: TOCReference[];

  constructor(tocReferences?: TOCReference[]) {
    this.tocReferences = tocReferences === undefined ? new Array<TOCReference>() : tocReferences;
  }

  getTocReferences(): TOCReference[] {
    return this.tocReferences;
  }

  setTocReferences(tocReferences: TOCReference[]): void {
    this.tocReferences = tocReferences;
  }

  addSection(resource: Resource, path: string | string[], pathSeparator?: string): TOCReference | null {
    if (typeof path === "string") {
      return this.addSection(resource, path.split(pathSeparator === undefined ? TableOfContents.DEFAULT_PATH_SEPARATOR : pathSeparator));
    }
    const pathElements: string[] = path;
    if (pathElements === null || pathElements.length === 0) {
      return null;
    }
    let result: TOCReference | null = null;
    let currentTocReferences: TOCReference[] = this.tocReferences;
    for (let i: number = 0; i < pathElements.length; i++) {
      const currentTitle: string = pathElements[i];
      result = TableOfContents.findTocReferenceByTitle(currentTitle, currentTocReferences);
      if (result === null) {
        result = new TOCReference(currentTitle, null);
        currentTocReferences.push(result);
      }
      currentTocReferences = result.getChildren();
    }
    (result as TOCReference).setResource(resource, null);
    return result;
  }

  addSectionIndexed(resource: Resource, pathElements: number[], sectionTitlePrefix: string, sectionNumberSeparator: string): TOCReference | null {
    if (pathElements === null || pathElements.length === 0) {
      return null;
    }
    let result: TOCReference | null = null;
    let currentTocReferences: TOCReference[] = this.tocReferences;
    for (let i: number = 0; i < pathElements.length; i++) {
      const currentIndex: number = pathElements[i];
      if (currentIndex > 0 && currentIndex < currentTocReferences.length - 1) {
        result = currentTocReferences[currentIndex];
      } else {
        result = null;
      }
      if (result === null) {
        this.paddTOCReferences(currentTocReferences, pathElements, i, sectionTitlePrefix, sectionNumberSeparator);
        result = currentTocReferences[currentIndex];
      }
      currentTocReferences = result.getChildren();
    }
    (result as TOCReference).setResource(resource, null);
    return result;
  }

  private paddTOCReferences(currentTocReferences: TOCReference[], pathElements: number[], pathPos: number, sectionPrefix: string, sectionNumberSeparator: string): void {
    for (let i: number = currentTocReferences.length; i <= pathElements[pathPos]; i++) {
      const sectionTitle: string = TableOfContents.createSectionTitle(pathElements, pathPos, i, sectionPrefix, sectionNumberSeparator);
      currentTocReferences.push(new TOCReference(sectionTitle, null));
    }
  }

  private static createSectionTitle(pathElements: number[], pathPos: number, lastPos: number, sectionPrefix: string, sectionNumberSeparator: string): string {
    const title: string[] = [sectionPrefix];
    for (let i: number = 0; i < pathPos; i++) {
      if (i > 0) {
        title.push(sectionNumberSeparator);
      }
      title.push(String(pathElements[i] + 1));
    }
    if (pathPos > 0) {
      title.push(sectionNumberSeparator);
    }
    title.push(String(lastPos + 1));
    return title.join("");
  }

  addTOCReference(tocReference: TOCReference): TOCReference {
    this.tocReferences.push(tocReference);
    return tocReference;
  }

  getAllUniqueResources(): Resource[] {
    const uniqueHrefs: Set<string> = new Set<string>();
    const result: Resource[] = [];
    TableOfContents.getAllUniqueResources(uniqueHrefs, result, this.tocReferences);
    return result;
  }

  private static getAllUniqueResources(uniqueHrefs: Set<string>, result: Resource[], tocReferences: TOCReference[]): void {
    for (const tocReference of tocReferences) {
      const resource: Resource | null = tocReference.getResource();
      if (resource !== null && !uniqueHrefs.has(resource.getHref() as string)) {
        uniqueHrefs.add(resource.getHref() as string);
        result.push(resource);
      }
      TableOfContents.getAllUniqueResources(uniqueHrefs, result, tocReference.getChildren());
    }
  }

  size(): number {
    return TableOfContents.getTotalSize(this.tocReferences);
  }

  private static getTotalSize(tocReferences: TOCReference[]): number {
    let result: number = tocReferences.length;
    for (const tocReference of tocReferences) {
      result += TableOfContents.getTotalSize(tocReference.getChildren());
    }
    return result;
  }

  calculateDepth(): number {
    return TableOfContents.calculateDepth(this.tocReferences, 0);
  }

  private static calculateDepth(tocReferences: TOCReference[], currentDepth: number): number {
    let maxChildDepth: number = 0;
    for (const tocReference of tocReferences) {
      const childDepth: number = TableOfContents.calculateDepth(tocReference.getChildren(), 1);
      if (childDepth > maxChildDepth) {
        maxChildDepth = childDepth;
      }
    }
    return currentDepth + maxChildDepth;
  }

  private static findTocReferenceByTitle(title: string, tocReferences: TOCReference[]): TOCReference | null {
    for (const tocReference of tocReferences) {
      const refTitle: string | null = tocReference.getTitle();
      if (refTitle !== null && refTitle === title) {
        return tocReference;
      }
    }
    return null;
  }
}

/** domain/SpineReference.java 1:1（linear 默认 true）。 */
export class SpineReference extends ResourceReference {
  private linear: boolean;

  constructor(resource: Resource | null, linear: boolean = true) {
    super(resource);
    this.linear = linear;
  }

  isLinear(): boolean {
    return this.linear;
  }

  setLinear(linear: boolean): void {
    this.linear = linear;
  }
}

/** domain/Spine.java 1:1。 */
export class Spine {
  private tocResource: Resource | null = null;
  private spineReferences: SpineReference[];

  // Java 重载 Spine() / Spine(TableOfContents) / Spine(List<SpineReference>)；
  // Resource[] 无上游构造（SpineReference 才是列表元素类型），不设该分支。
  constructor(source?: TableOfContents | SpineReference[] | null) {
    if (source instanceof TableOfContents) {
      this.spineReferences = Spine.createSpineReferences(source.getAllUniqueResources());
      return;
    }
    if (source !== undefined && source !== null) {
      this.spineReferences = source;
      return;
    }
    this.spineReferences = new Array<SpineReference>();
  }

  static createSpineReferences(resources: Resource[]): SpineReference[] {
    const result: SpineReference[] = [];
    for (const resource of resources) {
      result.push(new SpineReference(resource));
    }
    return result;
  }

  getSpineReferences(): SpineReference[] {
    return this.spineReferences;
  }

  setSpineReferences(spineReferences: SpineReference[]): void {
    this.spineReferences = spineReferences;
  }

  getResource(index: number): Resource | null {
    if (index < 0 || index >= this.spineReferences.length) {
      return null;
    }
    return this.spineReferences[index].getResource();
  }

  findFirstResourceById(resourceId: string | null): number {
    if (isBlank(resourceId)) {
      return -1;
    }
    for (let i: number = 0; i < this.spineReferences.length; i++) {
      const spineReference: SpineReference = this.spineReferences[i];
      if (resourceId === spineReference.getResourceId()) {
        return i;
      }
    }
    return -1;
  }

  addSpineReference(spineReference: SpineReference): SpineReference {
    this.spineReferences.push(spineReference);
    return spineReference;
  }

  addResource(resource: Resource): SpineReference {
    return this.addSpineReference(new SpineReference(resource));
  }

  size(): number {
    return this.spineReferences.length;
  }

  setTocResource(tocResource: Resource | null): void {
    this.tocResource = tocResource;
  }

  getTocResource(): Resource | null {
    return this.tocResource;
  }

  getResourceIndex(currentResource: Resource | string | null): number {
    if (currentResource === null) {
      return -1;
    }
    if (currentResource instanceof Resource) {
      return this.getResourceIndex((currentResource as Resource).getHref() as string | null);
    }
    const resourceHref: string | null = currentResource;
    let result: number = -1;
    if (isBlank(resourceHref)) {
      return result;
    }
    for (let i: number = 0; i < this.spineReferences.length; i++) {
      if (resourceHref === (this.spineReferences[i].getResource() as Resource).getHref()) {
        result = i;
        break;
      }
    }
    return result;
  }

  isEmpty(): boolean {
    return this.spineReferences.length === 0;
  }
}

/** domain/GuideReference.java 1:1（类型常量表 + type 小写归一）。 */
export class GuideReference extends TitledResourceReference {
  static readonly COVER: string = "cover";
  static readonly TITLE_PAGE: string = "title-page";
  static readonly TOC: string = "toc";
  static readonly INDEX: string = "index";
  static readonly GLOSSARY: string = "glossary";
  static readonly ACKNOWLEDGEMENTS: string = "acknowledgements";
  static readonly BIBLIOGRAPHY: string = "bibliography";
  static readonly COLOPHON: string = "colophon";
  static readonly COPYRIGHT_PAGE: string = "copyright-page";
  static readonly DEDICATION: string = "dedication";
  static readonly EPIGRAPH: string = "epigraph";
  static readonly FOREWORD: string = "foreword";
  static readonly LOI: string = "loi";
  static readonly LOT: string = "lot";
  static readonly NOTES: string = "notes";
  static readonly PREFACE: string = "preface";
  static readonly TEXT: string = "text";

  private type: string | null;

  constructor(resource: Resource | null, title?: string | null);
  constructor(resource: Resource | null, type: string | null, title: string | null, fragmentId?: string | null);
  constructor(resource: Resource | null, arg2?: string | null, arg3?: string | null, fragmentId?: string | null) {
    if (arg3 === undefined) {
      super(resource, arg2 === undefined ? null : arg2, null);
      this.type = null;
      return;
    }
    super(resource, arg3, fragmentId === undefined ? null : fragmentId);
    this.type = isNotBlank(arg2) ? (arg2 as string).toLowerCase() : null;
  }

  getType(): string | null {
    return this.type;
  }

  setType(type: string | null): void {
    this.type = type;
  }
}

/** domain/Guide.java 1:1（references + coverPageIndex 缓存语义）。 */
export class Guide {
  static readonly DEFAULT_COVER_TITLE: string = GuideReference.COVER;

  private references: GuideReference[] = new Array<GuideReference>();
  private static readonly COVERPAGE_NOT_FOUND: number = -1;
  private static readonly COVERPAGE_UNITIALIZED: number = -2;
  private coverPageIndex: number = -1;

  getReferences(): GuideReference[] {
    return this.references;
  }

  setReferences(references: GuideReference[]): void {
    this.references = references;
    this.uncheckCoverPage();
  }

  private uncheckCoverPage(): void {
    this.coverPageIndex = Guide.COVERPAGE_UNITIALIZED;
  }

  getCoverReference(): GuideReference | null {
    this.checkCoverPage();
    if (this.coverPageIndex >= 0) {
      return this.references[this.coverPageIndex];
    }
    return null;
  }

  setCoverReference(guideReference: GuideReference): number {
    if (this.coverPageIndex >= 0) {
      this.references[this.coverPageIndex] = guideReference;
    } else {
      this.references.unshift(guideReference);
      this.coverPageIndex = 0;
    }
    return this.coverPageIndex;
  }

  private checkCoverPage(): void {
    if (this.coverPageIndex === Guide.COVERPAGE_UNITIALIZED) {
      this.initCoverPage();
    }
  }

  private initCoverPage(): void {
    let result: number = Guide.COVERPAGE_NOT_FOUND;
    for (let i: number = 0; i < this.references.length; i++) {
      const guideReference: GuideReference = this.references[i];
      if ((guideReference.getType() as string) === GuideReference.COVER) {
        result = i;
        break;
      }
    }
    this.coverPageIndex = result;
  }

  getCoverPage(): Resource | null {
    const guideReference: GuideReference | null = this.getCoverReference();
    if (guideReference === null) {
      return null;
    }
    return guideReference.getResource();
  }

  setCoverPage(coverPage: Resource | null): void {
    const coverpageGuideReference: GuideReference = new GuideReference(coverPage, GuideReference.COVER, Guide.DEFAULT_COVER_TITLE);
    this.setCoverReference(coverpageGuideReference);
  }

  addReference(reference: GuideReference): ResourceReference {
    this.references.push(reference);
    this.uncheckCoverPage();
    return reference;
  }

  getGuideReferencesByType(referenceTypeName: string): GuideReference[] {
    const result: GuideReference[] = [];
    for (const guideReference of this.references) {
      if (referenceTypeName.toLowerCase() === (guideReference.getType() as string).toLowerCase()) {
        result.push(guideReference);
      }
    }
    return result;
  }
}

/** javaStringHash：JDK String.hashCode 的 32 位有符号等价。 */
export function javaStringHash(s: string): number {
  let h: number = 0;
  for (let i: number = 0; i < s.length; i++) {
    h = (Math.imul(31, h) + s.charCodeAt(i)) | 0;
  }
  return h;
}

/**
 * Java 8+ HashMap 迭代序模拟：容量 16 起、负载 0.75 的 2 的幂；桶内按插入序（新元素追加表尾）。
 * 树化阈值 8：本切片每个 map 的同桶链 < 8，不触红黑树化（README「差异登记」已写明失效范围）。
 */
export function javaHashMapOrder<T>(keys: string[], get: (key: string) => T): T[] {
  let capacity: number = 16;
  while (keys.length > capacity * 0.75) {
    capacity = capacity * 2;
  }
  const buckets: string[][] = [];
  for (let i: number = 0; i < capacity; i++) {
    buckets.push([]);
  }
  for (const key of keys) {
    buckets[(javaStringHash(key) ^ (javaStringHash(key) >>> 16)) & (capacity - 1)].push(key);
  }
  const ordered: T[] = [];
  for (const bucket of buckets) {
    for (const key of bucket) {
      ordered.push(get(key));
    }
  }
  return ordered;
}

/** domain/Resources.java 1:1（id/href 修复族 + 查找族 + data-URI 分支；HashMap 遍历序按 javaHashMapOrder 模拟）。 */
export class Resources {
  private static readonly IMAGE_PREFIX: string = "image_";
  private static readonly ITEM_PREFIX: string = "item_";
  private lastId: number = 1;

  private resources: Map<string, Resource> = new Map<string, Resource>();
  private readonly resourcesById: Map<string, Resource> = new Map<string, Resource>();

  add(resource: Resource): Resource {
    this.fixResourceHref(resource);
    this.fixResourceId(resource);
    this.resources.set(resource.getHref() as string, resource);
    this.resourcesById.set(resource.getId() as string, resource);
    return resource;
  }

  fixResourceId(resource: Resource): void {
    let resourceId: string | null = resource.getId();
    if (isBlank(resource.getId())) {
      resourceId = substringBeforeLast(resource.getHref() as string, ".");
      resourceId = substringAfterLast(resourceId as string, "/");
    }
    resourceId = this.makeValidId(resourceId as string, resource);
    if (isBlank(resourceId) || this.containsId(resourceId as string)) {
      resourceId = this.createUniqueResourceId(resource);
    }
    resource.setId(resourceId as string);
  }

  private makeValidId(resourceId: string, resource: Resource): string {
    if (isNotBlank(resourceId) && !isJavaIdentifierStart(resourceId.charAt(0))) {
      resourceId = this.getResourceItemPrefix(resource) + resourceId;
    }
    return resourceId;
  }

  private getResourceItemPrefix(resource: Resource): string {
    if (MediaTypes.isBitmapImage(resource.getMediaType())) {
      return Resources.IMAGE_PREFIX;
    }
    return Resources.ITEM_PREFIX;
  }

  private createUniqueResourceId(resource: Resource): string {
    let counter: number = this.lastId;
    if (counter === 2147483647) {
      if (this.resources.size === 2147483647) {
        throw new Error("Resources contains " + 2147483647 + " elements: no new elements can be added");
      }
      counter = 1;
    }
    const prefix: string = this.getResourceItemPrefix(resource);
    let result: string = prefix + counter;
    while (this.containsId(result)) {
      counter = counter + 1;
      result = prefix + counter;
    }
    this.lastId = counter;
    return result;
  }

  containsId(id: string | null): boolean {
    if (isBlank(id)) {
      return false;
    }
    return this.resourcesById.has(id as string);
  }

  getById(id: string | null): Resource | null {
    if (isBlank(id)) {
      return null;
    }
    const found: Resource | undefined = this.resourcesById.get(id as string);
    return found === undefined ? null : found;
  }

  getByProperties(properties: string | null): Resource | null {
    if (isBlank(properties)) {
      return null;
    }
    for (const resource of this.valuesInHashMapOrder()) {
      if (properties === resource.getProperties()) {
        return resource;
      }
    }
    return null;
  }

  remove(href: string): Resource | null {
    const found: Resource | undefined = this.resources.get(href);
    this.resources.delete(href);
    return found === undefined ? null : found;
  }

  private fixResourceHref(resource: Resource): void {
    if (isNotBlank(resource.getHref()) && !this.resources.has(resource.getHref() as string)) {
      return;
    }
    if (isBlank(resource.getHref())) {
      if (resource.getMediaType() === null) {
        throw new Error("Resource must have either a MediaType or a href");
      }
      let i: number = 1;
      let href: string = this.createHref(resource.getMediaType() as MediaType, i);
      while (this.resources.has(href)) {
        i = i + 1;
        href = this.createHref(resource.getMediaType() as MediaType, i);
      }
      resource.setHref(href);
    }
  }

  private createHref(mediaType: MediaType, counter: number): string {
    if (MediaTypes.isBitmapImage(mediaType)) {
      return Resources.IMAGE_PREFIX + counter + mediaType.getDefaultExtension();
    }
    return Resources.ITEM_PREFIX + counter + mediaType.getDefaultExtension();
  }

  isEmpty(): boolean {
    return this.resources.size === 0;
  }

  size(): number {
    return this.resources.size;
  }

  getResourceMap(): Map<string, Resource> {
    return this.resources;
  }

  getAll(): Resource[] {
    return this.valuesInHashMapOrder();
  }

  notContainsByHref(href: string | null): boolean {
    if (isBlank(href)) {
      return true;
    }
    return !this.resources.has(substringBefore(href as string, FRAGMENT_SEPARATOR_CHAR) as string);
  }

  containsByHref(href: string | null): boolean {
    return !this.notContainsByHref(href);
  }

  set(resources: Resource[] | Map<string, Resource>): void {
    if (Array.isArray(resources)) {
      this.resources.clear();
      this.resourcesById.clear();
      this.addAll(resources as Resource[]);
      return;
    }
    const map: Map<string, Resource> = resources as Map<string, Resource>;
    this.resources = new Map<string, Resource>(map);
    this.resourcesById.clear();
    for (const resource of javaHashMapOrder([...map.keys()], (k: string) => map.get(k) as Resource)) {
      this.resourcesById.set(resource.getId() as string, resource);
    }
  }

  addAll(resources: Resource[]): void {
    for (const resource of resources) {
      this.add(resource);
    }
  }

  getByIdOrHref(idOrHref: string): Resource | null {
    const byId: Resource | null = this.getById(idOrHref);
    if (byId === null) {
      return this.getByHref(idOrHref);
    }
    return byId;
  }

  getByHref(href: string | null): Resource | null {
    if (isBlank(href)) {
      return null;
    }
    const h: string = substringBefore(href as string, FRAGMENT_SEPARATOR_CHAR) as string;
    if (!startsWithIgnoreCase(h, "data")) {
      const found: Resource | undefined = this.resources.get(h);
      return found === undefined ? null : found;
    }
    // dataUriRegex = data:([\w/\-\.]+);base64,(.*)（上游 Pattern.find() 语义；输入自产全匹配）
    const m: RegExpMatchArray | null = h.match(/^data:([\w/\-\.]+);base64,(.*)$/);
    if (m !== null) {
      const dataUriMediaTypeString: string = m[1];
      const dataUriMediaType: MediaType = new MediaType(dataUriMediaTypeString, "." + substringAfterLast(dataUriMediaTypeString, "/"));
      const dataUriData: string = base64Decode(m[2]);
      return new Resource(null, dataUriData, null, dataUriMediaType);
    }
    const fallback: Resource | undefined = this.resources.get(h);
    return fallback === undefined ? null : fallback;
  }

  findFirstResourceByMediaType(mediaType: MediaType | null): Resource | null {
    return Resources.findFirstResourceByMediaType(this.valuesInHashMapOrder(), mediaType);
  }

  static findFirstResourceByMediaType(resources: Resource[], mediaType: MediaType | null): Resource | null {
    for (const resource of resources) {
      if (resource.getMediaType() === mediaType) {
        return resource;
      }
    }
    return null;
  }

  getResourcesByMediaType(mediaType: MediaType | null): Resource[] {
    const result: Resource[] = [];
    if (mediaType === null) {
      return result;
    }
    for (const resource of this.valuesInHashMapOrder()) {
      if (resource.getMediaType() === mediaType) {
        result.push(resource);
      }
    }
    return result;
  }

  getResourcesByMediaTypes(mediaTypes: MediaType[] | null): Resource[] {
    const result: Resource[] = [];
    if (mediaTypes === null) {
      return result;
    }
    for (const resource of this.valuesInHashMapOrder()) {
      if (mediaTypes.indexOf(resource.getMediaType() as MediaType) >= 0) {
        result.push(resource);
      }
    }
    return result;
  }

  getAllHrefs(): string[] {
    return this.keysInHashMapOrder();
  }

  /** Java HashMap.values() 的确定性模拟：最终 key 集重建桶序（remove 后的遍历序 = Java 残留表序）。 */
  private valuesInHashMapOrder(): Resource[] {
    return javaHashMapOrder([...this.resources.keys()], (k: string) => this.resources.get(k) as Resource);
  }

  private keysInHashMapOrder(): string[] {
    return javaHashMapOrder([...this.resources.keys()], (k: string) => k);
  }
}

/** 边界替身：android.util.Base64.decode 的 JDK 等价（stub 同语义；输入是无空白标准字母表 base64）。 */
export function base64Decode(str: string): string {
  return Buffer.from(str, "base64").toString("latin1");
}
