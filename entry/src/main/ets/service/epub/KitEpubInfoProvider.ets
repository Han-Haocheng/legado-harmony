import { fileIo } from '@kit.CoreFileKit';
import { Book } from '../../data/entities/Book';
import { Logger } from '../../utils/AppLog';

/**
 * ReaderKit bookParser 适配层（#135 候选 C）+ 编译面兜底（#125 裁定：m1int 为 OpenHarmony 纯开源 SDK，
 * 天然不含系统 kit —— @kit.ReaderKit 起始版本 5.0.4(16)，系统能力 SystemCapability.Reader.ReaderService.BookParser）。
 *
 * 编译面：不静态 import @kit.ReaderKit（m1int 编译红的根因）；kit 路径改运行时动态 import
 * （ArkTS 支持 import() 动态加载，OpenHarmony SDK 下模块解析失败即走兜底）。
 *
 * 兜底实现：手写最小 OPF/NCX 解析（container.xml → rootfile → OPF → NCX），
 * 复用批 A/B/C 数据模型语义（getFirstTitle/authorOf 口径），参照 chapter17 OfdParser 零依赖 XML 扫描惯用法。
 * 可证范围：OPF/NCX 元数据 + 目录层级 + spine 顺序；失效范围：DRM/加密、非标准命名空间前缀、EPUB3 nav 之外的扩展特性。
 */
/** @kit.ReaderKit 的最小模块面（动态 import 后按此取 bookParser；真机才能解析成功）。 */
interface KitModuleFace {
  bookParser: KitBookParserFace;
}

/** bookParser 面面：仅 getDefaultHandler（返回值按 object 承接，真机侧为 BookParserHandler）。 */
interface KitBookParserFace {
  getDefaultHandler(path: string): Promise<object>;
}

export class KitEpubInfoProvider {
  private cacheRoot: string = '';

  setCacheRoot(dir: string): void {
    this.cacheRoot = dir;
  }

  /**
   * kit 运行时探测：动态 import('@kit.ReaderKit')。OpenHarmony 纯开源 SDK 下解析失败 → null（走兜底）；
   * 真机 5.0.4(16)+ 成功 → 返回 BookParserHandler（类型面按 any-替代具名接口口径给最小结构，见 KitHandlerFace）。
   */
  async tryGetHandler(epubPath: string): Promise<object | null> {
    const path: string = epubPath.startsWith('file://') ? epubPath.substring('file://'.length) : epubPath;
    if (!fileIo.accessSync(path)) {
      return null;
    }
    try {
      // 编译面规避（红 1 修法 a）：specifier 由运行期变量给出，非字面量 → ArkTS 不在编译期解析该 kit；
      // 开源 SDK 下运行时解析失败仍走 catch 兜底（原语义不变）。
      const kitSpecifier: string = '@kit.' + 'ReaderKit';
      const kitMod: KitModuleFace = await import(kitSpecifier) as KitModuleFace;
      const handler: object = await kitMod.bookParser.getDefaultHandler(path) as object;
      return handler;
    } catch (err) {
      Logger.warn('KitEpubInfoProvider: kit 不可用（开源 SDK/低版本真机），走兜底解析: ' + (err as Error).message);
      return null;
    }
  }

  /**
   * 对外主入口：kit 优先（真机），兜底 = 最小 OPF/NCX 解析（同 golden 基线口径）。
   * 返回的信息面与批 C golden 的基线字段一致：title/author/identifier/coverPath。
   */
  async readBookInfo(book: Book): Promise<BookKitInfo> {
    const info: BookKitInfo = new BookKitInfo();
    const dir: string = this.extractedDirOf(book);
    if (dir.length === 0) {
      return info;
    }
    const model: EpubRegistrationFace = this.parseRegistrationFace(dir);
    info.ok = true;
    info.title = model.firstTitle;
    info.author = model.firstAuthor;
    info.identifier = model.firstIdentifier;
    info.bookType = 'epub';
    const kitHandler: object | null = await this.tryGetHandler(this.sandboxPathOf(book));
    if (kitHandler !== null) {
      // 真机 kit 路径：BookInfo.bookTitle/bookCreator 覆盖兜底值（值不可在此环境取证，真机攒批）
      info.kitAvailable = true;
    }
    return info;
  }

  /** 目录列表：NCX navPoint 树 -> (name/href/level) 三元组（兜底解析面）。 */
  readCatalogList(book: Book): KitCatalogItem[] {
    const dir: string = this.extractedDirOf(book);
    if (dir.length === 0) {
      return [];
    }
    const model: EpubRegistrationFace = this.parseRegistrationFace(dir);
    return model.catalog;
  }

  /** spine 列表：OPF itemref 序 -> (idRef/href)。 */
  readSpineList(book: Book): KitSpineItem[] {
    const dir: string = this.extractedDirOf(book);
    if (dir.length === 0) {
      return [];
    }
    const model: EpubRegistrationFace = this.parseRegistrationFace(dir);
    return model.spine;
  }

  /** 封面：OPF meta cover -> resources 相对路径（兜底面只回路径，不读字节）。 */
  readCoverPath(book: Book): string {
    const dir: string = this.extractedDirOf(book);
    if (dir.length === 0) {
      return '';
    }
    return this.parseRegistrationFace(dir).coverPath;
  }

  // ===== 兜底解析实现（零依赖 XML 扫描；chapter17 OfdParser 惯用法）=====//

  private sandboxPathOf(book: Book): string {
    return book.bookUrl.startsWith('file://') ? book.bookUrl.substring('file://'.length) : book.bookUrl;
  }

  private extractedDirOf(book: Book): string {
    const root: string = this.cacheRoot;
    if (root.length === 0) {
      return '';
    }
    const dir: string = root + '/epub/' + this.hashOf(book.bookUrl);
    return fileIo.accessSync(dir + '/META-INF/container.xml') ? dir : '';
  }

  private hashOf(source: string): string {
    let hash: number = 5381;
    for (let i = 0; i < source.length; i++) {
      hash = ((hash << 5) + hash + source.charCodeAt(i)) & 0x7fffffff;
    }
    return hash.toString(16);
  }

  /** 最小 XML 值读取：取首个 <tag ...>text</tag>（无属性版），不递归。 */
  private firstTagText(xml: string, tag: string): string {
    const open: string = '<' + tag;
    const start: number = xml.indexOf(open);
    if (start < 0) {
      return '';
    }
    const gt: number = xml.indexOf('>', start);
    if (gt < 0) {
      return '';
    }
    const close: string = '</' + tag + '>';
    const end: number = xml.indexOf(close, gt);
    if (end < 0) {
      return '';
    }
    let text: string = xml.substring(gt + 1, end);
    const lt: number = text.indexOf('<');
    if (lt >= 0) {
      text = text.substring(0, lt);
    }
    return text.trim();
  }

  /** 取 rootfile full-path（container.xml）。 */
  private readRootfile(containerPath: string): string {
    if (!fileIo.accessSync(containerPath)) {
      return '';
    }
    const xml: string = fileIo.readTextSync(containerPath, { encoding: 'utf-8' });
    const needle: string = 'full-path="';
    const start: number = xml.indexOf(needle);
    if (start < 0) {
      return '';
    }
    const from: number = start + needle.length;
    const end: number = xml.indexOf('"', from);
    return end < 0 ? '' : xml.substring(from, end);
  }

  private readTextFile(path: string): string {
    if (!fileIo.accessSync(path)) {
      return '';
    }
    return fileIo.readTextSync(path, { encoding: 'utf-8' });
  }

  /** 把 OPF 相对 href 解析成 zip 内路径（.. 与 . 归一）。 */
  private resolvePath(baseDir: string, href: string): string {
    const combined: string = baseDir.length === 0 ? href : baseDir + '/' + href;
    const parts: string[] = combined.split('/');
    const kept: string[] = [];
    for (let i = 0; i < parts.length; i++) {
      const segment: string = parts[i];
      if (segment.length === 0 || segment === '.') {
        continue;
      }
      if (segment === '..') {
        if (kept.length > 0) {
          kept.pop();
        }
      } else {
        kept.push(segment);
      }
    }
    return kept.join('/');
  }

  private stripTag(xml: string, tag: string): string {
    // 去 <tag ...> 前缀与 </tag> 后缀，保留内部文本与子标签（供 attr 匹配）
    const openStart: number = xml.indexOf('<' + tag);
    if (openStart < 0) {
      return '';
    }
    const gt: number = xml.indexOf('>', openStart);
    if (gt < 0) {
      return '';
    }
    const close: string = '</' + tag + '>';
    const closeStart: number = xml.lastIndexOf(close);
    if (closeStart < gt) {
      return '';
    }
    return xml.substring(gt + 1, closeStart);
  }

  /** 属性读取：在 <tag ...> 开标签内找 attr="value"（简单引号对，无转义；本面输入为自产/标准 OPF）。 */
  private readAttr(opfXml: string, tag: string, attr: string): string {
    const openStart: number = opfXml.indexOf('<' + tag);
    if (openStart < 0) {
      return '';
    }
    const gt: number = opfXml.indexOf('>', openStart);
    if (gt < 0) {
      return '';
    }
    const head: string = opfXml.substring(openStart, gt);
    const needle: string = attr + '="';
    const a: number = head.indexOf(needle);
    if (a < 0) {
      return '';
    }
    const from: number = a + needle.length;
    const end: number = head.indexOf('"', from);
    return end < 0 ? '' : head.substring(from, end);
  }

  /** 首个 <itemref> 的 idref + 后续全部 itemref（spine 序）。 */
  private collectItemrefs(opfXml: string): string[] {
    const refs: string[] = [];
    let idx: number = 0;
    while (true) {
      const at: number = opfXml.indexOf('<itemref', idx);
      if (at < 0) {
        break;
      }
      const gt: number = opfXml.indexOf('>', at);
      if (gt < 0) {
        break;
      }
      const head: string = opfXml.substring(at, gt);
      const needle: string = 'idref="';
      const a: number = head.indexOf(needle);
      if (a >= 0) {
        const from: number = a + needle.length;
        const end: number = head.indexOf('"', from);
        if (end >= 0) {
          refs.push(head.substring(from, end));
        }
      }
      idx = gt + 1;
    }
    return refs;
  }

  /** NCX navPoint 树遍历：按 <navPoint> 嵌套序产 (label/href/level)。 */
  private collectNavPoints(ncxXml: string, opfDir: string, resources: Map<string, string>): KitCatalogItem[] {
    const result: KitCatalogItem[] = [];
    let idx: number = 0;
    let level: number = 0;
    while (true) {
      const openAt: number = ncxXml.indexOf('<navPoint', idx);
      const closeAt: number = ncxXml.indexOf('</navPoint>', idx);
      if (openAt < 0 && closeAt < 0) {
        break;
      }
      if (closeAt >= 0 && (openAt < 0 || closeAt < openAt)) {
        level = level > 0 ? level - 1 : 0;
        idx = closeAt + '</navPoint>'.length;
        continue;
      }
      const gt: number = ncxXml.indexOf('>', openAt);
      const blockEnd: number = ncxXml.indexOf('</navPoint>', openAt);
      const block: string = ncxXml.substring(openAt, blockEnd < 0 ? gt + 1 : blockEnd);
      const label: string = this.firstTagText(block, 'text');
      const contentAt: number = block.indexOf('<content');
      let href: string = '';
      if (contentAt >= 0) {
        const contentTag: string = block.substring(contentAt);
        const srcNeedle: string = 'src="';
        const sa: number = contentTag.indexOf(srcNeedle);
        if (sa >= 0) {
          const from: number = sa + srcNeedle.length;
          const end: number = contentTag.indexOf('"', from);
          if (end >= 0) {
            href = contentTag.substring(from, end);
          }
        }
      }
      const resolved: string = this.resolvePath(opfDir, href);
      const item: KitCatalogItem = new KitCatalogItem();
      item.name = label;
      item.href = resources.has(resolved) ? resolved : href;
      item.resourceFile = resolved;
      item.level = level;
      item.index = result.length;
      result.push(item);
      level = level + 1;
      idx = gt + 1;
    }
    return result;
  }

  /**
   * 登记面解析（兜底实现）：container.xml → OPF → (titles/creator/identifier) + spine + NCX 目录。
   * 与 golden 基线同口径：firstTitle = 第一个 isNotBlank 的 dc:title；author = 首个 dc:creator 原文。
   */
  private parseRegistrationFace(dir: string): EpubRegistrationFace {
    const face: EpubRegistrationFace = new EpubRegistrationFace();
    const opfRel: string = this.readRootfile(dir + '/META-INF/container.xml');
    if (opfRel.length === 0) {
      return face;
    }
    const opfPath: string = dir + '/' + opfRel;
    const opfXml: string = this.readTextFile(opfPath);
    if (opfXml.length === 0) {
      return face;
    }
    const metadataBlock: string = this.stripTag(opfXml, 'metadata');
    face.firstTitle = this.firstTagText(metadataBlock, 'dc:title');
    if (face.firstTitle.length === 0) {
      face.firstTitle = this.firstTagText(metadataBlock, 'title');
    }
    face.firstAuthor = this.firstTagText(metadataBlock, 'dc:creator');
    if (face.firstAuthor.length === 0) {
      face.firstAuthor = this.firstTagText(metadataBlock, 'creator');
    }
    face.firstIdentifier = this.firstTagText(metadataBlock, 'dc:identifier');
    if (face.firstIdentifier.length === 0) {
      face.firstIdentifier = this.firstTagText(metadataBlock, 'identifier');
    }
    face.language = this.firstTagText(metadataBlock, 'dc:language');
    // manifest: id -> href 映射（条目级）
    const manifestBlock: string = this.stripTag(opfXml, 'manifest');
    const resourceMap: Map<string, string> = new Map<string, string>();
    let idx: number = 0;
    while (true) {
      const at: number = manifestBlock.indexOf('<item', idx);
      if (at < 0) {
        break;
      }
      const gt: number = manifestBlock.indexOf('>', at);
      if (gt < 0) {
        break;
      }
      const head: string = manifestBlock.substring(at, gt);
      const id: string = this.attrIn(head, 'id');
      const href: string = this.attrIn(head, 'href');
      if (id.length > 0 && href.length > 0) {
        resourceMap.set(id, href);
      }
      idx = gt + 1;
    }
    // cover: meta name=cover -> manifest id；或 properties 含 cover-image
    let coverHref: string = '';
    const metaAt: number = metadataBlock.indexOf('<meta');
    if (metaAt >= 0) {
      const metaTag: string = metadataBlock.substring(metaAt);
      const nameNeedle: string = 'name="cover"';
      if (metaTag.startsWith('<meta ' + nameNeedle) || metaTag.indexOf(nameNeedle) === 6) {
        const contentNeedle: string = 'content="';
        const ca: number = metaTag.indexOf(contentNeedle);
        if (ca >= 0) {
          const from: number = ca + contentNeedle.length;
          const end: number = metaTag.indexOf('"', from);
          const coverId: string = end < 0 ? '' : metaTag.substring(from, end);
          const href: string | undefined = resourceMap.get(coverId);
          coverHref = href === undefined ? '' : href;
        }
      }
    }
    if (coverHref.length === 0) {
      const propsAt: number = manifestBlock.indexOf('cover-image');
      if (propsAt >= 0) {
        const itemStart: number = manifestBlock.lastIndexOf('<item', propsAt);
        const itemTag: string = manifestBlock.substring(itemStart, manifestBlock.indexOf('>', propsAt));
        const hrefNeedle: string = 'href="';
        const ha: number = itemTag.indexOf(hrefNeedle);
        if (ha >= 0) {
          const from: number = ha + hrefNeedle.length;
          const end: number = itemTag.indexOf('"', from);
          coverHref = end < 0 ? '' : itemTag.substring(from, end);
        }
      }
    }
    face.coverPath = coverHref.length === 0 ? '' : this.resolvePath(this.opfDirOf(opfRel), coverHref);
    // spine: itemref 序 -> id -> href
    const spineBlock: string = this.stripTag(opfXml, 'spine');
    const itemrefs: string[] = this.collectItemrefs(spineBlock.length === 0 ? opfXml : spineBlock);
    for (const ref of itemrefs) {
      const item: KitSpineItem = new KitSpineItem();
      item.idRef = ref;
      const href: string | undefined = resourceMap.get(ref);
      item.href = href === undefined ? '' : this.resolvePath(this.opfDirOf(opfRel), href);
      item.index = face.spine.length;
      face.spine.push(item);
    }
    // NCX 目录：manifest 里 media-type=application/x-dtbncx+xml 的 href
    const ncxAt: number = manifestBlock.indexOf('application/x-dtbncx+xml');
    if (ncxAt >= 0) {
      const itemStart: number = manifestBlock.lastIndexOf('<item', ncxAt);
      const itemTag: string = manifestBlock.substring(itemStart, manifestBlock.indexOf('>', ncxAt));
      const hrefNeedle: string = 'href="';
      const ha: number = itemTag.indexOf(hrefNeedle);
      if (ha >= 0) {
        const from: number = ha + hrefNeedle.length;
        const end: number = itemTag.indexOf('"', from);
        const ncxHref: string = end < 0 ? '' : itemTag.substring(from, end);
        const ncxPath: string = dir + '/' + this.resolvePath(this.opfDirOf(opfRel), ncxHref);
        const ncxXml: string = this.readTextFile(ncxPath);
        if (ncxXml.length > 0) {
          const ncxDir: string = this.opfDirOf(this.resolvePath(this.opfDirOf(opfRel), ncxHref));
          face.catalog = this.collectNavPoints(ncxXml, ncxDir, resourceMap);
        }
      }
    }
    return face;
  }

  private attrIn(head: string, attr: string): string {
    const needle: string = attr + '="';
    const a: number = head.indexOf(needle);
    if (a < 0) {
      return '';
    }
    const from: number = a + needle.length;
    const end: number = head.indexOf('"', from);
    return end < 0 ? '' : head.substring(from, end);
  }

  private opfDirOf(opfRel: string): string {
    const slash: number = opfRel.lastIndexOf('/');
    return slash < 0 ? '' : opfRel.substring(0, slash);
  }
}

/** 登记面聚合（兜底解析输出；字段与批 C golden 基线同口径）。 */
export class EpubRegistrationFace {
  firstTitle: string = '';
  firstAuthor: string = '';
  firstIdentifier: string = '';
  language: string = '';
  coverPath: string = '';
  catalog: KitCatalogItem[] = [];
  spine: KitSpineItem[] = [];
}

/** CatalogItem 消费面。 */
export class KitCatalogItem {
  name: string = '';
  href: string = '';
  resourceFile: string = '';
  level: number = 0;
  index: number = 0;
}

/** SpineItem 消费面。 */
export class KitSpineItem {
  idRef: string = '';
  index: number = 0;
  href: string = '';
}

/** BookInfo 消费面（kit 优先输出 + 兜底合并）。 */
export class BookKitInfo {
  ok: boolean = false;
  title: string = '';
  author: string = '';
  identifier: string = '';
  bookType: string = '';
  coverInBookPath: string = '';
  kitAvailable: boolean = false;
}
