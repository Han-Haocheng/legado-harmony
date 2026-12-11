import { bookParser } from '@kit.ReaderKit';
import { fileIo } from '@kit.CoreFileKit';
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { Book } from '../../data/entities/Book';
import { Logger } from '../../utils/AppLog';

/**
 * ReaderKit bookParser 适配层（#135 候选 C 路线）。
 *
 * 覆盖面（对照 #135 表）：
 * - 完全覆盖：ZIP+OPF/NCX/XHTML 的**解析入口**（kit 内部黑盒，不再手写读面）；
 * - 部分覆盖：BookInfo（title/creator/cover 路径）、CatalogItem（层级靠 level 序推断，无 children 显式字段）、
 *   SpineItem（idRef/index/href；linear 预留字段不支持）；
 * - 不覆盖：Identifier scheme/bookId、Date event、Relator 角色、manifest properties 细粒度、EPUB 写出面
 *   ——这些继续由批 A/B/C 已落数据模型（Epublib.ets）与 EpubBookAssembler 管线供给。
 *
 * 失效范围： getDefaultHandler 只收**应用沙箱目录内**的本地 epub 文件；模拟器不支持；API 版本 5.0.4(16)+；
 * 仅中国境内。kit 全部调用失败时静默返回空结果，调用方降级回 EpubBookParser 既有管线（golden 基线口径）。
 */
export class KitEpubInfoProvider {
  private cacheRoot: string = '';

  setCacheRoot(dir: string): void {
    this.cacheRoot = dir;
  }

  /** kit 可用性探测：拿到 handler 即视为可用（失败静默）。 */
  async tryGetHandler(epubPath: string): Promise<bookParser.BookParserHandler | null> {
    try {
      const context = getContext() as common.UIAbilityContext;
      // getDefaultHandler 只认沙箱路径：把 file:// 前缀剥掉，源文件需在沙箱内（导入落点即沙箱）
      const path: string = epubPath.startsWith('file://') ? epubPath.substring('file://'.length) : epubPath;
      if (!fileIo.accessSync(path)) {
        return null;
      }
      const handler: bookParser.BookParserHandler = await bookParser.getDefaultHandler(path);
      return handler;
    } catch (err) {
      const error = err as BusinessError;
      Logger.warn('KitEpubInfoProvider: getDefaultHandler failed: ' + error.code + ' ' + error.message);
      return null;
    }
  }

  /**
   * 书籍信息（title/author/cover 路径）——BookInfo 全量消费。
   * 返回 bookTitle/author/coverImagePath；kit 不可用或字段缺失时对应字段为空串。
   */
  async readBookInfo(book: Book): Promise<BookKitInfo> {
    const info: BookKitInfo = new BookKitInfo();
    const epubPath: string = book.bookUrl.startsWith('file://') ? book.bookUrl.substring('file://'.length) : book.bookUrl;
    const handler: bookParser.BookParserHandler | null = await this.tryGetHandler(epubPath);
    if (handler === null) {
      return info;
    }
    try {
      const bookInfo: bookParser.BookInfo = handler.getBookInfo();
      info.title = bookInfo.bookTitle ?? '';
      info.author = bookInfo.bookCreator ?? '';
      info.bookType = bookInfo.bookType ?? '';
      info.coverInBookPath = bookInfo.bookCoverImage ?? '';
      info.ok = true;
    } catch (err) {
      const error = err as BusinessError;
      Logger.warn('KitEpubInfoProvider: getBookInfo failed: ' + error.code + ' ' + error.message);
    }
    return info;
  }

  /**
   * 目录列表：CatalogItem[] -> (name, href, level) 三元组。
   * CatalogItem 无显式 children 字段（层级靠 catalogLevel 顺序推断），消费方按 level 重建树。
   */
  async readCatalogList(book: Book): Promise<KitCatalogItem[]> {
    const result: KitCatalogItem[] = [];
    const epubPath: string = book.bookUrl.startsWith('file://') ? book.bookUrl.substring('file://'.length) : book.bookUrl;
    const handler: bookParser.BookParserHandler | null = await this.tryGetHandler(epubPath);
    if (handler === null) {
      return result;
    }
    try {
      const items: bookParser.CatalogItem[] = handler.getCatalogList();
      for (let i: number = 0; i < items.length; i++) {
        const item: bookParser.CatalogItem = items[i];
        const converted: KitCatalogItem = new KitCatalogItem();
        converted.name = item.catalogName;
        converted.href = item.href ?? '';
        converted.resourceFile = item.resourceFile ?? '';
        converted.level = item.catalogLevel ?? 0;
        converted.index = i;
        result.push(converted);
      }
    } catch (err) {
      const error = err as BusinessError;
      Logger.warn('KitEpubInfoProvider: getCatalogList failed: ' + error.code + ' ' + error.message);
    }
    return result;
  }

  /**
   * spine 列表：SpineItem[] -> (idRef/index/href)。
   */
  async readSpineList(book: Book): Promise<KitSpineItem[]> {
    const result: KitSpineItem[] = [];
    const epubPath: string = book.bookUrl.startsWith('file://') ? book.bookUrl.substring('file://'.length) : book.bookUrl;
    const handler: bookParser.BookParserHandler | null = await this.tryGetHandler(epubPath);
    if (handler === null) {
      return result;
    }
    try {
      const items: bookParser.SpineItem[] = handler.getSpineList();
      for (let i: number = 0; i < items.length; i++) {
        const item: bookParser.SpineItem = items[i];
        const converted: KitSpineItem = new KitSpineItem();
        converted.idRef = item.idRef;
        converted.index = item.index;
        converted.href = item.href;
        result.push(converted);
      }
    } catch (err) {
      const error = err as BusinessError;
      Logger.warn('KitEpubInfoProvider: getSpineList failed: ' + error.code + ' ' + error.message);
    }
    return result;
  }

  /** 单书脊内容字符串（kit 的 getSpineItemContent）。 */
  async readSpineItemContent(book: Book, spineIndex: number): Promise<string> {
    const epubPath: string = book.bookUrl.startsWith('file://') ? book.bookUrl.substring('file://'.length) : book.bookUrl;
    const handler: bookParser.BookParserHandler | null = await this.tryGetHandler(epubPath);
    if (handler === null) {
      return '';
    }
    try {
      const content: string = await handler.getSpineItemContent(spineIndex);
      return content;
    } catch (err) {
      const error = err as BusinessError;
      Logger.warn('KitEpubInfoProvider: getSpineItemContent failed: ' + error.code + ' ' + error.message);
      return '';
    }
  }

  /** 资源字节（getResourceContent：spineIndex=-1 取书封）。返回 ArrayBuffer 或 null。 */
  async readResourceBytes(book: Book, spineIndex: number, filePath: string): Promise<ArrayBuffer | null> {
    const epubPath: string = book.bookUrl.startsWith('file://') ? book.bookUrl.substring('file://'.length) : book.bookUrl;
    const handler: bookParser.BookParserHandler | null = await this.tryGetHandler(epubPath);
    if (handler === null) {
      return null;
    }
    try {
      const data: ArrayBuffer = await handler.getResourceContent(spineIndex, filePath);
      return data.byteLength === 0 ? null : data;
    } catch (err) {
      const error = err as BusinessError;
      Logger.warn('KitEpubInfoProvider: getResourceContent failed: ' + error.code + ' ' + error.message);
      return null;
    }
  }

  /** 封面字节落到 cacheRoot/covers（与 EpubBookParser.readCover 同落盘口径），返回沙箱路径或空串。 */
  async readCover(book: Book): Promise<string> {
    if (this.cacheRoot.length === 0) {
      return '';
    }
    const epubPath: string = book.bookUrl.startsWith('file://') ? book.bookUrl.substring('file://'.length) : book.bookUrl;
    const handler: bookParser.BookParserHandler | null = await this.tryGetHandler(epubPath);
    if (handler === null) {
      return '';
    }
    try {
      const data: ArrayBuffer = await handler.getResourceContent(-1, '');
      if (data.byteLength === 0) {
        return '';
      }
      const coverDir: string = this.cacheRoot + '/covers';
      if (!fileIo.accessSync(coverDir)) {
        fileIo.mkdirSync(coverDir, true);
      }
      const dest: string = coverDir + '/kit-' + this.hashOf(book.bookUrl) + '.jpg';
      const file = fileIo.openSync(dest, fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
      try {
        fileIo.writeSync(file.fd, data);
      } finally {
        fileIo.closeSync(file);
      }
      return dest;
    } catch (err) {
      Logger.warn('KitEpubInfoProvider: readCover failed: ' + (err as Error).message);
      return '';
    }
  }

  private hashOf(source: string): string {
    let hash: number = 5381;
    for (let i = 0; i < source.length; i++) {
      hash = ((hash << 5) + hash + source.charCodeAt(i)) & 0x7fffffff;
    }
    return hash.toString(16);
  }
}

/** BookInfo 消费面（批 C Data 模型字段值的兼容形态）。 */
export class BookKitInfo {
  ok: boolean = false;
  title: string = '';
  author: string = '';
  bookType: string = '';
  coverInBookPath: string = '';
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
