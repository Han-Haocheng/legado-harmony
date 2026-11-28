import { fileIo } from '@kit.CoreFileKit';
import { xml } from '@kit.ArkTS';
import { zlib } from '@kit.BasicServicesKit';
import { Book } from '../data/entities/Book';
import { BookChapter } from '../data/entities/BookChapter';
import { BookParser } from './BookParser';
import { prettyPrintBlockNewlines } from '../lib/jsoup/BlockNewline';
import { plainText } from '../model/localBook/LocalBookSemanticHtml';
import { EpubImagePath } from './EpubImagePath';
import { EpubBookAssembler, EpubBookSource, EpubXmlEvent, EpubXmlEventCollector, OpfInfo } from './epub/EpubBookAssembler';
import { EpubBook, Resource } from '../lib/epublib/Epublib';
import { cutChapterBodyText } from './epub/EpubFragmentText';
import { EpubFile } from '../model/localBook/EpubFile';
import { Strings } from '../lib/jsoup/Utils';
import { Logger } from '../utils/AppLog';

const FILE_PREFIX: string = 'file://';
const CONTAINER_XML: string = 'META-INF/container.xml';
/** 目录容器章节（卷标题页）的 url 前缀，与 model/localBook/EpubFile.ets 的 parseMenu 一致 */
const EPUB_TOC_PREFIX: string = 'epub-toc://';

/** 整文件读成 ArrayBuffer；失败或空文件返回空 buffer，不抛（XML/资源读取共用） */
function readFileBuffer(path: string): ArrayBuffer {
  try {
    const size: number = fileIo.statSync(path).size;
    if (size <= 0) {
      return new ArrayBuffer(0);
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
    Logger.error('读取文件失败: ' + path);
    return new ArrayBuffer(0);
  }
}

/** OPF manifest 条目 */
class ManifestItem {
  id: string = '';
  href: string = '';
  mediaType: string = '';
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

/** 解压目录上的 EpubBookSource：所有路径都是 zip 内路径（相对解压根） */
class DirEpubSource implements EpubBookSource {
  private readonly dir: string;

  constructor(dir: string) {
    this.dir = dir;
  }

  exists(zipPath: string): boolean {
    return fileIo.accessSync(this.dir + '/' + zipPath);
  }

  readBytes(zipPath: string): Uint8Array | null {
    const buffer: ArrayBuffer = readFileBuffer(this.dir + '/' + zipPath);
    if (buffer.byteLength === 0) {
      return null;
    }
    return new Uint8Array(buffer);
  }
}

/**
 * 本地 EPUB 解析：zip 解压到 cacheDir，container.xml → OPF → 目录树 → 章节列表。
 * chapter.url 是 zip 内路径（manifest href 相对 OPF 解析后的结果，与上游 epublib 的 Resource.href 同口径），
 * 同一资源多章时带 '#fragment'。目录算法见 model/localBook/EpubFile.ets（上游 EpubFile.kt 294-427 的逐行转写），
 * fragment 截取见 service/epub/EpubFragmentText.ets。
 * 缓存目录由 ImportService 构造时通过 setCacheRoot 注入，保持 AppModule 无参构造契约。
 */
export class EpubBookParser implements BookParser {
  private static cacheRoot: string = '';

  /** 注入应用缓存目录（AppModule 无参 new，故用静态注入） */
  static setCacheRoot(dir: string): void {
    EpubBookParser.cacheRoot = dir;
  }

  /**
   * 上游 EpubFile.upBookInfo()(:266-292) 的同步子集，供导入规划阶段（LocalBook.epubUpBookInfo）调用。
   * 覆盖两条可同步判定的语义：
   *   1) epubBook == null → book.intro = "书籍导入异常"：规划阶段没有打开 epubBook，等价判据退化为
   *      「没有已解压缓存且源文件不可读」；
   *   2) metadata.firstTitle 为空 → name = originName.replace(".epub", "")。
   * 未覆盖：作者 / 简介 / 封面都要打开 EPUB（异步 readBytes 或封面落盘），由 ImportService.enrichEpubInfo
   * 在导入事务之后补（作者、封面）；description → intro 目前仍缺。
   */
  static upBookInfo(book: Book): void {
    if (EpubBookParser.extractedDirOf(book).length === 0) {
      const epubPath: string = EpubBookParser.pathOf(book.bookUrl);
      if (!fileIo.accessSync(epubPath)) {
        book.intro = '书籍导入异常';
        Logger.warn('EPUB 源文件不可读: ' + epubPath);
        return;
      }
    }
    if (book.name.length === 0) {
      book.name = book.originName.replace('.epub', '');
    }
  }

  async parseChapters(book: Book): Promise<BookChapter[]> {
    // 上游 EpubFile.getChapterList 里 getEFile(book) 打不开 epubBook 时 eFile=null、走 upBookInfo() 的
    // 「书籍导入异常」分支。鸿蒙端等价物：解压 / OPF / 装配任一环失败都收敛到同一条错误路径，
    // 不再把异常抛给调用方（抛出去导入后就停在 0 章且 intro 为空 = 设备缺陷 #2）。
    try {
      const dir: string = await this.ensureExtracted(book);
      const opf: OpfInfo = EpubBookParser.loadOpf(dir, book.name);
      const epubBook: EpubBook = EpubBookParser.buildBook(dir, opf, true);
      // 上游 EpubFile.getChapterList()：TOC 树优先，空/null 才回退 spine。
      // 卷（isVolume/tocLevel）、卷首、fragment、nextUrl 链全在移植版里，这里只负责把 EpubBook 装配出来。
      return new EpubFile(book, epubBook).getChapterList();
    } catch (err) {
      Logger.error('EPUB 目录解析失败: ' + book.name + ' ' + (err as Error).message);
      book.intro = '书籍导入异常';
      return [];
    }
  }

  async loadChapterContent(book: Book, chapter: BookChapter): Promise<string> {
    const dir: string = await this.ensureExtracted(book);
    const href: string = Strings.substringBeforeLast(chapter.url, '#');
    if (href.length === 0 || href.indexOf(EPUB_TOC_PREFIX) === 0) {
      // 目录容器（卷标题页）没有正文资源，上游 getContent 同样返回 null
      return '';
    }
    let raw: string = '';
    try {
      const opf: OpfInfo = EpubBookParser.loadOpf(dir, book.name);
      raw = EpubBookParser.readChapterHtml(dir, opf, chapter);
    } catch (err) {
      Logger.error('读取 EPUB 章节失败: ' + chapter.url + ' ' + (err as Error).message);
      return '';
    }
    // 上游正文链：raw xhtml → jsoup prettyPrint 等价物（块级换行）→ plainText（格式化 + HTML4 实体解码）
    const pretty: string = prettyPrintBlockNewlines(raw);
    return plainText(pretty, true);
  }

  /** container.xml + OPF → OpfInfo（目录算法与正文共用同一份 manifest/spine/guide） */
  private static loadOpf(dir: string, bookName: string): OpfInfo {
    const opfRel: string = EpubBookParser.readRootfile(dir + '/' + CONTAINER_XML);
    if (opfRel.length === 0) {
      throw new Error('EPUB 缺少 OPF 声明: ' + bookName);
    }
    const events: EpubXmlEvent[] = EpubBookParser.tokenizeXml(dir + '/' + opfRel);
    return EpubBookAssembler.readOpf(events, opfRel);
  }

  /**
   * 装配 EpubBook。
   * withTextData=true 时读取 htm 类资源正文（目录算法要嗅探 <title>）；false 时只建 href 骨架，
   * 供 loadChapterContent 按 href 取文件，避免每读一章都把整本 htm 读一遍。
   */
  private static buildBook(dir: string, opf: OpfInfo, withTextData: boolean): EpubBook {
    const tocPath: string = EpubBookAssembler.findTocPath(opf);
    let tocEvents: EpubXmlEvent[] = [];
    if (tocPath.length > 0 && fileIo.accessSync(dir + '/' + tocPath)) {
      tocEvents = EpubBookParser.tokenizeXml(dir + '/' + tocPath);
    }
    return EpubBookAssembler.build(opf, tocPath, tocEvents, new DirEpubSource(dir), withTextData);
  }

  /**
   * 对应上游 EpubFile.getContent() 的资源选择循环：从 contents（封面 + spine + TOC 去重 + guide）里找到
   * 本章第一个资源，按 startFragmentId/endFragmentId 截取；本章跨资源时把后续资源接上，直到下一章的
   * 第一个资源（nextUrl）为止——endFragmentId 非空时把下一章资源的前半段也算进来。
   */
  private static readChapterHtml(dir: string, opf: OpfInfo, chapter: BookChapter): string {
    const contents: Resource[] = EpubBookParser.buildBook(dir, opf, false).getContents();
    const nextHref: string = Strings.substringBeforeLast(chapter.getVariable('nextUrl'), '#');
    const currentHref: string = Strings.substringBeforeLast(chapter.url, '#');
    const isLastChapter: boolean = !Strings.isKotlinNotBlank(nextHref);
    const endFragmentId: string | null = chapter.endFragmentId;
    const includeNextResource: boolean = Strings.isKotlinNotBlank(endFragmentId);
    const pieces: string[] = [];
    let found: boolean = false;
    for (let i: number = 0; i < contents.length; i++) {
      const resource: Resource = contents[i];
      if (!found) {
        if (currentHref !== resource.href) {
          continue;
        }
        found = true;
        pieces.push(cutChapterBodyText(
          EpubBookParser.readResourceText(dir, opf, resource.href),
          chapter.startFragmentId,
          endFragmentId,
        ));
        // 不是最后章节 且 已经遍历到下一章节的内容时停止
        if (!isLastChapter && resource.href === nextHref) {
          break;
        }
        continue;
      }
      if (nextHref !== resource.href) {
        // 其余部分：同一章跨多个资源
        pieces.push(cutChapterBodyText(EpubBookParser.readResourceText(dir, opf, resource.href), null, null));
        continue;
      }
      // 下一章节的第一个资源：有 fragment 则把它的前半段补进上一章
      if (includeNextResource) {
        pieces.push(cutChapterBodyText(
          EpubBookParser.readResourceText(dir, opf, resource.href),
          null,
          endFragmentId,
        ));
      }
      break;
    }
    if (!found) {
      // contents 里没有（目录与 manifest 对不上 / 旧版落库 url）：退回单文件读取
      pieces.push(cutChapterBodyText(
        EpubBookParser.readResourceText(dir, opf, currentHref),
        chapter.startFragmentId,
        endFragmentId,
      ));
    }
    return pieces.join('');
  }

  /**
   * 按 zip 内路径读章节文本。chapter.url 口径是 zip 内路径（上游 Resource.href 即 zip 条目名）；
   * 该路径不存在时再按「相对 OPF 的 href」解析一次，兼容把 url 存成 OPF 相对路径的数据。
   */
  private static readResourceText(dir: string, opf: OpfInfo, href: string): string {
    const primary: string = dir + '/' + href;
    if (fileIo.accessSync(primary)) {
      try {
        return fileIo.readTextSync(primary, { encoding: 'utf-8' });
      } catch (err) {
        Logger.error('读取 EPUB 章节失败: ' + href);
        return '';
      }
    }
    const resolved: string = EpubBookParser.resolvePath(EpubBookParser.dirName(opf.opfPath), href);
    const secondary: string = dir + '/' + resolved;
    if (fileIo.accessSync(secondary)) {
      try {
        return fileIo.readTextSync(secondary, { encoding: 'utf-8' });
      } catch (err) {
        Logger.error('读取 EPUB 章节失败: ' + resolved);
        return '';
      }
    }
    Logger.error('EPUB 章节资源不存在: ' + href);
    return '';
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

  /** 基于 XmlPullParser 的流式解析，失败不抛（返回已收集结果） */
  private static walkXml(path: string, sink: XmlSink): void {
    const buffer: ArrayBuffer = readFileBuffer(path);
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
      Logger.warn('XML 解析异常: ' + path + ' | ' + (err as Error).message);
    }
    sink.flush();
  }

  /**
   * XmlPullParser → 平台无关事件流，交给 service/epub/EpubBookAssembler.ets 建 OPF / 目录树。
   * 与 walkXml 的区别：保留 START/END/TEXT 的完整顺序（XmlSink 会把嵌套 END 吞掉，建不了树）。
   */
  private static tokenizeXml(path: string): EpubXmlEvent[] {
    const collector: EpubXmlEventCollector = new EpubXmlEventCollector();
    const buffer: ArrayBuffer = readFileBuffer(path);
    if (buffer.byteLength === 0) {
      return collector.finish();
    }
    const parser = new xml.XmlPullParser(buffer, 'UTF-8');
    const options: xml.ParseOptions = {
      supportDoctype: true,
      ignoreNameSpace: true,
      tokenValueCallbackFunction: (eventType: xml.EventType, value: xml.ParseInfo): boolean => {
        const name: string = EpubBookParser.localName(value.getName());
        if (eventType === xml.EventType.START_TAG) {
          collector.start(name);
          // 自闭合标签（<item/>、<content/>、<meta/>…）补一条 END：XmlPullParser 是否补发 END_TAG
          // 没有文档保证，而建树/属性归属都需要确定的 START-END 配对（isEmptyElementTag 是官方 API）。
          if (value.isEmptyElementTag()) {
            collector.end(name);
          }
        } else if (eventType === xml.EventType.END_TAG) {
          collector.end(name);
        } else if (eventType === xml.EventType.TEXT) {
          collector.text(value.getText());
        }
        return true;
      },
      attributeWithTagCallbackFunction: (tagName: string, key: string, value: string): boolean => {
        collector.attribute(EpubBookParser.localName(tagName), key, value);
        return true;
      }
    };
    try {
      parser.parseXml(options);
    } catch (err) {
      Logger.warn('XML 解析异常: ' + path + ' | ' + (err as Error).message);
    }
    return collector.finish();
  }

  /** 去掉命名空间前缀：dc:creator → creator */
  private static localName(name: string): string {
    const index: number = name.indexOf(':');
    return index >= 0 ? name.substring(index + 1) : name;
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
