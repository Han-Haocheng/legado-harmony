// 转写自 modules/book/src/main/java/me/ag2s/epublib/epub/{EpubReader,BookProcessor,ResourcesLoader}.java
// + domain/{LazyResource,LazyResourceProvider,EpubResourceProvider,ResourceInputStream}.java + util/CollectionUtil.java（读面）。
// 平台桥：XML 解析走 XmlDocumentParser；ZipInputStream 走 ZipInputStreamLike；AndroidZipFile/ZipFileWrapper 用 zip 转写。
import type { DomDocument, DomElement } from "./epubDomUtil.ts";
import type { MediaType } from "./epubDomain.ts";
import { EpubBook, Resources, Resource, MediaTypes, isBlank } from "./epubDomain.ts";
import { PackageDocumentReader } from "./epubPackageDocReader.ts";
import { NCXDocumentV2, NCXDocumentV3 } from "./epubNcxReader.ts";
import { ResourceUtil, bytesToText } from "./epubResourceUtil.ts";
import type { AndroidZipFile } from "./epubZip.ts";
import { ZipFileWrapper, ZipEntryWrapper } from "./epubZip.ts";
import type { JdkZipFileLike, ByteStream } from "./epubZip.ts";
import type { ZipInputStreamLike, StreamZipEntry } from "./epubReaderTypes.ts";
import type { EpubReaderRef } from "./epubPackageDocReaderTypes.ts";

/** epub/BookProcessor.java 接口（IDENTITY 实现见 IDENTITY_BOOKPROCESSOR）。 */
export interface BookProcessor {
  processBook(book: EpubBook): EpubBook;
}

const IDENTITY_BOOKPROCESSOR: BookProcessor = {
  processBook: (book: EpubBook): EpubBook => book,
};

/** 值上下文引用 Resource（上游 LazyResource extends Resource；避免类型分析把它误判为纯类型导入）。 */
export function isResourceInstance(value: Object | null): boolean {
  return value instanceof Resource;
}

/** domain/LazyResourceProvider.java 接口（TS 侧返回解压后字节）。 */
export interface LazyResourceProvider {
  getResourceBytes(href: string): number[];
}

/** domain/ResourceInputStream.java：FilterInputStream 的最小等价（只承担 close 委托）。 */
export class ResourceInputStream implements ByteStream {
  private inner: ByteStream;
  constructor(inner: ByteStream) {
    this.inner = inner;
  }
  readAll(): number[] {
    return this.inner.readAll();
  }
  close(): void {
    // FilterInputStream.close()：委托底层流；ByteStream 无 close 语义。
  }
}

/** domain/EpubResourceProvider.java 1:1（getResourceStream(href) → 读该条目全部字节）。 */
export class EpubResourceProvider implements LazyResourceProvider {
  private zipFileWrapper: ZipFileWrapper;
  constructor(zipFileWrapper: ZipFileWrapper) {
    this.zipFileWrapper = zipFileWrapper;
  }
  getResourceBytes(href: string): number[] {
    const zipEntry = this.zipFileWrapper.getEntry(href);
    if (zipEntry === null) {
      throw new Error("Cannot find entry " + href + " in epub file");
    }
    return new ResourceInputStream(this.zipFileWrapper.getInputStream(zipEntry)).readAll();
  }
}

/** domain/LazyResource.java 1:1（getData 按需从 provider 读；close 释放缓存）。 */
export class LazyResource extends Resource {
  private resourceProvider: LazyResourceProvider;
  private cachedSize: number;
  constructor(resourceProvider: LazyResourceProvider, size: number, href: string) {
    super(null, null, href, MediaTypes.determineMediaType(href));
    this.resourceProvider = resourceProvider;
    this.cachedSize = size;
  }
  getData(): string | null {
    if (this.data === null) {
      const bytes: number[] = this.resourceProvider.getResourceBytes(this.originalHref as string);
      this.data = bytesToText(bytes);
    }
    return this.data;
  }
  getSize(): number {
    if (this.data !== null) {
      return this.data.length;
    }
    return this.cachedSize;
  }
  isInitialized(): boolean {
    return this.data !== null;
  }
  close(): void {
    if (this.resourceProvider !== null) {
      this.data = null;
    }
  }
}

/** util/CollectionUtil.java 被消费面（isEmpty）。 */
export class CollectionUtil {
  static isEmpty(list: Object[] | null): boolean {
    return list === null || list.length === 0;
  }
}

/** epub/ResourcesLoader.java 读面 1:1（ZipFileWrapper 路径 + ZipInputStream 路径）。 */
export class ResourcesLoader {
  static loadResources(zipFileWrapper: ZipFileWrapper, defaultHtmlEncoding: string, lazyLoadedTypes: MediaType[] | null = []): Resources {
    const resourceProvider: LazyResourceProvider = new EpubResourceProvider(zipFileWrapper);
    const result: Resources = new Resources();
    const entries: Object[] | null = zipFileWrapper.entries() as Object[] | null;
    if (entries !== null) {
      for (const o of entries) {
        const zipEntry: ZipEntryWrapper = new ZipEntryWrapper(o, true);
        if (zipEntry.isDirectory()) {
          continue;
        }
        const href: string = zipEntry.getName() as string;
        let resource: Resource;
        if (ResourcesLoader.shouldLoadLazy(href, lazyLoadedTypes)) {
          resource = new LazyResource(resourceProvider, zipEntry.getSize(), href);
        } else {
          const stream: ByteStream = zipFileWrapper.getInputStream(zipEntry);
          resource = ResourceUtil.createResource(href, stream.readAll());
        }
        if (resource.getMediaType() === MediaTypes.XHTML) {
          resource.setInputEncoding(defaultHtmlEncoding);
        }
        result.add(resource);
      }
    }
    return result;
  }

  private static shouldLoadLazy(href: string, lazilyLoadedMediaTypes: MediaType[] | null): boolean {
    if (CollectionUtil.isEmpty(lazilyLoadedMediaTypes)) {
      return false;
    }
    const mediaType: MediaType | null = MediaTypes.determineMediaType(href);
    if (mediaType === null) {
      return false;
    }
    for (const t of lazilyLoadedMediaTypes as MediaType[]) {
      if (t.getName() === mediaType.getName()) {
        return true;
      }
    }
    return false;
  }

  static loadResourcesStream(zipInputStream: ZipInputStreamLike, defaultHtmlEncoding: string): Resources {
    const result: Resources = new Resources();
    let zipEntry: StreamZipEntry | null = null;
    do {
      zipEntry = ResourcesLoader.getNextZipEntry(zipInputStream);
      if (zipEntry === null || zipEntry.isDirectory()) {
        continue;
      }
      const resource: Resource = ResourceUtil.createResourceFromStream(zipEntry.getName(), zipInputStream);
      if (resource.getMediaType() === MediaTypes.XHTML) {
        resource.setInputEncoding(defaultHtmlEncoding);
      }
      result.add(resource);
    } while (zipEntry !== null);
    return result;
  }

  private static getNextZipEntry(zipInputStream: ZipInputStreamLike): StreamZipEntry | null {
    return zipInputStream.getNextEntry();
  }
}

/** epub/EpubReader.java 1:1（读包编排；InputStream 直传重载映射见 README 转写面）。 */
export class EpubReader {
  private bookProcessor: BookProcessor | null = IDENTITY_BOOKPROCESSOR;

  /** 对应 readEpub(Resources) / readEpub(Resources, EpubBook) 两个重载。 */
  readEpub(resources: Resources, result?: EpubBook | null): EpubBook {
    let book: EpubBook = result === undefined || result === null ? new EpubBook() : result;
    this.handleMimeType(book, resources);
    const packageResourceHref: string = this.getPackageResourceHref(resources);
    const packageResource: Resource | null = this.processPackageResource(packageResourceHref, book, resources);
    book.setOpfResource(packageResource);
    const ncxResource: Resource | null = this.processNcxResource(packageResource, book);
    book.setNcxResource(ncxResource);
    book = this.postProcessBook(book);
    return book;
  }

  /** 对应 readEpubLazy(ZipFile, encoding[, types]) / readEpubLazy(AndroidZipFile, encoding[, types])。 */
  readEpubLazy(zipFile: AndroidZipFile | JdkZipFileLike, encoding: string, lazyLoadedTypes?: MediaType[]): EpubBook {
    const types: MediaType[] = lazyLoadedTypes === undefined ? MediaTypes.mediaTypes.slice() : lazyLoadedTypes;
    const resources: Resources = ResourcesLoader.loadResources(new ZipFileWrapper(zipFile), encoding, types);
    return this.readEpub(resources);
  }

  /** 对应 readEpub(ZipFile in, String encoding)。 */
  readEpubZipFile(jdkZipFile: JdkZipFileLike, encoding: string): EpubBook {
    const resources: Resources = ResourcesLoader.loadResources(new ZipFileWrapper(jdkZipFile), encoding);
    return this.readEpub(resources);
  }

  /** 对应 readEpub(ZipInputStream in, String encoding)。 */
  readEpubZipStream(zipStream: ZipInputStreamLike, encoding: string): EpubBook {
    return this.readEpub(ResourcesLoader.loadResourcesStream(zipStream, encoding));
  }

  private postProcessBook(book: EpubBook): EpubBook {
    if (this.bookProcessor !== null) {
      return this.bookProcessor.processBook(book);
    }
    return book;
  }

  private processNcxResource(packageResource: Resource | null, book: EpubBook): Resource | null {
    // 上游: Log.d(TAG, "OPF:getHref()" + packageResource.getHref());
    (packageResource as Resource).getHref();
    if (book.isEpub3()) {
      return NCXDocumentV3.read(book, this as EpubReaderRef);
    }
    return NCXDocumentV2.read(book, this as EpubReaderRef);
  }

  private processPackageResource(packageResourceHref: string, book: EpubBook, resources: Resources): Resource | null {
    const packageResource: Resource | null = resources.remove(packageResourceHref);
    try {
      PackageDocumentReader.read(packageResource as Resource, this as EpubReaderRef, book, resources);
    } catch (e) {
      // 上游 catch Exception 后 Log.e，仍返回 packageResource。
    }
    return packageResource;
  }

  private getPackageResourceHref(resources: Resources): string {
    const defaultResult: string = "OEBPS/content.opf";
    let result: string = defaultResult;
    const containerResource: Resource | null = resources.remove("META-INF/container.xml");
    if (containerResource === null) {
      return result;
    }
    try {
      const document: DomDocument | null = ResourceUtil.getAsDocument(containerResource);
      const root: DomElement = (document as DomDocument).getDocumentElement() as DomElement;
      const rootfilesElement: DomElement = root.getElementsByTagName("rootfiles").nodeAt(0) as DomElement;
      const rootFileElement: DomElement = rootfilesElement.getElementsByTagName("rootfile").nodeAt(0) as DomElement;
      result = rootFileElement.getAttribute("full-path");
    } catch (e) {
      // 上游 catch Exception 后 Log.e。
    }
    if (isBlank(result)) {
      result = defaultResult;
    }
    return result;
  }

  private handleMimeType(result: EpubBook, resources: Resources): void {
    resources.remove("mimetype");
    // 上游注释：//result.setResources(resources);
  }
}
