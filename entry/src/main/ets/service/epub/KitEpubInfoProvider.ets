import { fileIo } from '@kit.CoreFileKit';
import { Book } from '../../data/entities/Book';
import { EpubBook, Resource, SpineReference, TOCReference } from '../../lib/epublib/Epublib';
import { Logger } from '../../utils/AppLog';

/**
 * ReaderKit bookParser 适配层（#135 候选 C）。
 *
 * 两条路径，单一数据出口（不重复实现解析）：
 *   ① kit 路径：运行期变量动态 import('@kit.ReaderKit') 取 BookParserHandler，读 BookInfo / CatalogItem /
 *      SpineItem；变量动态 import 加载 API 无需 runtimeOnly（权威：viking://resources/huawei/capabilities/
 *      arkts-dynamic-import.md/动态加载/动态import实现中的关键点/动态import变量表达式）。
 *   ② 兜底路径：kit 不可用（OpenHarmony 纯开源 SDK 无系统 kit / 模拟器 / API < 5.0.4(16) / 非中国区）时，
 *      读 canonical 装配产物 EpubBook（由调用方经 canonicalBuilder 注入，来源 = EpubBookParser
 *      + EpubBookAssembler + @kit.ArkTS xml），把 TOC/spine/封面按本文件声明的模型做扁映射。
 *
 * 历史（2026-12-16 裁决 1）：本文件曾内嵌一遍手写 OPF/NCX 扫描（firstTagText / readRootfile / readAttr /
 * stripTag / collectItemrefs / collectNavPoints / resolvePath / parseRegistrationFace / opfDirOf），
 * 与 canonical 管线同语义面重复，已整段删除；兜底一律走 canonical，不再有第二遍扫描。
 *
 * 运行期验证边界：ReaderKit 暂不支持模拟器（权威：viking://resources/huawei/capabilities/
 * reader-introduction.md「本Kit暂不支持模拟器」），故 kit 分支的真值只能在真机取证；本仓静态自验覆盖
 * 兜底路径与接线可达性。
 */
/** @kit.ReaderKit 的最小模块面（动态 import 后按此取 bookParser）。 */
interface KitModuleFace {
  bookParser: KitBookParserFace;
}

/** bookParser 面：仅 getDefaultHandler（返回值真机侧为 BookParserHandler）。 */
interface KitBookParserFace {
  getDefaultHandler(path: string): Promise<KitBookParserHandlerFace>;
}

/**
 * BookParserHandler 最小面（字段名与方法集逐条对齐权威 d.ts：
 * /opt/deveco-sdk/HarmonySDK/26.0.1/hms/ets/api/@hms.core.readerservice.bookParser.d.ts:28-135，@since 5.0.4(16)）。
 * 返回面（BookInfo/CatalogItem/SpineItem）在跨语言边界上是动态对象，取用时统一走 marshal()。
 */
interface KitBookParserHandlerFace {
  getBookInfo(): object;
  getCatalogList(): object[];
  getSpineList(): object[];
}

/** 兜底构造器：返回 canonical 装配产物（由 EpubBookParser 注入，避免本文件反向依赖）。 */
export type CanonicalBookBuilder = (dir: string) => EpubBook;

export class KitEpubInfoProvider {
  private cacheRoot: string = '';
  private canonicalBuilder: CanonicalBookBuilder | null = null;
  /** 单个 provider 实例内的 canonical 装配缓存（一次会话内同一本只装一次）。 */
  private canonicalBook: EpubBook | null = null;
  private canonicalReady: boolean = false;
  /** BookParserHandler 缓存：`@kit.*` 为应用级单例模块，缺失即环境无 kit（会话内不会变）。 */
  private static handlerCache: Map<string, KitBookParserHandlerFace> =
    new Map<string, KitBookParserHandlerFace>();

  constructor(canonicalBuilder: CanonicalBookBuilder) {
    this.canonicalBuilder = canonicalBuilder;
  }

  setCacheRoot(dir: string): void {
    this.cacheRoot = dir;
  }

  /**
   * kit 运行时探测：变量动态 import('@kit.ReaderKit')。
   * 开源 SDK / 模拟器 / 低版本真机下解析失败 → null（走 canonical 兜底）。
   */
  async tryGetHandler(epubPath: string): Promise<KitBookParserHandlerFace | null> {
    const path: string = epubPath.startsWith('file://') ? epubPath.substring('file://'.length) : epubPath;
    if (!fileIo.accessSync(path)) {
      return null;
    }
    const cached: KitBookParserHandlerFace | undefined = KitEpubInfoProvider.handlerCache.get(path);
    if (cached !== undefined) {
      return cached;
    }
    try {
      // specifier 由运行期变量给出、非字面量 → 编译期不解析该 kit（m1int 编译面规避）。
      const kitSpecifier: string = '@kit.' + 'ReaderKit';
      const kitMod: KitModuleFace = await import(kitSpecifier) as KitModuleFace;
      const handler: KitBookParserHandlerFace = await kitMod.bookParser.getDefaultHandler(path);
      KitEpubInfoProvider.handlerCache.set(path, handler);
      return handler;
    } catch (err) {
      Logger.warn('KitEpubInfoProvider: kit 不可用（开源 SDK/模拟器/低版本），走 canonical 兜底: ' +
        (err as Error).message);
      return null;
    }
  }

  /**
   * 书籍信息：kit BookInfo(bookTitle/bookCreator/bookLanguage) 优先，空值回落 canonical dc:title/dc:creator。
   */
  async readBookInfo(book: Book): Promise<BookKitInfo> {
    const info: BookKitInfo = new BookKitInfo();
    // 兜底（canonical）：目录树首项标题 + 装配器 coverPage。
    // 注意：这里刻意不引「OPF 元数据首标题」——canonical 的元数据读取在 EpubBookParser.upBookInfo/
    // readMetadata 一处，重复一份即违反 §5.1。首标题口径与 EpubFile.parseFirstPage 同源。
    const dir: string = this.extractedDirOf(book);
    if (dir.length > 0) {
      const e: EpubBook | null = this.canonicalOf(dir);
      if (e !== null) {
        info.ok = true;
        info.title = KitEpubInfoProvider.firstTocTitle(e.getTableOfContents().getTocReferences(), 0);
        const cover: Resource | null = e.getCoverPage();
        info.coverInBookPath = cover === null ? '' : cover.href;
      }
      if (info.title.length === 0) {
        // 与 EpubBookParser.upBookInfo 同口径：title 为空回落 originName（去掉 .epub）
        info.title = book.originName.replaceAll('.epub', '');
      }
    }
    // kit 优先：可用即覆盖 canonical 值；不可用保留 canonical（本批不接 readAuthor/readCover 之外的消费面）。
    const handler: KitBookParserHandlerFace | null = await this.tryGetHandler(this.sandboxPathOf(book));
    if (handler === null) {
      return info;
    }
    info.kitAvailable = true;
    info.ok = true;
    info.bookType = 'epub';
    const bookInfo: object = KitEpubInfoProvider.marshal(handler.getBookInfo());
    const kitTitle: string = KitEpubInfoProvider.readString(bookInfo, 'bookTitle');
    if (kitTitle.length > 0) {
      info.title = kitTitle;
    }
    const kitCreator: string = KitEpubInfoProvider.readString(bookInfo, 'bookCreator');
    if (kitCreator.length > 0) {
      info.author = kitCreator;
    }
    const kitLanguage: string = KitEpubInfoProvider.readString(bookInfo, 'bookLanguage');
    if (kitLanguage.length > 0) {
      info.language = kitLanguage;
    }
    const kitCover: string = KitEpubInfoProvider.readString(bookInfo, 'bookCoverImage');
    if (kitCover.length > 0) {
      info.coverInBookPath = kitCover;
    }
    return info;
  }

  /**
   * 目录列表：kit CatalogItem[](catalogName/catalogLevel/href/resourceFile) 优先，
   * 不可用回落 canonical TOCReference 树（按层级序扁平化，level 与 kit catalogLevel 同义）。
   */
  async readCatalogList(book: Book): Promise<KitCatalogItem[]> {
    const handler: KitBookParserHandlerFace | null = await this.tryGetHandler(this.sandboxPathOf(book));
    if (handler !== null) {
      const fromKit: KitCatalogItem[] = this.catalogFromKit(handler.getCatalogList());
      if (fromKit.length > 0) {
        return fromKit;
      }
    }
    const dir: string = this.extractedDirOf(book);
    if (dir.length === 0) {
      return [];
    }
    const e: EpubBook | null = this.canonicalOf(dir);
    if (e === null) {
      return [];
    }
    const toc: TOCReference[] | null = e.getTableOfContents().getTocReferences();
    if (toc === null) {
      return [];
    }
    const refs: TOCReference[] = toc;
    const result: KitCatalogItem[] = [];
    this.appendTocRefs(refs, 0, result);
    return result;
  }

  /**
   * spine 列表：kit SpineItem[](idRef/index/href) 优先，不可用回落 canonical SpineReference 序。
   */
  async readSpineList(book: Book): Promise<KitSpineItem[]> {
    const handler: KitBookParserHandlerFace | null = await this.tryGetHandler(this.sandboxPathOf(book));
    if (handler !== null) {
      const fromKit: KitSpineItem[] = this.spineFromKit(handler.getSpineList());
      if (fromKit.length > 0) {
        return fromKit;
      }
    }
    const dir: string = this.extractedDirOf(book);
    if (dir.length === 0) {
      return [];
    }
    const e: EpubBook | null = this.canonicalOf(dir);
    if (e === null) {
      return [];
    }
    const spineRefs: SpineReference[] = e.getSpine().getSpineReferences();
    const result: KitSpineItem[] = [];
    for (let i: number = 0; i < spineRefs.length; i++) {
      const resource: Resource | null = spineRefs[i].getResource();
      if (resource === null) {
        continue;
      }
      const item: KitSpineItem = new KitSpineItem();
      item.idRef = resource.id === null ? '' : resource.id;
      item.href = resource.href;
      item.index = result.length;
      result.push(item);
    }
    return result;
  }

  /** 封面：kit BookInfo.bookCoverImage 优先，不可用回落 canonical coverPage.href（只回路径，不读字节）。 */
  async readCoverPath(book: Book): Promise<string> {
    const handler: KitBookParserHandlerFace | null = await this.tryGetHandler(this.sandboxPathOf(book));
    if (handler !== null) {
      const bookInfo: object = KitEpubInfoProvider.marshal(handler.getBookInfo());
      const kitCover: string = KitEpubInfoProvider.readString(bookInfo, 'bookCoverImage');
      if (kitCover.length > 0) {
        return kitCover;
      }
    }
    const dir: string = this.extractedDirOf(book);
    if (dir.length === 0) {
      return '';
    }
    const e: EpubBook | null = this.canonicalOf(dir);
    if (e === null) {
      return '';
    }
    const cover: Resource | null = e.getCoverPage();
    return cover === null ? '' : cover.href;
  }

  // ===== canonical 兜底（单次装配 + 扁映射；解析语义全在 EpubBookParser/EpubBookAssembler）=====//

  private canonicalOf(dir: string): EpubBook | null {
    if (!this.canonicalReady) {
      this.canonicalReady = true;
      const builder: CanonicalBookBuilder | null = this.canonicalBuilder;
      if (builder !== null) {
        try {
          this.canonicalBook = builder(dir);
        } catch (err) {
          Logger.warn('KitEpubInfoProvider: canonical 装配失败，信息面回落空值: ' + (err as Error).message);
          this.canonicalBook = null;
        }
      }
    }
    return this.canonicalBook;
  }

  private appendTocRefs(refs: TOCReference[], level: number, result: KitCatalogItem[]): void {
    for (let i: number = 0; i < refs.length; i++) {
      const ref: TOCReference = refs[i];
      const item: KitCatalogItem = new KitCatalogItem();
      const title: string | null = ref.title;
      item.name = title === null ? '' : title;
      item.href = ref.getCompleteHref();
      const resource: Resource | null = ref.getResource();
      item.resourceFile = resource === null ? '' : resource.href;
      item.level = level;
      item.index = result.length;
      result.push(item);
      this.appendTocRefs(TOCReference.childrenOrEmpty(ref), level + 1, result);
    }
  }

  private catalogFromKit(raw: object[]): KitCatalogItem[] {
    const result: KitCatalogItem[] = [];
    for (let i: number = 0; i < raw.length; i++) {
      const plain: object = KitEpubInfoProvider.marshal(raw[i]);
      const item: KitCatalogItem = new KitCatalogItem();
      item.name = KitEpubInfoProvider.readString(plain, 'catalogName');
      const level: number = KitEpubInfoProvider.readNumber(plain, 'catalogLevel', -1);
      item.level = level < 0 ? 0 : level;
      item.href = KitEpubInfoProvider.readString(plain, 'href');
      item.resourceFile = KitEpubInfoProvider.readString(plain, 'resourceFile');
      item.index = i;
      result.push(item);
    }
    return result;
  }

  private spineFromKit(raw: object[]): KitSpineItem[] {
    const result: KitSpineItem[] = [];
    for (let i: number = 0; i < raw.length; i++) {
      const plain: object = KitEpubInfoProvider.marshal(raw[i]);
      const item: KitSpineItem = new KitSpineItem();
      item.idRef = KitEpubInfoProvider.readString(plain, 'idRef');
      item.href = KitEpubInfoProvider.readString(plain, 'href');
      const index: number = KitEpubInfoProvider.readNumber(plain, 'index', -1);
      item.index = index < 0 ? i : index;
      result.push(item);
    }
    return result;
  }

  private sandboxPathOf(book: Book): string {
    return book.bookUrl.startsWith('file://') ? book.bookUrl.substring('file://'.length) : book.bookUrl;
  }

  private extractedDirOf(book: Book): string {
    const root: string = this.cacheRoot;
    if (root.length === 0) {
      return '';
    }
    const dir: string = root + '/epub/' + KitEpubInfoProvider.hashOf(book.bookUrl);
    return fileIo.accessSync(dir + '/META-INF/container.xml') ? dir : '';
  }

  /** djb2（与 EpubBookParser.hashOf 同式）：解压缓存目录名。 */
  private static hashOf(source: string): string {
    let hash: number = 5381;
    for (let i: number = 0; i < source.length; i++) {
      hash = ((hash << 5) + hash + source.charCodeAt(i)) & 0x7fffffff;
    }
    return hash.toString(16);
  }

  /**
   * 目录树首个非空标题（深度优先、文档序）：与 EpubFile.parseFirstPage 的取首项口径同源；
   * 无标题/空目录返回 ''，由调用方回落 originName。
   */
  private static firstTocTitle(refs: TOCReference[] | null, depth: number): string {
    if (refs === null) {
      return '';
    }
    if (depth > 32) {
      return '';
    }
    const list: TOCReference[] = refs;
    for (let i: number = 0; i < list.length; i++) {
      const ref: TOCReference = list[i];
      const title: string | null = ref.title;
      if (title !== null && title.length > 0) {
        return title;
      }
      const nested: string = KitEpubInfoProvider.firstTocTitle(TOCReference.childrenOrEmpty(ref), depth + 1);
      if (nested.length > 0) {
        return nested;
      }
    }
    return '';
  }

  // ===== kit 返回值的结构化读取（不引 ESObject、不引索引签名）=====//

  /**
   * 跨语言对象 → 可按键读取的 Object：JSON 往返。
   *
   * ArkTS 不支持索引签名（本仓 AppConfigStoreDaoImpl:37/:75 同结论），
   * 而 `JSON.parse(...) as Record<string, T>` 是本仓既有且已编译通过的按键读取写法
   * （Book.ets:584、BookChapter.ets:224）。每次读取回落 '' / defaultVal，不抛。
   */
  private static marshal(value: object): object {
    // 目标: JSON 往返后必为可读对象（对象→'{}'、数组→'[]'、标量原样）；失败返回占位对象，调用方统一 readField 回落。
    try {
      return JSON.parse(JSON.stringify(value)) as object;
    } catch (err) {
      return new Object();
    }
  }

  private static readField(record: object, key: string, defaultVal: string): string {
    const view: Record<string, string> = record as Record<string, string>;
    const value: string = view[key];
    return value === undefined || value === null ? defaultVal : value;
  }

  private static readString(record: object, key: string): string {
    return KitEpubInfoProvider.readField(record, key, '');
  }

  private static readNumber(record: object, key: string, defaultVal: number): number {
    const raw: string = KitEpubInfoProvider.readField(record, key, '');
    if (raw.length === 0) {
      return defaultVal;
    }
    const parsed: number = Number(raw);
    return Number.isNaN(parsed) ? defaultVal : parsed;
  }
}

/** CatalogItem 消费面（kit CatalogItem 与 canonical TOCReference 的共同出口）。 */
export class KitCatalogItem {
  name: string = '';
  href: string = '';
  resourceFile: string = '';
  level: number = 0;
  index: number = 0;
}

/** SpineItem 消费面（kit SpineItem 与 canonical SpineReference 的共同出口）。 */
export class KitSpineItem {
  idRef: string = '';
  index: number = 0;
  href: string = '';
}

/** BookInfo 消费面（kit BookInfo 优先 + canonical 回落）。 */
export class BookKitInfo {
  ok: boolean = false;
  title: string = '';
  author: string = '';
  identifier: string = '';
  language: string = '';
  bookType: string = '';
  coverInBookPath: string = '';
  kitAvailable: boolean = false;
}
