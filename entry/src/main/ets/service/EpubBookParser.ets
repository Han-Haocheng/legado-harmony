import { fileIo } from '@kit.CoreFileKit';
import { xml } from '@kit.ArkTS';
import { zlib } from '@kit.BasicServicesKit';
import { Book } from '../model/Book';
import { BookChapter } from '../model/BookChapter';
import { BookParser } from './BookParser';
import { prettyPrintBlockNewlines, decodeEntities } from './epub/BlockNewline';
import { plainText } from './epub/LocalBookSemanticHtml';
import { EpubImagePath } from './EpubImagePath';
import { Logger } from '../common/Logger';

const FILE_PREFIX: string = 'file://';
/** 嗅探 xhtml 标题时最多读取的字节数 */
const TITLE_SNIFF_BYTES: number = 4096;
const CONTAINER_XML: string = 'META-INF/container.xml';

/** OPF manifest 条目 */
class ManifestItem {
  id: string = '';
  href: string = '';
  mediaType: string = '';
}

/** 目录项（NCX 或 EPUB3 nav） */
class NavPoint {
  title: string = '';
  href: string = '';
}

/** OPF 解析结果 */
class OpfDocument {
  manifest: Map<string, ManifestItem> = new Map<string, ManifestItem>();
  spine: string[] = [];
  tocId: string = '';
  ncxHref: string = '';
  navHref: string = '';
  author: string = '';
  /** <meta name="cover" content="..."> 指向的 manifest id */
  coverId: string = '';
  /** manifest 里 properties 含 cover-image 的条目 href */
  coverHref: string = '';
}

/**
 * 收集 XML 标签属性。EXPAT 风格回调：START_TAG → 属性 → END_TAG。
 * 同名自闭合标签连续出现时不依赖 END_TAG，用 attrs 非空兜底。
 */
class XmlSink {
  tagName: string = '';
  attrs: Map<string, string> = new Map<string, string>();
  onTag: (name: string, attrs: Map<string, string>) => void =
    (name: string, attrs: Map<string, string>): void => {};
  onText: (text: string) => void = (text: string): void => {};

  start(name: string): void {
    if (this.tagName !== name || this.attrs.size > 0) {
      this.flush();
    }
    this.tagName = name;
  }

  put(tagName: string, key: string, value: string): void {
    if (this.tagName !== tagName) {
      this.flush();
      this.tagName = tagName;
    }
    this.attrs.set(key, value);
  }

  end(name: string): void {
    if (this.tagName === name) {
      this.flush();
    }
  }

  flush(): void {
    const name: string = this.tagName;
    if (name.length > 0) {
      this.onTag(name, this.attrs);
    }
    this.tagName = '';
    this.attrs = new Map<string, string>();
  }
}

/**
 * 本地 EPUB 解析：zip 解压到 cacheDir，读 container.xml → OPF → spine。
 * chapter.url 存 zip 内相对路径。
 * 缓存目录由 ImportService 构造时通过 setCacheRoot 注入，保持 AppServices 无参构造契约。
 */
export class EpubBookParser implements BookParser {
  private static cacheRoot: string = '';

  /** 注入应用缓存目录（AppServices 无参 new，故用静态注入） */
  static setCacheRoot(dir: string): void {
    EpubBookParser.cacheRoot = dir;
  }

  async parseChapters(book: Book): Promise<BookChapter[]> {
    const dir: string = await this.ensureExtracted(book);
    const opfRel: string = EpubBookParser.readRootfile(dir + '/' + CONTAINER_XML);
    if (opfRel.length === 0) {
      throw new Error('EPUB 缺少 OPF 声明: ' + book.name);
    }
    const opf: OpfDocument = EpubBookParser.parseOpf(dir + '/' + opfRel);
    const opfDir: string = EpubBookParser.dirName(opfRel);

    // 标题映射：zip 内绝对路径 → 章节标题
    const navTitles: Map<string, string> = new Map<string, string>();
    let tocRel: string = '';
    if (opf.tocId.length > 0) {
      const tocItem = opf.manifest.get(opf.tocId);
      if (tocItem !== undefined) {
        tocRel = tocItem.href;
      }
    }
    if (tocRel.length === 0) {
      tocRel = opf.ncxHref;
    }
    if (tocRel.length > 0) {
      const ncxZipPath: string = EpubBookParser.resolvePath(opfDir, tocRel);
      const ncxDir: string = EpubBookParser.dirName(ncxZipPath);
      const points: NavPoint[] = EpubBookParser.parseNcx(dir + '/' + ncxZipPath);
      for (let i = 0; i < points.length; i++) {
        const key: string = EpubBookParser.resolvePath(ncxDir, points[i].href);
        const title: string = points[i].title.trim();
        if (title.length > 0 && !navTitles.has(key)) {
          navTitles.set(key, title);
        }
      }
    }
    if (navTitles.size === 0 && opf.navHref.length > 0) {
      const navZipPath: string = EpubBookParser.resolvePath(opfDir, opf.navHref);
      const navDir: string = EpubBookParser.dirName(navZipPath);
      const points: NavPoint[] = EpubBookParser.parseNavDoc(dir + '/' + navZipPath);
      for (let i = 0; i < points.length; i++) {
        const key: string = EpubBookParser.resolvePath(navDir, points[i].href);
        const title: string = points[i].title.trim();
        if (title.length > 0 && !navTitles.has(key)) {
          navTitles.set(key, title);
        }
      }
    }

    const chapters: BookChapter[] = [];
    for (let i = 0; i < opf.spine.length; i++) {
      const item = opf.manifest.get(opf.spine[i]);
      if (item === undefined) {
        continue;
      }
      if (item.mediaType.length > 0 && item.mediaType.indexOf('html') < 0) {
        continue;
      }
      const zipPath: string = EpubBookParser.resolvePath(opfDir, item.href);
      let title: string = '';
      const mapped = navTitles.get(zipPath);
      if (mapped !== undefined) {
        title = mapped;
      }
      if (title.length === 0) {
        title = EpubBookParser.sniffTitle(dir + '/' + zipPath);
      }
      if (title.length === 0) {
        title = '第' + (chapters.length + 1).toString() + '章';
      }
      const chapter = new BookChapter();
      chapter.bookUrl = book.bookUrl;
      chapter.index = chapters.length;
      chapter.title = title;
      chapter.url = zipPath;
      chapter.endPos = 0;
      chapters.push(chapter);
    }
    return chapters;
  }

  async loadChapterContent(book: Book, chapter: BookChapter): Promise<string> {
    const dir: string = await this.ensureExtracted(book);
    const path: string = dir + '/' + chapter.url;
    let raw: string = '';
    try {
      raw = fileIo.readTextSync(path, { encoding: 'utf-8' });
    } catch (err) {
      Logger.error('读取 EPUB 章节失败: ' + chapter.url);
      return '';
    }
    // 上游正文链：raw xhtml → jsoup prettyPrint 等价物（块级换行）→ plainText（格式化 + HTML4 实体解码）
    const pretty: string = prettyPrintBlockNewlines(raw);
    return plainText(pretty, true);
  }

  /** 读取 OPF 里的作者（dc:creator），失败返回空串 */
  async readAuthor(book: Book): Promise<string> {
    try {
      const dir: string = await this.ensureExtracted(book);
      const opfRel: string = EpubBookParser.readRootfile(dir + '/' + CONTAINER_XML);
      if (opfRel.length === 0) {
        return '';
      }
      return EpubBookParser.parseOpf(dir + '/' + opfRel).author;
    } catch (err) {
      return '';
    }
  }

  /** 解压到缓存目录（已解压则直接复用） */
  /**
   * 提取封面到缓存目录，返回沙箱内封面路径；没有封面返回空串。
   * 支持 EPUB2 的 <meta name="cover"> 与 EPUB3 的 properties="cover-image"。
   */
  async readCover(book: Book): Promise<string> {
    try {
      const dir: string = await this.ensureExtracted(book);
      const opfRel: string = EpubBookParser.readRootfile(dir + '/' + CONTAINER_XML);
      if (opfRel.length === 0) {
        return '';
      }
      const opf: OpfDocument = EpubBookParser.parseOpf(dir + '/' + opfRel);
      if (opf.coverHref.length === 0) {
        return '';
      }
      const opfDir: string = EpubBookParser.dirName(opfRel);
      const src: string = dir + '/' + EpubBookParser.resolvePath(opfDir, opf.coverHref);
      if (!fileIo.accessSync(src)) {
        return '';
      }
      const coverDir: string = EpubBookParser.cacheRoot + '/covers';
      if (!fileIo.accessSync(coverDir)) {
        fileIo.mkdirSync(coverDir, true);
      }
      const ext: string = EpubBookParser.extensionOf(opf.coverHref);
      const dest: string = coverDir + '/' + EpubBookParser.hashOf(book.bookUrl) + ext;
      fileIo.copyFileSync(src, dest);
      return dest;
    } catch (err) {
      Logger.warn('readCover failed: ' + (err as Error).message);
      return '';
    }
  }

  private static extensionOf(path: string): string {
    const dot: number = path.lastIndexOf('.');
    if (dot < 0 || dot === path.length - 1) {
      return '.jpg';
    }
    const ext: string = path.substring(dot);
    return ext.length <= 5 ? ext : '.jpg';
  }

  /**
   * 把 <img src> 解析成 **EPUB 包内路径**（相对 zip 根，已相对当前章节 xhtml 解析）。
   *
   * 只做字符串解析 + 存在性检查（fileIo.accessSync），不解码、不读字节：正文管线是同步的，
   * BookContentAdapter 要在管线末尾同步决定「保留成图片块」还是「剥成 [图片]」，不能 await。
   * 书尚未解压 / 不是本地 EPUB 时返回空串，等价于「取不到」。
   *
   * 纯路径运算在 EpubImagePath（平台无关），离线验证与生产走同一份实现。
   */
  resolveImagePath(book: Book, chapter: BookChapter, src: string): string {
    const dir: string = EpubBookParser.extractedDirOf(book);
    if (dir.length === 0) {
      return '';
    }
    const path: string = EpubImagePath.resolveImage(chapter.url, src);
    if (path.length === 0) {
      return '';
    }
    return fileIo.accessSync(dir + '/' + path) ? path : '';
  }

  /**
   * 按包内路径读图片字节（从解压后的 zip 目录用 fileIo 读；zip 未解压时先解压）。
   *
   * 返回 ArrayBuffer 而不是 PixelMap：解码属于渲染层（ImageKit），解析器只负责取字节。
   * 文件不存在 / 读取失败返回 null，调用方降级成「[图片]」占位。
   */
  async readImageBytes(book: Book, imagePath: string): Promise<ArrayBuffer | null> {
    if (imagePath.length === 0) {
      return null;
    }
    try {
      const dir: string = await this.ensureExtracted(book);
      const path: string = dir + '/' + imagePath;
      if (!fileIo.accessSync(path)) {
        Logger.warn('EPUB 图片不存在: ' + imagePath);
        return null;
      }
      const size: number = fileIo.statSync(path).size;
      if (size <= 0) {
        return null;
      }
      const raw: ArrayBuffer = new ArrayBuffer(size);
      const file = fileIo.openSync(path, fileIo.OpenMode.READ_ONLY);
      let readLen: number = 0;
      try {
        readLen = fileIo.readSync(file.fd, raw, { offset: 0, length: size });
      } finally {
        fileIo.closeSync(file);
      }
      return readLen === size ? raw : raw.slice(0, readLen);
    } catch (err) {
      Logger.warn('读取 EPUB 图片失败: ' + imagePath + ' ' + (err as Error).message);
      return null;
    }
  }

  /** 已解压目录（ensureExtracted 的同步读法）：未注入缓存目录 / 尚未解压时返回空串。 */
  private static extractedDirOf(book: Book): string {
    const root: string = EpubBookParser.cacheRoot;
    if (root.length === 0) {
      return '';
    }
    const dir: string = root + '/epub/' + EpubBookParser.hashOf(book.bookUrl);
    return fileIo.accessSync(dir + '/' + CONTAINER_XML) ? dir : '';
  }

  private async ensureExtracted(book: Book): Promise<string> {
    const root: string = EpubBookParser.cacheRoot;
    if (root.length === 0) {
      throw new Error('EpubBookParser 未注入缓存目录');
    }
    const baseDir: string = root + '/epub';
    const dir: string = baseDir + '/' + EpubBookParser.hashOf(book.bookUrl);
    if (fileIo.accessSync(dir + '/' + CONTAINER_XML)) {
      return dir;
    }
    const epubPath: string = EpubBookParser.pathOf(book.bookUrl);
    if (!fileIo.accessSync(epubPath)) {
      throw new Error('EPUB 文件不存在: ' + epubPath);
    }
    if (!fileIo.accessSync(baseDir)) {
      fileIo.mkdirSync(baseDir, true);
    }
    if (!fileIo.accessSync(dir)) {
      fileIo.mkdirSync(dir, true);
    }
    // zlib.decompressFile 要求入参后缀为 .zip，先把 epub 复制成临时 zip
    const zipPath: string = dir + '.zip';
    try {
      fileIo.copyFileSync(epubPath, zipPath);
      await zlib.decompressFile(zipPath, dir);
    } finally {
      if (fileIo.accessSync(zipPath)) {
        try {
          fileIo.unlinkSync(zipPath);
        } catch (err) {
          Logger.warn('临时 zip 清理失败: ' + zipPath);
        }
      }
    }
    if (!fileIo.accessSync(dir + '/' + CONTAINER_XML)) {
      throw new Error('EPUB 解压失败或格式不正确: ' + book.name);
    }
    return dir;
  }

  private static readRootfile(containerPath: string): string {
    let fullPath: string = '';
    const sink = new XmlSink();
    sink.onTag = (name: string, attrs: Map<string, string>): void => {
      if (name === 'rootfile' && fullPath.length === 0) {
        const path = attrs.get('full-path');
        if (path !== undefined) {
          fullPath = EpubBookParser.decodeHref(path);
        }
      }
    };
    EpubBookParser.walkXml(containerPath, sink);
    return fullPath;
  }

  private static parseOpf(opfPath: string): OpfDocument {
    const opf = new OpfDocument();
    let author: string = '';
    const sink = new XmlSink();
    sink.onTag = (name: string, attrs: Map<string, string>): void => {
      if (name === 'item') {
        const id = attrs.get('id');
        const href = attrs.get('href');
        if (id !== undefined && href !== undefined) {
          const item = new ManifestItem();
          item.id = id;
          item.href = EpubBookParser.decodeHref(href);
          const mediaType = attrs.get('media-type');
          item.mediaType = mediaType !== undefined ? mediaType : '';
          opf.manifest.set(id, item);
          if (item.mediaType === 'application/x-dtbncx+xml' && opf.ncxHref.length === 0) {
            opf.ncxHref = item.href;
          }
          const properties = attrs.get('properties');
          if (properties !== undefined && properties.indexOf('nav') >= 0 && opf.navHref.length === 0) {
            opf.navHref = item.href;
          }
          if (properties !== undefined && properties.indexOf('cover-image') >= 0 && opf.coverHref.length === 0) {
            opf.coverHref = item.href;
          }
        }
      } else if (name === 'meta') {
        const metaName = attrs.get('name');
        const content = attrs.get('content');
        if (metaName === 'cover' && content !== undefined) {
          opf.coverId = content;
        }
      } else if (name === 'spine') {
        const toc = attrs.get('toc');
        if (toc !== undefined) {
          opf.tocId = toc;
        }
      } else if (name === 'itemref') {
        const idref = attrs.get('idref');
        if (idref !== undefined) {
          opf.spine.push(idref);
        }
      }
    };
    sink.onText = (text: string): void => {
      if (sink.tagName === 'creator') {
        author += text;
      }
    };
    EpubBookParser.walkXml(opfPath, sink);
    opf.author = author.trim();
    // meta 指向的 id 优先于 properties 标记
    if (opf.coverId.length > 0) {
      const coverItem = opf.manifest.get(opf.coverId);
      if (coverItem !== undefined) {
        opf.coverHref = coverItem.href;
      }
    }
    return opf;
  }

  private static parseNcx(ncxPath: string): NavPoint[] {
    const points: NavPoint[] = [];
    let title: string = '';
    const sink = new XmlSink();
    sink.onTag = (name: string, attrs: Map<string, string>): void => {
      if (name === 'navLabel') {
        title = '';
      } else if (name === 'content') {
        const src = attrs.get('src');
        if (src !== undefined && title.trim().length > 0) {
          const point = new NavPoint();
          point.title = title.trim();
          point.href = EpubBookParser.decodeHref(src);
          points.push(point);
        }
        title = '';
      }
    };
    sink.onText = (text: string): void => {
      if (sink.tagName === 'text') {
        title += text;
      }
    };
    EpubBookParser.walkXml(ncxPath, sink);
    return points;
  }

  /** EPUB3 nav 文档（<nav epub:type="toc"> 内的 <a>） */
  private static parseNavDoc(navPath: string): NavPoint[] {
    const points: NavPoint[] = [];
    let title: string = '';
    const sink = new XmlSink();
    sink.onTag = (name: string, attrs: Map<string, string>): void => {
      if (name === 'a') {
        const href = attrs.get('href');
        if (href !== undefined && title.trim().length > 0) {
          const point = new NavPoint();
          point.title = title.trim();
          point.href = EpubBookParser.decodeHref(href);
          points.push(point);
        }
        title = '';
      }
    };
    sink.onText = (text: string): void => {
      if (sink.tagName === 'a') {
        title += text;
      }
    };
    EpubBookParser.walkXml(navPath, sink);
    return points;
  }

  /** 基于 XmlPullParser 的流式解析，失败不抛（返回已收集结果） */
  private static walkXml(path: string, sink: XmlSink): void {
    let buffer: ArrayBuffer = new ArrayBuffer(0);
    try {
      const size: number = fileIo.statSync(path).size;
      if (size <= 0) {
        return;
      }
      const raw: ArrayBuffer = new ArrayBuffer(size);
      const file = fileIo.openSync(path, fileIo.OpenMode.READ_ONLY);
      let readLen: number = 0;
      try {
        readLen = fileIo.readSync(file.fd, raw, { offset: 0, length: size });
      } finally {
        fileIo.closeSync(file);
      }
      buffer = readLen === size ? raw : raw.slice(0, readLen);
    } catch (err) {
      Logger.error('读取 XML 失败: ' + path);
      return;
    }
    if (buffer.byteLength === 0) {
      return;
    }
    const parser = new xml.XmlPullParser(buffer, 'UTF-8');
    const options: xml.ParseOptions = {
      supportDoctype: true,
      ignoreNameSpace: true,
      tokenValueCallbackFunction: (eventType: xml.EventType, value: xml.ParseInfo): boolean => {
        const name: string = EpubBookParser.localName(value.getName());
        if (eventType === xml.EventType.START_TAG) {
          sink.start(name);
        } else if (eventType === xml.EventType.END_TAG) {
          sink.end(name);
        } else if (eventType === xml.EventType.TEXT) {
          sink.onText(value.getText());
        }
        return true;
      },
      attributeWithTagCallbackFunction: (tagName: string, key: string, value: string): boolean => {
        sink.put(EpubBookParser.localName(tagName), key, value);
        return true;
      }
    };
    try {
      parser.parseXml(options);
    } catch (err) {
      Logger.warn('XML 解析异常: ' + path);
    }
    sink.flush();
  }

  /** 去掉命名空间前缀：dc:creator → creator */
  private static localName(name: string): string {
    const index: number = name.indexOf(':');
    return index >= 0 ? name.substring(index + 1) : name;
  }

  /** 读取 xhtml 前 4KB 嗅探章节标题 */
  private static sniffTitle(path: string): string {
    let raw: string = '';
    try {
      const size: number = fileIo.statSync(path).size;
      const length: number = size > TITLE_SNIFF_BYTES ? TITLE_SNIFF_BYTES : size;
      if (length <= 0) {
        return '';
      }
      raw = fileIo.readTextSync(path, { offset: 0, length: length });
    } catch (err) {
      return '';
    }
    let match = raw.match(/<title[^>]*>([\s\S]*?)<\/title>/i);
    if (match === null) {
      match = raw.match(/<h[1-4][^>]*>([\s\S]*?)<\/h[1-4]>/i);
    }
    if (match === null || match.length < 2) {
      return '';
    }
    let title: string = match[1].replace(/<[^>]+>/g, '');
    title = decodeEntities(title);
    title = title.replace(/[ \t\r\n\u00a0\u3000]+/g, ' ').trim();
    if (title.length > 50) {
      title = title.substring(0, 50);
    }
    return title;
  }

  private static decodeHref(href: string): string {
    let value: string = href.trim();
    const hash: number = value.indexOf('#');
    if (hash >= 0) {
      value = value.substring(0, hash);
    }
    const query: number = value.indexOf('?');
    if (query >= 0) {
      value = value.substring(0, query);
    }
    try {
      return decodeURIComponent(value);
    } catch (err) {
      return value;
    }
  }

  private static dirName(path: string): string {
    const index: number = path.lastIndexOf('/');
    return index > 0 ? path.substring(0, index) : '';
  }

  private static normalizePath(path: string): string {
    const parts: string[] = path.split('/');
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

  private static resolvePath(baseDir: string, href: string): string {
    if (href.length > 0 && href.charAt(0) === '/') {
      return EpubBookParser.normalizePath(href);
    }
    if (baseDir.length === 0) {
      return EpubBookParser.normalizePath(href);
    }
    return EpubBookParser.normalizePath(baseDir + '/' + href);
  }

  private static pathOf(bookUrl: string): string {
    if (bookUrl.indexOf(FILE_PREFIX) === 0) {
      return bookUrl.substring(FILE_PREFIX.length);
    }
    return bookUrl;
  }

  private static hashOf(source: string): string {
    let hash: number = 5381;
    for (let i = 0; i < source.length; i++) {
      hash = (hash * 33 + source.charCodeAt(i)) | 0;
    }
    hash = (hash ^ source.length) | 0;
    return (hash >>> 0).toString(16);
  }
}
