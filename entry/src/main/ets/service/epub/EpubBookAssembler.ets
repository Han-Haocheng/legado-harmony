// 把「解压后的 EPUB 目录」装配成 epublib 的 EpubBook 模型，供 model/localBook/EpubFile.ets 的目录算法使用。
//
// 对齐 me.ag2s.epublib 的真实读取路径（modules/book/src/main/java/me/ag2s/epublib）：
//   EpubReader.readEpubLazy → ResourcesLoader.loadResources：Resource.href = zip 条目名；
//   PackageDocumentReader.readManifest：manifest href 先 resolvePath(packagePath, href) 再解码，
//     用解析后的 zip 路径去 zip 条目表里查；fixHrefs() 的调用已被注释掉，所以 Resource.href 保持
//     **zip 条目名**（不是相对 OPF 的 href）；
//   readSpine + findTableOfContentsResource：nav properties → spine@toc → 第一个 NCX → toc/ncx/... 兜底；
//   readCover：meta name=cover 或 guide type=cover 指向的 XHTML 当封面页，找不到就用 spine 第一项；
//   NCXDocumentV2（navPoint 树）/ NCXDocumentV3（nav > ol > li 树）：目录项 href 相对**目录文件**所在目录解析。
//
// 平台无关：XML 只吃 EpubXmlEvent 事件流。ArkTS 侧由 xml.XmlPullParser 驱动收集器，
// Node 冒烟用测试替身驱动同一套装配逻辑（.refs/epub-toc-smoke）。
//
// 与上游的已知差异（均为「上游会 NPE/越界」的兜底，不改正常路径结果）：
//   1. collapsePathDots 遇到前导 ".." 时上游会 IndexOutOfBounds，这里按「去掉前导 ..」处理；
//   2. NCX 缺少 navLabel/text 时上游 NPE，这里回退空标题（调用方 must() 仍会拦 null）；
//   3. nav 目录项没有 <a> 时上游把 "null" 拼进 href，这里按空 href 处理（结果同为 resource=null）。

import {
  EpubBook,
  Guide,
  GuideReference,
  MediaType,
  Resource,
  Resources,
  Spine,
  SpineReference,
  TableOfContents,
  TOCReference,
} from '../../lib/epublib/Epublib';
import { Charsets, Strings } from '../../lib/jsoup/Utils';

const FRAGMENT: string = '#';
const POSSIBLE_NCX_ITEM_IDS: Array<string> = ['toc', 'ncx', 'ncxtoc', 'htmltoc'];

/** XmlPullParser 事件的平台无关表示（START / END / TEXT） */
export class EpubXmlEvent {
  static readonly START: number = 0;
  static readonly END: number = 1;
  static readonly TEXT: number = 2;

  kind: number = EpubXmlEvent.START;
  name: string = '';
  text: string = '';
  attrs: Map<string, string> = new Map<string, string>();
}

class RawToken {
  static readonly START: number = 0;
  static readonly END: number = 1;
  static readonly TEXT: number = 2;
  static readonly ATTR: number = 3;

  kind: number = RawToken.START;
  name: string = '';
  text: string = '';
  key: string = '';
  value: string = '';
}

/**
 * 收集 XmlPullParser 回调，产出扁平事件流。
 *
 * OHOS 的 XmlPullParser 属性回调与 START_TAG 回调的先后顺序没有文档保证，两种顺序都要支持：
 * 因此先把回调存成 token，finish() 时对每条属性做「就近同名 START」匹配
 * （优先前一条非属性 token，其次后一条非属性 token），两种顺序都落到同一个 START 上。
 */
export class EpubXmlEventCollector {
  private tokens: Array<RawToken> = new Array<RawToken>();

  start(name: string): void {
    const token: RawToken = new RawToken();
    token.kind = RawToken.START;
    token.name = name;
    this.tokens.push(token);
  }

  end(name: string): void {
    const token: RawToken = new RawToken();
    token.kind = RawToken.END;
    token.name = name;
    this.tokens.push(token);
  }

  text(value: string): void {
    if (value.length === 0) {
      return;
    }
    const token: RawToken = new RawToken();
    token.kind = RawToken.TEXT;
    token.text = value;
    this.tokens.push(token);
  }

  attribute(tagName: string, key: string, value: string): void {
    const token: RawToken = new RawToken();
    token.kind = RawToken.ATTR;
    token.name = tagName;
    token.key = key;
    token.value = value;
    this.tokens.push(token);
  }

  finish(): Array<EpubXmlEvent> {
    const events: Array<EpubXmlEvent> = new Array<EpubXmlEvent>();
    const eventIndexOfToken: Map<number, number> = new Map<number, number>();
    for (let i: number = 0; i < this.tokens.length; i++) {
      const token: RawToken = this.tokens[i];
      if (token.kind === RawToken.ATTR) {
        continue;
      }
      const event: EpubXmlEvent = new EpubXmlEvent();
      event.kind = token.kind;
      event.name = token.name;
      event.text = token.text;
      if (token.kind === RawToken.START) {
        eventIndexOfToken.set(i, events.length);
      }
      events.push(event);
    }
    for (let i: number = 0; i < this.tokens.length; i++) {
      const token: RawToken = this.tokens[i];
      if (token.kind !== RawToken.ATTR) {
        continue;
      }
      let target: number = -1;
      for (let j: number = i - 1; j >= 0; j--) {
        if (this.tokens[j].kind === RawToken.ATTR) {
          continue;
        }
        if (this.tokens[j].kind === RawToken.START && this.tokens[j].name === token.name) {
          const found: number | undefined = eventIndexOfToken.get(j);
          if (found !== undefined) {
            target = found;
          }
        }
        break;
      }
      if (target < 0) {
        for (let k: number = i + 1; k < this.tokens.length; k++) {
          if (this.tokens[k].kind === RawToken.ATTR) {
            continue;
          }
          if (this.tokens[k].kind === RawToken.START && this.tokens[k].name === token.name) {
            const found: number | undefined = eventIndexOfToken.get(k);
            if (found !== undefined) {
              target = found;
            }
          }
          break;
        }
      }
      if (target >= 0) {
        events[target].attrs.set(token.key, token.value);
      }
    }
    return events;
  }
}

/**
 * OPF / NCX / nav 里总是自闭合的标签。
 * 生产端 tokenizeXml 用 ParseInfo.isEmptyElementTag() 给自闭合标签补了 END，这里只是第二道保险：
 * 万一 END 缺失，遇到下一个 START 时先把栈顶这类标签弹掉（真发了 END 也不会重复弹）。
 */
const SELF_CLOSING_TAGS: Set<string> = new Set<string>([
  'item', 'itemref', 'meta', 'reference', 'rootfile', 'content', 'link', 'pageTarget',
  'img', 'br', 'hr', 'image', 'input', 'source', 'col', 'area', 'base', 'param', 'embed', 'track', 'wbr',
]);

/** 事件流建成的最小 DOM（只需要按标签名查找、取直接文本、取全部后代文本） */
export class EpubXmlNode {
  name: string = '';
  attrs: Map<string, string> = new Map<string, string>();
  children: Array<EpubXmlNode> = new Array<EpubXmlNode>();
  /** 直接文本子节点（DOM 的 child text nodes） */
  text: string = '';

  attr(key: string): string {
    const value: string | undefined = this.attrs.get(key);
    return value === undefined ? '' : value;
  }

  /** DOM Element.getTextContent()：自身文本 + 全部后代文本 */
  textContent(): string {
    let result: string = this.text;
    for (let i: number = 0; i < this.children.length; i++) {
      result += this.children[i].textContent();
    }
    return result;
  }

  /** 文档顺序的第一个后代（不含自身） */
  firstDescendant(name: string): EpubXmlNode | null {
    for (let i: number = 0; i < this.children.length; i++) {
      const child: EpubXmlNode = this.children[i];
      if (child.name === name) {
        return child;
      }
      const deeper: EpubXmlNode | null = child.firstDescendant(name);
      if (deeper !== null) {
        return deeper;
      }
    }
    return null;
  }

  descendants(name: string, out: Array<EpubXmlNode>): Array<EpubXmlNode> {
    for (let i: number = 0; i < this.children.length; i++) {
      const child: EpubXmlNode = this.children[i];
      if (child.name === name) {
        out.push(child);
      }
      child.descendants(name, out);
    }
    return out;
  }
}

export class EpubXmlTree {
  static build(events: Array<EpubXmlEvent>): EpubXmlNode {
    const root: EpubXmlNode = new EpubXmlNode();
    root.name = '#document';
    const stack: Array<EpubXmlNode> = new Array<EpubXmlNode>();
    stack.push(root);
    for (let i: number = 0; i < events.length; i++) {
      const event: EpubXmlEvent = events[i];
      if (event.kind === EpubXmlEvent.START) {
        while (stack.length > 1 && SELF_CLOSING_TAGS.has(stack[stack.length - 1].name)) {
          stack.pop();
        }
        const node: EpubXmlNode = new EpubXmlNode();
        node.name = event.name;
        node.attrs = event.attrs;
        stack[stack.length - 1].children.push(node);
        stack.push(node);
      } else if (event.kind === EpubXmlEvent.END) {
        if (stack.length > 1 && stack[stack.length - 1].name === event.name) {
          stack.pop();
        } else {
          // 容忍漏发的 END：向上找同名节点并弹到它；找不到就忽略
          for (let k: number = stack.length - 1; k > 0; k--) {
            if (stack[k].name === event.name) {
              stack.length = k;
              break;
            }
          }
        }
      } else {
        stack[stack.length - 1].text += event.text;
      }
    }
    return root;
  }
}

/** OPF manifest 条目（href 已解析成 zip 内路径） */
export class EpubManifestItem {
  id: string = '';
  href: string = '';
  mediaType: string = '';
  properties: string = '';
}

/** OPF guide 引用（href 保持原文：上游 readGuide 不做相对路径解析） */
export class EpubGuideItem {
  href: string = '';
  type: string = '';
  title: string = '';
}

/** OPF 里目录算法需要的全部信息 */
export class OpfInfo {
  opfPath: string = '';
  version: string = '';
  manifest: Map<string, EpubManifestItem> = new Map<string, EpubManifestItem>();
  spine: Array<string> = new Array<string>();
  tocId: string = '';
  coverId: string = '';
  /** guide 里 type=cover 的 href 原文（findCoverHrefs 会解析成 zip 路径） */
  coverGuideHref: string = '';
  guide: Array<EpubGuideItem> = new Array<EpubGuideItem>();
}

/** 装配层需要的文件访问能力（ArkTS 侧由 fileIo 实现，Node 冒烟由 fs 实现） */
export interface EpubBookSource {
  exists(zipPath: string): boolean;
  readBytes(zipPath: string): Uint8Array | null;
}

class MediaTypeDef {
  readonly name: string;
  readonly extension: string;

  constructor(name: string, extension: string) {
    this.name = name;
    this.extension = extension;
  }
}

/** 顺序与 epublib MediaTypes.mediaTypes 一致（determineMediaType 按这个顺序比后缀） */
const MEDIA_TYPE_DEFS: Array<MediaTypeDef> = [
  new MediaTypeDef('application/xhtml+xml', '.htm'),
  new MediaTypeDef('application/epub+zip', '.epub'),
  new MediaTypeDef('image/jpeg', '.jpg'),
  new MediaTypeDef('image/png', '.png'),
  new MediaTypeDef('image/gif', '.gif'),
  new MediaTypeDef('image/webp', '.webp'),
  new MediaTypeDef('text/css', '.css'),
  new MediaTypeDef('image/svg+xml', '.svg'),
  new MediaTypeDef('application/x-truetype-font', '.ttf'),
  new MediaTypeDef('application/x-dtbncx+xml', '.ncx'),
  new MediaTypeDef('application/adobe-page-template+xml', '.xpgt'),
  new MediaTypeDef('application/vnd.ms-opentype', '.otf'),
  new MediaTypeDef('application/font-woff', '.woff'),
  new MediaTypeDef('application/smil+xml', '.smil'),
  new MediaTypeDef('application/pls+xml', '.pls'),
  new MediaTypeDef('text/javascript', '.js'),
  new MediaTypeDef('audio/mpeg', '.mp3'),
  new MediaTypeDef('video/mp4', '.mp4'),
  new MediaTypeDef('audio/ogg', '.ogg'),
  new MediaTypeDef('application/octet-stream', ''),
];

/** XHTML 的三个后缀（MediaTypes.XHTML 的 extensions 是 .htm/.html/.xhtml） */
const XHTML_EXTENSIONS: Array<string> = ['.htm', '.html', '.xhtml'];

/** MediaType 注册表：名字 → 实例（与 epublib 的 mediaTypesByName 同构，实例可复用） */
class MediaTypeRegistry {
  private readonly byName: Map<string, MediaType> = new Map<string, MediaType>();

  constructor() {
    for (let i: number = 0; i < MEDIA_TYPE_DEFS.length; i++) {
      const def: MediaTypeDef = MEDIA_TYPE_DEFS[i];
      this.byName.set(def.name, new MediaType(def.name, def.extension));
    }
  }

  get(name: string): MediaType | null {
    const found: MediaType | undefined = this.byName.get(name);
    return found === undefined ? null : found;
  }

  xhtml(): MediaType {
    return this.require('application/xhtml+xml');
  }

  ncx(): MediaType {
    return this.require('application/x-dtbncx+xml');
  }

  unknown(): MediaType {
    return this.require('application/octet-stream');
  }

  private require(name: string): MediaType {
    const found: MediaType | undefined = this.byName.get(name);
    if (found === undefined) {
      return new MediaType(name, null);
    }
    return found;
  }
}

const MEDIA_TYPES: MediaTypeRegistry = new MediaTypeRegistry();

export class EpubBookAssembler {
  /** OPF 事件流 → OpfInfo */
  static readOpf(events: Array<EpubXmlEvent>, opfPath: string): OpfInfo {
    const opf: OpfInfo = new OpfInfo();
    opf.opfPath = opfPath;
    const root: EpubXmlNode = EpubXmlTree.build(events);
    const packageNode: EpubXmlNode | null = root.firstDescendant('package');
    if (packageNode !== null) {
      opf.version = packageNode.attr('version');
    }
    const manifestNode: EpubXmlNode | null = root.firstDescendant('manifest');
    if (manifestNode !== null) {
      for (let i: number = 0; i < manifestNode.children.length; i++) {
        const itemNode: EpubXmlNode = manifestNode.children[i];
        if (itemNode.name !== 'item') {
          continue;
        }
        const id: string = itemNode.attr('id');
        const href: string = itemNode.attr('href');
        if (id.length === 0 || href.length === 0) {
          continue;
        }
        const item: EpubManifestItem = new EpubManifestItem();
        item.id = id;
        item.href = EpubBookAssembler.resolveHref(opfPath, href);
        item.mediaType = itemNode.attr('media-type');
        item.properties = itemNode.attr('properties');
        opf.manifest.set(id, item);
      }
    }
    const spineNode: EpubXmlNode | null = root.firstDescendant('spine');
    if (spineNode !== null) {
      opf.tocId = spineNode.attr('toc');
      for (let i: number = 0; i < spineNode.children.length; i++) {
        const itemref: EpubXmlNode = spineNode.children[i];
        if (itemref.name !== 'itemref') {
          continue;
        }
        const idref: string = itemref.attr('idref');
        if (idref.length > 0) {
          opf.spine.push(idref);
        }
      }
    }
    const metaNodes: Array<EpubXmlNode> = root.descendants('meta', new Array<EpubXmlNode>());
    for (let i: number = 0; i < metaNodes.length; i++) {
      if (metaNodes[i].attr('name') === 'cover') {
        const content: string = metaNodes[i].attr('content');
        if (content.length > 0) {
          opf.coverId = content;
          break;
        }
      }
    }
    const guideNode: EpubXmlNode | null = root.firstDescendant('guide');
    if (guideNode !== null) {
      const references: Array<EpubXmlNode> = guideNode.descendants('reference', new Array<EpubXmlNode>());
      for (let i: number = 0; i < references.length; i++) {
        const reference: EpubXmlNode = references[i];
        const href: string = reference.attr('href');
        if (EpubBookAssembler.isBlank(href)) {
          continue;
        }
        const guideItem: EpubGuideItem = new EpubGuideItem();
        guideItem.href = href;
        guideItem.type = reference.attr('type');
        guideItem.title = reference.attr('title');
        opf.guide.push(guideItem);
        if (opf.coverGuideHref.length === 0 && guideItem.type.toLowerCase() === 'cover') {
          opf.coverGuideHref = href;
        }
      }
    }
    return opf;
  }

  /** findTableOfContentsResource：nav properties → spine@toc → 第一个 NCX → 约定 id/文件名 */
  static findTocPath(opf: OpfInfo): string {
    const items: Array<EpubManifestItem> = Array.from(opf.manifest.values());
    for (let i: number = 0; i < items.length; i++) {
      if (items[i].properties === 'nav') {
        return items[i].href;
      }
    }
    if (opf.tocId.length > 0) {
      const byId: EpubManifestItem | undefined = opf.manifest.get(opf.tocId);
      if (byId !== undefined) {
        return byId.href;
      }
      for (let i: number = 0; i < items.length; i++) {
        if (items[i].href === opf.tocId) {
          return items[i].href;
        }
      }
    }
    for (let i: number = 0; i < items.length; i++) {
      if (EpubBookAssembler.isNcx(items[i])) {
        return items[i].href;
      }
    }
    for (let i: number = 0; i < POSSIBLE_NCX_ITEM_IDS.length; i++) {
      const possible: string = POSSIBLE_NCX_ITEM_IDS[i];
      const byId: EpubManifestItem | undefined = opf.manifest.get(possible);
      if (byId !== undefined) {
        return byId.href;
      }
      const upper: string = possible.toUpperCase();
      const byUpperId: EpubManifestItem | undefined = opf.manifest.get(upper);
      if (byUpperId !== undefined) {
        return byUpperId.href;
      }
      for (let k: number = 0; k < items.length; k++) {
        if (items[k].href === possible || items[k].href === upper) {
          return items[k].href;
        }
      }
    }
    return '';
  }

  /**
   * 装配 EpubBook。
   * @param withTextData true 时读取 htm 类资源正文（目录算法嗅探标题要用）；false 时只建 href 骨架（读正文用）
   */
  static build(
    opf: OpfInfo,
    tocPath: string,
    tocEvents: Array<EpubXmlEvent>,
    source: EpubBookSource,
    withTextData: boolean,
  ): EpubBook {
    const resources: Resources = new Resources();
    const resourcesById: Map<string, Resource> = new Map<string, Resource>();
    const items: Array<EpubManifestItem> = Array.from(opf.manifest.values());
    for (let i: number = 0; i < items.length; i++) {
      const item: EpubManifestItem = items[i];
      if (item.href.length === 0 || !source.exists(item.href)) {
        continue;
      }
      const mediaType: MediaType = EpubBookAssembler.mediaTypeOf(item);
      let data: Uint8Array = new Uint8Array(0);
      if (withTextData && EpubBookAssembler.isTextMedia(mediaType)) {
        const bytes: Uint8Array | null = source.readBytes(item.href);
        if (bytes !== null) {
          data = bytes;
        }
      }
      const resource: Resource = new Resource(item.href, mediaType, data, null, item.id);
      resources.add(resource);
      resourcesById.set(item.id, resource);
    }

    const spine: Spine = new Spine(new Array<SpineReference>());
    for (let i: number = 0; i < opf.spine.length; i++) {
      const idref: string = opf.spine[i];
      let resource: Resource | null = null;
      const byId: Resource | undefined = resourcesById.get(idref);
      if (byId !== undefined) {
        resource = byId;
      } else {
        resource = resources.getByHref(idref);
      }
      if (resource === null) {
        continue;
      }
      spine.addSpineReference(new SpineReference(resource, true));
    }

    const tocResource: Resource | null = tocPath.length > 0 ? resources.getByHref(tocPath) : null;
    let toc: TableOfContents = new TableOfContents(new Array<TOCReference>());
    if (tocResource !== null) {
      toc = new TableOfContents(
        EpubBookAssembler.readToc(opf.version, tocResource.href, tocEvents, resources),
      );
    }

    const guide: Guide = new Guide(new Array<GuideReference>());
    for (let i: number = 0; i < opf.guide.length; i++) {
      const guideItem: EpubGuideItem = opf.guide[i];
      if (EpubBookAssembler.isBlank(guideItem.type)) {
        continue;
      }
      if (guideItem.type.toLowerCase() === 'cover') {
        continue;
      }
      const resource: Resource | null = resources.getByHref(
        EpubBookAssembler.substringBefore(guideItem.href, FRAGMENT),
      );
      if (resource === null) {
        continue;
      }
      guide.addReference(new GuideReference(
        resource,
        guideItem.title,
        EpubBookAssembler.substringAfter(guideItem.href, FRAGMENT),
        guideItem.type,
      ));
    }

    let coverPage: Resource | null = null;
    const coverHrefs: Array<string> = new Array<string>();
    if (opf.coverId.length > 0) {
      const coverItem: EpubManifestItem | undefined = opf.manifest.get(opf.coverId);
      if (coverItem !== undefined) {
        coverHrefs.push(coverItem.href);
      } else {
        coverHrefs.push(EpubBookAssembler.resolveHref(opf.opfPath, opf.coverId));
      }
    }
    if (opf.coverGuideHref.length > 0) {
      coverHrefs.push(EpubBookAssembler.resolveHref(opf.opfPath, opf.coverGuideHref));
    }
    for (let i: number = 0; i < coverHrefs.length; i++) {
      const resource: Resource | null = resources.getByHref(coverHrefs[i]);
      if (resource === null) {
        continue;
      }
      if (EpubBookAssembler.isXhtml(resource.mediaType)) {
        coverPage = resource;
      }
    }
    if (coverPage === null && spine.size() > 0) {
      coverPage = spine.getResource(0);
    }

    return new EpubBook(resources, spine, toc, coverPage, guide);
  }

  /** 目录文件事件流 → TOCReference 树（EPUB3 先 nav，非标准或解析失败回退 NCX） */
  static readToc(
    version: string,
    tocHref: string,
    events: Array<EpubXmlEvent>,
    resources: Resources,
  ): Array<TOCReference> {
    const root: EpubXmlNode = EpubXmlTree.build(events);
    if (version.indexOf('3.') === 0 && !EpubBookAssembler.endsWithIgnoreCase(tocHref, '.ncx')) {
      const nav: EpubXmlNode | null = root.firstDescendant('nav');
      if (nav !== null) {
        const list: EpubXmlNode | null = nav.firstDescendant('ol');
        if (list !== null) {
          return EpubBookAssembler.readNavList(list, tocHref, resources);
        }
      }
    }
    const navMap: EpubXmlNode | null = root.firstDescendant('navMap');
    if (navMap === null) {
      return new Array<TOCReference>();
    }
    return EpubBookAssembler.readNavPoints(navMap, tocHref, resources);
  }

  /** NCX：直接子 navPoint 递归 */
  private static readNavPoints(
    parent: EpubXmlNode,
    tocHref: string,
    resources: Resources,
  ): Array<TOCReference> {
    const result: Array<TOCReference> = new Array<TOCReference>();
    for (let i: number = 0; i < parent.children.length; i++) {
      const navPoint: EpubXmlNode = parent.children[i];
      if (navPoint.name !== 'navPoint') {
        continue;
      }
      let label: string = '';
      const navLabel: EpubXmlNode | null = navPoint.firstDescendant('navLabel');
      if (navLabel !== null) {
        const textNode: EpubXmlNode | null = navLabel.firstDescendant('text');
        if (textNode !== null) {
          // DOMUtil.getTextChildrenContent：只取 <text> 的直接文本子节点
          label = textNode.text;
        }
      }
      const contentNode: EpubXmlNode | null = navPoint.firstDescendant('content');
      const src: string = contentNode === null ? '' : contentNode.attr('src');
      const reference: string = EpubBookAssembler.tocReference(tocHref, src);
      const resource: Resource | null = resources.getByHref(
        EpubBookAssembler.substringBefore(reference, FRAGMENT),
      );
      result.push(new TOCReference(
        label,
        resource,
        EpubBookAssembler.substringAfter(reference, FRAGMENT),
        EpubBookAssembler.readNavPoints(navPoint, tocHref, resources),
      ));
    }
    return result;
  }

  /** EPUB3 nav：ol 的直接子 li 递归（doToc 取 li 的第一个后代 ol） */
  private static readNavList(
    list: EpubXmlNode,
    tocHref: string,
    resources: Resources,
  ): Array<TOCReference> {
    const result: Array<TOCReference> = new Array<TOCReference>();
    for (let i: number = 0; i < list.children.length; i++) {
      const item: EpubXmlNode = list.children[i];
      if (item.name !== 'li') {
        continue;
      }
      const anchor: EpubXmlNode | null = item.firstDescendant('a');
      let label: string = '';
      if (anchor !== null) {
        label = anchor.textContent();
      }
      if (EpubBookAssembler.isBlank(label)) {
        const span: EpubXmlNode | null = item.firstDescendant('span');
        label = span === null ? '' : span.textContent();
      }
      const src: string = anchor === null ? '' : anchor.attr('href');
      const reference: string = EpubBookAssembler.tocReference(tocHref, src);
      const resource: Resource | null = resources.getByHref(
        EpubBookAssembler.substringBefore(reference, FRAGMENT),
      );
      const children: Array<TOCReference> = new Array<TOCReference>();
      const nested: EpubXmlNode | null = item.firstDescendant('ol');
      if (nested !== null) {
        const nestedRefs: Array<TOCReference> = EpubBookAssembler.readNavList(nested, tocHref, resources);
        for (let k: number = 0; k < nestedRefs.length; k++) {
          children.push(nestedRefs[k]);
        }
      }
      result.push(new TOCReference(
        label,
        resource,
        EpubBookAssembler.substringAfter(reference, FRAGMENT),
        children,
      ));
    }
    return result;
  }

  /** 目录项 href：相对目录文件所在目录解析 + collapsePathDots（上游 tocResourceRoot 规则） */
  private static tocReference(tocHref: string, rawSrc: string): string {
    let tocRoot: string = EpubBookAssembler.substringBeforeLast(tocHref, '/');
    if (tocRoot.length === tocHref.length) {
      tocRoot = '';
    } else {
      tocRoot = tocRoot + '/';
    }
    const decoded: string = EpubBookAssembler.decodeUrlDecoder(rawSrc);
    return EpubBookAssembler.collapsePathDots(tocRoot + decoded);
  }

  /** manifest href → zip 内路径（resolvePath(packagePath, href)：相对 OPF 目录 + 去点段） */
  static resolveHref(opfPath: string, href: string): string {
    const decoded: string = EpubBookAssembler.decodePercent(href);
    if (decoded.length === 0) {
      return '';
    }
    if (decoded.charAt(0) === '/') {
      return EpubBookAssembler.collapsePathDots(decoded);
    }
    const dir: string = EpubBookAssembler.dirName(opfPath);
    if (dir.length === 0) {
      return EpubBookAssembler.collapsePathDots(decoded);
    }
    return EpubBookAssembler.collapsePathDots(dir + '/' + decoded);
  }

  /** StringUtil.collapsePathDots 的逐行等价物（含原实现的遍历顺序） */
  static collapsePathDots(path: string): string {
    const parts: Array<string> = path.split('/');
    let i: number = 0;
    while (i < parts.length - 1) {
      const current: string = parts[i];
      if (current.length === 0 || current === '.') {
        parts.splice(i, 1);
        i--;
      } else if (current === '..') {
        if (i > 0) {
          parts.splice(i - 1, 2);
          i -= 2;
        } else {
          // 上游这里会 IndexOutOfBounds；前导 ".." 无父目录可消，直接去掉
          parts.splice(0, 1);
          i = -1;
        }
      }
      i++;
    }
    const head: string = path.charAt(0) === '/' ? '/' : '';
    return head + parts.join('/');
  }

  /** URLDecoder.decode(text, UTF-8) 的等价物：%XX 按 UTF-8 解码，'+' 视作空格 */
  static decodeUrlDecoder(text: string): string {
    return EpubBookAssembler.decodePercent(text.replace(/\+/g, ' '));
  }

  /** %XX 按 UTF-8 解码（不处理 '+'，对应 URLDecoder 之外的上游 encode→decode 路径） */
  static decodePercent(text: string): string {
    if (text.indexOf('%') < 0) {
      return text;
    }
    let out: string = '';
    let i: number = 0;
    while (i < text.length) {
      const c: string = text.charAt(i);
      if (c !== '%' || i + 2 >= text.length) {
        out += c;
        i++;
        continue;
      }
      const bytes: Array<number> = new Array<number>();
      while (i + 2 < text.length && text.charAt(i) === '%') {
        const hi: number = EpubBookAssembler.hexValue(text.charCodeAt(i + 1));
        const lo: number = EpubBookAssembler.hexValue(text.charCodeAt(i + 2));
        if (hi < 0 || lo < 0) {
          break;
        }
        bytes.push(hi * 16 + lo);
        i += 3;
      }
      if (bytes.length === 0) {
        out += c;
        i++;
        continue;
      }
      const buffer: Uint8Array = new Uint8Array(bytes.length);
      for (let k: number = 0; k < bytes.length; k++) {
        buffer[k] = bytes[k];
      }
      out += Charsets.decodeUtf8(buffer);
    }
    return out;
  }

  private static hexValue(code: number): number {
    if (code >= 0x30 && code <= 0x39) {
      return code - 0x30;
    }
    if (code >= 0x61 && code <= 0x66) {
      return code - 0x61 + 10;
    }
    if (code >= 0x41 && code <= 0x46) {
      return code - 0x41 + 10;
    }
    return -1;
  }

  /** manifest media-type 优先，未识别时按后缀判断（determineMediaType，UNKNOWN 兜底） */
  private static mediaTypeOf(item: EpubManifestItem): MediaType {
    const known: MediaType | null = MEDIA_TYPES.get(item.mediaType);
    if (known !== null) {
      return known;
    }
    return EpubBookAssembler.mediaTypeByHref(item.href);
  }

  /** determineMediaType：按 MEDIA_TYPE_DEFS 顺序比后缀，UNKNOWN（空后缀）最后兜底 */
  private static mediaTypeByHref(href: string): MediaType {
    for (let i: number = 0; i < MEDIA_TYPE_DEFS.length; i++) {
      const def: MediaTypeDef = MEDIA_TYPE_DEFS[i];
      if (def.name === 'application/xhtml+xml') {
        for (let k: number = 0; k < XHTML_EXTENSIONS.length; k++) {
          if (EpubBookAssembler.endsWithIgnoreCase(href, XHTML_EXTENSIONS[k])) {
            return MEDIA_TYPES.xhtml();
          }
        }
        continue;
      }
      if (def.extension.length === 0) {
        return MEDIA_TYPES.unknown();
      }
      if (EpubBookAssembler.endsWithIgnoreCase(href, def.extension)) {
        const mediaType: MediaType | null = MEDIA_TYPES.get(def.name);
        if (mediaType !== null) {
          return mediaType;
        }
      }
    }
    return MEDIA_TYPES.unknown();
  }

  private static isNcx(item: EpubManifestItem): boolean {
    if (item.mediaType === MEDIA_TYPES.ncx().toString()) {
      return true;
    }
    if (item.mediaType.length > 0) {
      return false;
    }
    return EpubBookAssembler.endsWithIgnoreCase(item.href, '.ncx');
  }

  private static isXhtml(mediaType: MediaType | null): boolean {
    return mediaType !== null && mediaType.toString() === MEDIA_TYPES.xhtml().toString();
  }

  /** mediaType.toString().indexOf("htm") >= 0 的等价判断（application/xhtml+xml / text/html） */
  private static isTextMedia(mediaType: MediaType): boolean {
    return mediaType.toString().indexOf('htm') >= 0;
  }

  private static endsWithIgnoreCase(text: string, suffix: string): boolean {
    if (suffix.length > text.length) {
      return false;
    }
    const offset: number = text.length - suffix.length;
    for (let i: number = 0; i < suffix.length; i++) {
      const a: number = EpubBookAssembler.lowerAscii(text.charCodeAt(offset + i));
      const b: number = EpubBookAssembler.lowerAscii(suffix.charCodeAt(i));
      if (a !== b) {
        return false;
      }
    }
    return true;
  }

  private static lowerAscii(code: number): number {
    return code >= 0x41 && code <= 0x5a ? code + 32 : code;
  }

  private static dirName(path: string): string {
    const index: number = path.lastIndexOf('/');
    return index > 0 ? path.substring(0, index) : '';
  }

  /** epublib StringUtil.isBlank（只认 Character.isWhitespace） */
  private static isBlank(text: string | null): boolean {
    return Strings.isBlank(text);
  }

  /** epublib StringUtil.substringBefore：缺分隔符返回原串 */
  private static substringBefore(text: string, separator: string): string {
    const at: number = text.indexOf(separator);
    return at < 0 ? text : text.substring(0, at);
  }

  /** epublib StringUtil.substringAfter：缺分隔符返回空串（与 Kotlin stdlib 相反） */
  private static substringAfter(text: string, separator: string): string {
    const at: number = text.indexOf(separator);
    return at < 0 ? '' : text.substring(at + separator.length);
  }

  /** epublib StringUtil.substringBeforeLast：缺分隔符返回原串 */
  private static substringBeforeLast(text: string, separator: string): string {
    const at: number = text.lastIndexOf(separator);
    return at < 0 ? text : text.substring(0, at);
  }
}
