// 转写自 modules/book/src/main/java/me/ag2s/epublib/domain：Resource / ResourceReference /
// TitledResourceReference / TOCReference / TableOfContents / SpineReference / Spine / GuideReference /
// Guide / Resources / EpubBook（与批 A/B/C 同源转写；此处与 ./metadata.ts 合并成同一命名空间）。
import {
  Author, Date as EpubDate, Identifier, MediaType, MediaTypes, Metadata, StringUtil,
} from "./metadata.ts";

export const FRAGMENT_SEPARATOR_CHAR: string = "#";
export const CHARACTER_ENCODING: string = "UTF-8";

export function isBlank(text: string | null): boolean {
  return StringUtil.isBlank(text);
}

export function isNotBlank(text: string | null): boolean {
  return StringUtil.isNotBlank(text);
}

export function substringBefore(text: string | null, separator: string): string | null {
  if (text === null || text.length === 0) {
    return text;
  }
  const sepPos: number = text.indexOf(separator);
  if (sepPos < 0) {
    return text;
  }
  return text.substring(0, sepPos);
}

export function substringBeforeLast(text: string | null, separator: string): string | null {
  if (text === null || text.length === 0) {
    return text;
  }
  const cPos: number = text.lastIndexOf(separator);
  if (cPos < 0) {
    return text;
  }
  return text.substring(0, cPos);
}

export function substringAfterLast(text: string | null, separator: string): string {
  if (text === null || text.length === 0) {
    return "";
  }
  const cPos: number = text.lastIndexOf(separator);
  if (cPos < 0) {
    return "";
  }
  return text.substring(cPos + 1);
}

export function startsWithIgnoreCase(source: string | null, prefix: string): boolean {
  if (prefix.length === 0) {
    return true;
  }
  if (source === null || source.length === 0) {
    return false;
  }
  if (prefix.length > source.length) {
    return false;
  }
  return source.substring(0, prefix.length).toLowerCase().startsWith(prefix.toLowerCase());
}

export function endsWithIgnoreCase(source: string | null, suffix: string): boolean {
  if (suffix.length === 0) {
    return true;
  }
  if (source === null || source.length === 0) {
    return false;
  }
  if (suffix.length > source.length) {
    return false;
  }
  return source.substring(source.length - suffix.length).toLowerCase().endsWith(suffix.toLowerCase());
}

function isJavaIdentifierStart(c: string): boolean {
  return (c >= "A" && c <= "Z") || (c >= "a" && c <= "z") || c === "_" || c === "$";
}

export function javaStringHash(s: string): number {
  let h: number = 0;
  for (let i: number = 0; i < s.length; i++) {
    h = (Math.imul(31, h) + s.charCodeAt(i)) | 0;
  }
  return h;
}

/** Java 8+ HashMap 迭代序模拟（容量 16 起、负载 0.75、扰动 hash h^(h>>>16)）。 */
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
    const h: number = javaStringHash(key);
    buckets[(h ^ (h >>> 16)) & (capacity - 1)].push(key);
  }
  const ordered: T[] = [];
  for (const bucket of buckets) {
    for (const key of bucket) {
      ordered.push(get(key));
    }
  }
  return ordered;
}

function base64Decode(str: string): string {
  return Buffer.from(str, "base64").toString("latin1");
}

/** domain/Resource.java（id/title/href/properties/mediaType/inputEncoding/data 面 + 构造器族）。 */
export class Resource {
  private id: string | null;
  private title: string | null = null;
  private href: string | null;
  private properties: string | null = null;
  protected readonly originalHref: string | null;
  private mediaType: MediaType | null;
  private inputEncoding: string | null;
  protected data: string | null;

  constructor(id: string | null, data: string | null, href: string | null, mediaType: MediaType | null, inputEncoding: string | null = CHARACTER_ENCODING, originalHref?: string | null) {
    this.id = id;
    this.data = data;
    this.href = href;
    this.originalHref = originalHref === undefined ? href : originalHref;
    this.mediaType = mediaType;
    this.inputEncoding = inputEncoding;
  }

  /** Resource(String href)：空 data，mediaType 由扩展名判定。 */
  static ofHref(href: string): Resource {
    return new Resource(null, "", href, MediaTypes.determineMediaType(href));
  }

  /** Resource(byte[] data, String href)（TS 侧 data 以文本承载；harness 输入为 UTF-8 文本）。 */
  static ofDataHref(data: string, href: string): Resource {
    return new Resource(null, data, href, MediaTypes.determineMediaType(href), CHARACTER_ENCODING);
  }

  /** Resource(String id, byte[] data, String href, MediaType mediaType)。 */
  static ofIdDataHrefMedia(id: string | null, data: string, href: string, mediaType: MediaType | null): Resource {
    return new Resource(id, data, href, mediaType, CHARACTER_ENCODING);
  }

  getReader(): never {
    throw new Error("Resource.getReader: XmlStreamReader/IO 链未转写，XML 解析走 XmlDocumentParser 桥");
  }

  getSize(): number {
    return this.data === null ? 0 : this.data.length;
  }

  close(): void {
  }

  getData(): string | null {
    return this.data;
  }

  setData(data: string | null): void {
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

  setId(id: string | null): void {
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
    const parts: string[] = ["["];
    const kvs: (string | number | null)[] = [
      "id", this.id, "title", this.title, "encoding", this.inputEncoding,
      "mediaType", this.mediaType === null ? null : this.mediaType.toString(),
      "href", this.href, "size", this.data === null ? 0 : this.data.length,
    ];
    for (let i: number = 0; i < kvs.length; i += 2) {
      if (i > 0) {
        parts.push(", ");
      }
      parts.push(String(kvs[i]));
      parts.push(": ");
      const value: string | number | null = i + 1 < kvs.length ? kvs[i + 1] : null;
      if (value === null) {
        parts.push("<null>");
      } else {
        parts.push("'" + String(value) + "'");
      }
    }
    parts.push("]");
    return parts.join("");
  }
}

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

  addSection(resource: Resource, path: string[]): TOCReference | null {
    if (path === null || path.length === 0) {
      return null;
    }
    let result: TOCReference | null = null;
    let currentTocReferences: TOCReference[] = this.tocReferences;
    for (let i: number = 0; i < path.length; i++) {
      const currentTitle: string = path[i];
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
    let result: number = this.tocReferences.length;
    for (const tocReference of this.tocReferences) {
      result += TableOfContents.getTotalSize(tocReference.getChildren());
    }
    return result;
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

export class Spine {
  private tocResource: Resource | null = null;
  private spineReferences: SpineReference[];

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

  isEmpty(): boolean {
    return this.spineReferences.length === 0;
  }
}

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

  getAllHrefs(): string[] {
    return this.keysInHashMapOrder();
  }

  private valuesInHashMapOrder(): Resource[] {
    return javaHashMapOrder([...this.resources.keys()], (k: string) => this.resources.get(k) as Resource);
  }

  private keysInHashMapOrder(): string[] {
    return javaHashMapOrder([...this.resources.keys()], (k: string) => k);
  }
}

export class EpubBook {
  private resources: Resources = new Resources();
  private metadata: Metadata = new Metadata();
  private spine: Spine = new Spine();
  private tableOfContents: TableOfContents = new TableOfContents();
  private readonly guide: Guide = new Guide();
  private opfResource: Resource | null = null;
  private ncxResource: Resource | null = null;
  private coverImage: Resource | null = null;
  private version: string = "2.0";

  getVersion(): string {
    return this.version;
  }

  setVersion(version: string): void {
    this.version = version;
  }

  isEpub3(): boolean {
    return this.version.startsWith("3.");
  }

  getMetadata(): Metadata {
    return this.metadata;
  }

  setMetadata(metadata: Metadata): void {
    this.metadata = metadata;
  }

  setResources(resources: Resources): void {
    this.resources = resources;
  }

  addResource(resource: Resource): Resource {
    return this.resources.add(resource);
  }

  getResources(): Resources {
    return this.resources;
  }

  getSpine(): Spine {
    return this.spine;
  }

  setSpine(spine: Spine): void {
    this.spine = spine;
  }

  getTableOfContents(): TableOfContents {
    return this.tableOfContents;
  }

  setTableOfContents(tableOfContents: TableOfContents): void {
    this.tableOfContents = tableOfContents;
  }

  getCoverPage(): Resource | null {
    let coverPage: Resource | null = this.guide.getCoverPage();
    if (coverPage === null) {
      coverPage = this.spine.getResource(0);
    }
    return coverPage;
  }

  setCoverPage(coverPage: Resource | null): void {
    if (coverPage === null) {
      return;
    }
    if (this.resources.notContainsByHref(coverPage.getHref() as string)) {
      this.resources.add(coverPage);
    }
    this.guide.setCoverPage(coverPage);
  }

  getTitle(): string {
    return this.getMetadata().getFirstTitle();
  }

  getCoverImage(): Resource | null {
    return this.coverImage;
  }

  setCoverImage(coverImage: Resource | null): void {
    if (coverImage === null) {
      return;
    }
    if (this.resources.notContainsByHref(coverImage.getHref() as string)) {
      this.resources.add(coverImage);
    }
    this.coverImage = coverImage;
  }

  getGuide(): Guide {
    return this.guide;
  }

  getOpfResource(): Resource | null {
    return this.opfResource;
  }

  setOpfResource(opfResource: Resource | null): void {
    this.opfResource = opfResource;
  }

  getNcxResource(): Resource | null {
    return this.ncxResource;
  }

  setNcxResource(ncxResource: Resource | null): void {
    this.ncxResource = ncxResource;
  }
}

export { Author, EpubDate, Identifier, MediaType, MediaTypes, Metadata };
