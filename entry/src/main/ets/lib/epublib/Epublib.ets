// epublib 领域模型 shim（TS 版）—— 与 src/ 里的 Kotlin shim 同名同语义：
//   MediaType / Resource / ResourceReference / TitledResourceReference / TOCReference /
//   TableOfContents / Spine / SpineReference / Guide / GuideReference / Resources / EpubBook。
//
// 与 Java 原实现的差异同 Kotlin shim（Resources 不做 id 修补、getByHref 无 data:URI 分支、
// Resource 不抛 IOException、未复刻 equals/hashCode/Serializable）。

import { must, Strings } from "../jsoup/Utils";
// MediaType：epublib 领域模型的**窄视图**（只有 name + defaultExtension，toString 恒返回 string）。
// 媒体类型表与查表的唯一真源是 ./MediaTypes（case epub-media-types 的转写产物，与上游
// me.ag2s.epublib.domain.MediaType 逐项对齐：含 extensions/equals/hashCode 与「name=null 时
// toString 返回 null」的上游语义）。两者不合并，原因有二：
//   1) Resource.mediaType 被 model/localBook/EpubFile.ets:102 的
//      `must(content.mediaType, "mediaType").toString().indexOf("htm")` 直接消费；换成真源类型后
//      toString() 变成 string | null，该文件会报 ArkTS「Object is possibly 'null'」，而它不在本卡写域；
//   2) 领域模型只需要 name/defaultExtension 两个字段。
// 边界转换只在 EpubBookAssembler.toEpubMediaType 一处发生。

export class MediaType {
  private readonly name: string | null;
  readonly defaultExtension: string | null;

  constructor(name: string | null, defaultExtension: string | null) {
    this.name = name;
    this.defaultExtension = defaultExtension;
  }

  toString(): string {
    return this.name === null ? "null" : this.name;
  }
}

export class Resource {
  href: string;
  mediaType: MediaType | null;
  data: Uint8Array;
  title: string | null;
  id: string | null;

  constructor(
    href: string,
    mediaType: MediaType | null,
    data: Uint8Array,
    title: string | null,
    id: string | null,
  ) {
    this.href = href;
    this.mediaType = mediaType;
    this.data = data;
    this.title = title;
    this.id = id;
  }

  getSize(): number {
    return this.data.length;
  }
}

export class ResourceReference {
  protected ref: Resource | null;

  constructor(resource: Resource | null) {
    this.ref = resource;
  }

  getResource(): Resource | null {
    return this.ref;
  }

  setResource(resource: Resource | null): void {
    this.ref = resource;
  }

  getResourceId(): string | null {
    const resource: Resource | null = this.ref;
    return resource === null ? null : resource.id;
  }
}

export class TitledResourceReference extends ResourceReference {
  title: string | null;
  fragmentId: string | null;

  constructor(resource: Resource | null, title: string | null, fragmentId: string | null) {
    super(resource);
    this.title = title;
    this.fragmentId = fragmentId;
  }

  /** fragmentId 空白 -> ref.href，否则 ref.href + "#" + fragmentId（取字段，不触发 getResource 副作用）。 */
  getCompleteHref(): string {
    const resource: Resource = must(this.ref, "completeHref");
    if (Strings.isBlank(this.fragmentId)) {
      return resource.href;
    }
    return resource.href + "#" + must(this.fragmentId, "fragmentId");
  }

  getResource(): Resource | null {
    const resource: Resource | null = this.ref;
    if (resource !== null && this.title !== null) {
      resource.title = this.title;
    }
    return resource;
  }

  setResource(resource: Resource | null): void {
    this.ref = resource;
    this.fragmentId = null;
  }

  setResourceWithFragment(resource: Resource | null, fragmentId: string | null): void {
    this.ref = resource;
    this.fragmentId = fragmentId;
  }
}

export class TOCReference extends TitledResourceReference {
  children: Array<TOCReference> | null;

  constructor(
    title: string | null,
    resource: Resource | null,
    fragmentId: string | null,
    children: Array<TOCReference> | null,
  ) {
    super(resource, title, fragmentId);
    this.children = children;
  }

  addChildSection(childSection: TOCReference): TOCReference {
    const target: Array<TOCReference> | null = this.children;
    if (target !== null) {
      target.push(childSection);
    }
    return childSection;
  }

  /** Kotlin ref.children.orEmpty() —— 不用三元表达式避免 ArkTS 不做属性收窄。 */
  static childrenOrEmpty(ref: TOCReference): Array<TOCReference> {
    const children: Array<TOCReference> | null = ref.children;
    if (children === null) {
      return new Array<TOCReference>();
    }
    return children;
  }
}

export class TableOfContents {
  private tocReferences: Array<TOCReference> | null;

  constructor(tocReferences: Array<TOCReference> | null) {
    this.tocReferences = tocReferences;
  }

  getTocReferences(): Array<TOCReference> | null {
    return this.tocReferences;
  }

  setTocReferences(tocReferences: Array<TOCReference> | null): void {
    this.tocReferences = tocReferences;
  }

  addTOCReference(tocReference: TOCReference): TOCReference {
    let refs: Array<TOCReference> = new Array<TOCReference>();
    const current: Array<TOCReference> | null = this.tocReferences;
    if (current !== null) {
      refs = current;
    }
    refs.push(tocReference);
    this.tocReferences = refs;
    return tocReference;
  }

  getAllUniqueResources(): Array<Resource> {
    const uniqueHrefs: Set<string> = new Set<string>();
    const result: Array<Resource> = new Array<Resource>();
    let refs: Array<TOCReference> = new Array<TOCReference>();
    const current: Array<TOCReference> | null = this.tocReferences;
    if (current !== null) {
      refs = current;
    }
    this.collectUnique(uniqueHrefs, result, refs);
    return result;
  }

  private collectUnique(
    uniqueHrefs: Set<string>,
    result: Array<Resource>,
    refs: Array<TOCReference>,
  ): void {
    for (let i: number = 0; i < refs.length; i++) {
      const tocReference: TOCReference = refs[i];
      const resource: Resource | null = tocReference.getResource();
      if (resource !== null && !uniqueHrefs.has(resource.href)) {
        uniqueHrefs.add(resource.href);
        result.push(resource);
      }
      this.collectUnique(uniqueHrefs, result, TOCReference.childrenOrEmpty(tocReference));
    }
  }

  size(): number {
    let refs: Array<TOCReference> = new Array<TOCReference>();
    const current: Array<TOCReference> | null = this.tocReferences;
    if (current !== null) {
      refs = current;
    }
    return this.count(refs);
  }

  private count(refs: Array<TOCReference>): number {
    let result: number = refs.length;
    for (let i: number = 0; i < refs.length; i++) {
      result += this.count(TOCReference.childrenOrEmpty(refs[i]));
    }
    return result;
  }
}

export class SpineReference extends ResourceReference {
  linear: boolean;

  constructor(resource: Resource | null, linear: boolean) {
    super(resource);
    this.linear = linear;
  }
}

export class Spine {
  private readonly spineReferences: Array<SpineReference>;

  constructor(spineReferences: Array<SpineReference>) {
    this.spineReferences = spineReferences;
  }

  getSpineReferences(): Array<SpineReference> {
    return this.spineReferences;
  }

  addSpineReference(spineReference: SpineReference): SpineReference {
    this.spineReferences.push(spineReference);
    return spineReference;
  }

  addResource(resource: Resource): SpineReference {
    return this.addSpineReference(new SpineReference(resource, true));
  }

  size(): number {
    return this.spineReferences.length;
  }

  getResource(index: number): Resource | null {
    if (index < 0 || index >= this.spineReferences.length) {
      return null;
    }
    return this.spineReferences[index].getResource();
  }
}

export class GuideReference extends TitledResourceReference {
  type: string;

  constructor(resource: Resource | null, title: string | null, fragmentId: string | null, type: string) {
    super(resource, title, fragmentId);
    this.type = type;
  }
}

export class Guide {
  private readonly references: Array<GuideReference>;

  constructor(references: Array<GuideReference>) {
    this.references = references;
  }

  getReferences(): Array<GuideReference> {
    return this.references;
  }

  addReference(reference: GuideReference): GuideReference {
    this.references.push(reference);
    return reference;
  }
}

export class Resources {
  private readonly resources: Map<string, Resource>;

  constructor() {
    this.resources = new Map<string, Resource>();
  }

  add(resource: Resource): Resource {
    this.resources.set(resource.href, resource);
    return resource;
  }

  getByHref(href: string | null): Resource | null {
    if (Strings.isBlank(href)) {
      return null;
    }
    const target: string = Strings.substringBefore(must(href, "href"), "#");
    if (target.toLowerCase().indexOf("data") !== 0) {
      const found: Resource | undefined = this.resources.get(target);
      return found === undefined ? null : found;
    }
    // data:URI 分支未复刻（目录算法不会 query data URI 资源）
    return null;
  }

  size(): number {
    return this.resources.size;
  }
}

export class EpubBook {
  private readonly resources: Resources;
  private readonly spine: Spine;
  private readonly tableOfContents: TableOfContents;
  private readonly coverPage: Resource | null;
  private readonly guide: Guide;

  constructor(
    resources: Resources,
    spine: Spine,
    tableOfContents: TableOfContents,
    coverPage: Resource | null,
    guide: Guide,
  ) {
    this.resources = resources;
    this.spine = spine;
    this.tableOfContents = tableOfContents;
    this.coverPage = coverPage;
    this.guide = guide;
  }

  getResources(): Resources {
    return this.resources;
  }

  getSpine(): Spine {
    return this.spine;
  }

  getTableOfContents(): TableOfContents {
    return this.tableOfContents;
  }

  getCoverPage(): Resource | null {
    return this.coverPage;
  }

  getGuide(): Guide {
    return this.guide;
  }

  /** contents = coverPage + spine + TOC 去重资源 + guide，按 href 去重保序。 */
  getContents(): Array<Resource> {
    const result: Map<string, Resource> = new Map<string, Resource>();
    this.addToContentsResult(this.coverPage, result);
    const spineReferences: Array<SpineReference> = this.spine.getSpineReferences();
    for (let i: number = 0; i < spineReferences.length; i++) {
      this.addToContentsResult(spineReferences[i].getResource(), result);
    }
    const tocResources: Array<Resource> = this.tableOfContents.getAllUniqueResources();
    for (let i: number = 0; i < tocResources.length; i++) {
      this.addToContentsResult(tocResources[i], result);
    }
    const guideReferences: Array<GuideReference> = this.guide.getReferences();
    for (let i: number = 0; i < guideReferences.length; i++) {
      this.addToContentsResult(guideReferences[i].getResource(), result);
    }
    return Array.from(result.values());
  }

  private addToContentsResult(resource: Resource | null, result: Map<string, Resource>): void {
    if (resource !== null && !result.has(resource.href)) {
      result.set(resource.href, resource);
    }
  }
}
