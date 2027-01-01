// [oracle-prelude] 边界替身（与 D1 case 的转写面划分一致），不入转写面。
export let injectedPageCount: number = -1;
export function setInjectedPageCount(n: number): void { injectedPageCount = n; }
export const logs: string[] = [];
import { md5Encode16 } from './MD5Utils.ts';
export { md5Encode16 };
export class Book {
  bookUrl: string = '';
  name: string = '';
  originName: string = '';
  intro: string = '';
  coverUrl: string | null = null;
}
export class BookChapter {
  index: number = 0;
  bookUrl: string = '';
  title: string = '';
  url: string = '';
}
export interface BookParser {
}
export const Logger = { warn: (m: string): void => { logs.push(m); } };
export class LocalBook {
  static cacheRoot: string = '';
  static setCacheRoot(dir: string): void { LocalBook.cacheRoot = dir; }
  static getCoverPath(book: { bookUrl: string }): string {
    if (LocalBook.cacheRoot.length === 0) return '';
    return LocalBook.cacheRoot + '/covers/' + md5Encode16(book.bookUrl) + '.jpg';
  }
}
export const FILE_PREFIX: string = 'file://';
export function pathOf(uri: string): string { return uri.indexOf(FILE_PREFIX) === 0 ? uri.substring(FILE_PREFIX.length) : uri; }
export let injectedPageBytes: ArrayBuffer | null = null;
export function setInjectedPageBytes(b: ArrayBuffer | null): void { injectedPageBytes = b; }
export const pageByteCalls: string[] = [];
export const writtenFiles: Map<string, Uint8Array> = new Map<string, Uint8Array>();
export const existingFiles: Set<string> = new Set<string>();
export const writeFails: Set<string> = new Set<string>();
// FileUtils 是 canonical 工具（utils/FileUtils.ets），本 oracle 只替身写盘与取父目录两跳

export const fileIo = { accessSync: (p: string): boolean => writtenFiles.has(p) || existingFiles.has(p) };
export class FileUtils {
  static parentOf(path: string): string { const pos: number = path.lastIndexOf('/'); return pos > 0 ? path.substring(0, pos) : ''; }
  static writeBytes(filepath: string, data: Uint8Array): boolean {
    if (writeFails.has(filepath)) { return false; }
    writtenFiles.set(filepath, data);
    return true;
  }
}
export class PdfPageCount {
  static pageCountFromPath(_path: string): number { return injectedPageCount; }
  static async pageBytesFromPath(path: string, index: number): Promise<ArrayBuffer | null> {
    pageByteCalls.push(path + '#' + index);
    return injectedPageBytes;
  }
}
// 上游 app/src/main/java/io/legado/app/model/localBook/PdfFile.kt（228 行）1:1 转写（M-3 / #664）。
//
// 结构：上游 `class PdfFile(var book: Book)` + `companion object : BaseLocalBookParse`。
// ArkTS 没有 companion object：companion 的静态面写在 UmdFile 同款的 static 方法上
// （getChapterList / getContent / getImage / upBookInfo），单例缓存字段 pFile 同为 static。
// 产品 BookParser 契约的适配方法（parseChapters / loadChapterContent / resolveImagePath /
// readImageBytes / pageCount / coverPathOf / setCacheRoot）也收在本类，service/PdfBookParser.ets
// 只剩薄转发（替换即删除；旧 service 里的实现已删）。
//
// 平台替身（B 档，登记见 cases/model-m3-localbook/README.md 与 PR 正文）：
//   1) PdfRenderer / ParcelFileDescriptor -> @kit.PDFKit pdfService（service/PdfPageCount.ets：
//      loadDocument → PARSE_SUCCESS → getPageCount；getPagePixelMap → ImagePacker image/jpeg 90）。
//      上游 `pdfRenderer == null` 的等价物 = pageCount < 0；`openPdfPage` 渲染位图 +
//      BitmapUtils.toInputStream 的等价物 = pageBytesFromPath 直接取页 JPEG 字节（ArrayBuffer）。
//   2) Bitmap.compress(JPEG, 90, out) 写封面 = 页 0 的 JPEG 字节经 canonical FileUtils.writeBytes 落盘。
//   3) LocalBook.getCoverPath = LocalBook.ets#getCoverPath（cacheRoot/covers/<md5Encode16>.jpg，
//      复用既有本地书封面落点，docs/known-deviations.md「PDF 封面回填」）。
//   4) 上游 init{upBookCover(true)} 与 upBookInfo 里的同步 upBookCover() 在鸿蒙侧是异步的：
//      constructor 把 fastCheck 封面写成构造期 Promise（parseChapters 的 await 点等它落地，保持
//      既有 import 链「await 后 coverUrl 已回填」的形态）；upBookInfo 里以 fire-and-forget 触发
//      （等价「调用了 upBookCover」）。失败分支的显式回退/告警沿用产品既有口径（#388）。
//   5) 异常处理细节：PdfRenderer 打开失败上游会抛；本端 pageCount 不可得返回 -1，落进
//      pdfRenderer == null 分支（intro = 书籍导入异常）。


/** 上游 PdfFile.PAGE_SIZE：一「章」= 10 页 */
const PAGE_SIZE: number = 10;
/** 页图 src 的 scheme：readImageBytes 唯一判定点，形如 `pdf-page://<encodeURIComponent(path)>/<页号>` */
const PAGE_SCHEME: string = 'pdf-page://';

export class PdfFile {
  private static pFile: PdfFile | null = null;

  book: Book;
  /** 上游 fileDescriptor + pdfRenderer 的替身：-1 = pdfRenderer == null（未加载/不可用），>=0 = 页数 */
  private pdfRenderer: number = -1;
  /** 构造期 init{upBookCover(true)} 的异步句柄（parseChapters 的 await 点等它落地） */
  private constructorCover: Promise<boolean>;

  constructor(book: Book) {
    this.book = book;
    this.constructorCover = this.upBookCover(true);
  }

  private static getPFile(book: Book): PdfFile {
    if (PdfFile.pFile === null || PdfFile.pFile.book.bookUrl !== book.bookUrl) {
      PdfFile.pFile = new PdfFile(book);
      return PdfFile.pFile;
    }
    PdfFile.pFile.book = book;
    return PdfFile.pFile;
  }

  static upBookInfo(book: Book): void {
    PdfFile.getPFile(book).upBookInfo();
  }

  static getChapterList(book: Book): BookChapter[] {
    return PdfFile.getPFile(book).getChapterList();
  }

  static getContent(book: Book, chapter: BookChapter): string | null {
    return PdfFile.getPFile(book).getContent(chapter);
  }

  static getImage(book: Book, href: string): Promise<Uint8Array | null> {
    return PdfFile.getPFile(book).getImage(href);
  }

  /** 上游 readPdf()：鸿蒙侧真页数（pdfService）；-1 = 不可得（renderer == null） */
  private readPdf(): number {
    return PdfFile.pageCount(this.book.bookUrl);
  }

  /** 上游懒 getter pdfRenderer（失败会重试）：本端用页数 >= 0 缓存「renderer 非空」 */
  private renderer(): number {
    if (this.pdfRenderer >= 0) {
      return this.pdfRenderer;
    }
    this.pdfRenderer = this.readPdf();
    return this.pdfRenderer;
  }

  /** 上游 openPdfPage(renderer, index)：页越界/渲染失败返回 null */
  private openPdfPage(index: number): Promise<ArrayBuffer | null> {
    if (index < 0 || index >= this.renderer()) {
      return Promise.resolve(null);
    }
    return PdfPageCount.pageBytesFromPath(pathOf(this.book.bookUrl), index);
  }

  private getContent(chapter: BookChapter): string | null {
    const pageCount: number = this.renderer();
    if (pageCount < 0) {
      return null;
    }
    const start: number = chapter.index * PAGE_SIZE;
    const end: number = Math.min((chapter.index + 1) * PAGE_SIZE, pageCount);
    let out: string = '';
    for (let page = start; page < end; page++) {
      out += '<img src="' + page.toString() + '" >\n';
    }
    return out;
  }

  private getImage(href: string): Promise<Uint8Array | null> {
    if (this.renderer() < 0) {
      return Promise.resolve(null);
    }
    let index: number = -1;
    try {
      index = parseInt(href, 10);
      if (Number.isNaN(index) || !/^[+-]?[0-9]+$/.test(href)) {
        return Promise.resolve(null);
      }
    } catch (err) {
      return Promise.resolve(null);
    }
    return this.openPdfPage(index).then((bytes: ArrayBuffer | null): Uint8Array | null => {
      return bytes === null ? null : new Uint8Array(bytes);
    });
  }

  private getChapterList(): BookChapter[] {
    const chapterList: BookChapter[] = [];
    const pageCount: number = this.renderer();
    if (pageCount > 0) {
      const chapterCount: number = Math.ceil(pageCount / PAGE_SIZE);
      for (let it = 0; it < chapterCount; it++) {
        const chapter: BookChapter = new BookChapter();
        chapter.index = it;
        chapter.bookUrl = this.book.bookUrl;
        chapter.title = '分段_' + it.toString();
        chapter.url = 'pdf_' + it.toString();
        chapterList.push(chapter);
      }
    }
    return chapterList;
  }

  /** 上游 upBookCover(fastCheck)：失败显式回退 coverUrl + warn（产品既有口径，见文件头 4） */
  private upBookCover(fastCheck: boolean = false): Promise<boolean> {
    const previous: string | null = this.book.coverUrl;
    if (this.renderer() < 0) {
      return Promise.resolve(false);
    }
    if (this.book.coverUrl === null || this.book.coverUrl.length === 0) {
      this.book.coverUrl = LocalBook.getCoverPath(this.book);
    }
    const target: string = this.book.coverUrl === null ? '' : this.book.coverUrl;
    if (target.length === 0) {
      this.book.coverUrl = previous;
      Logger.warn('加载书籍封面失败\n封面落点不可用（cacheRoot 未注入）: ' + this.book.name);
      return Promise.resolve(false);
    }
    if (fastCheck && fileIo.accessSync(target)) {
      return Promise.resolve(true);
    }
    return PdfPageCount.pageBytesFromPath(pathOf(this.book.bookUrl), 0).then((bytes: ArrayBuffer | null): boolean => {
      if (bytes === null) {
        this.book.coverUrl = previous;
        Logger.warn('加载书籍封面失败\n首页无字节: ' + pathOf(this.book.bookUrl));
        return false;
      }
      if (!FileUtils.writeBytes(target, new Uint8Array(bytes))) {
        this.book.coverUrl = previous;
        Logger.warn('加载书籍封面失败\n写盘失败: ' + target);
        return false;
      }
      return true;
    }).catch((err: Error): boolean => {
      this.book.coverUrl = previous;
      Logger.warn('加载书籍封面失败\n' + err.message);
      return false;
    });
  }

  private upBookInfo(): void {
    if (this.renderer() < 0) {
      PdfFile.pFile = null;
      this.book.intro = '书籍导入异常';
      Logger.warn('PDF 解析器不可用（pdfService 真页数不可得）: ' + this.book.name);
    } else {
      // 上游此处同步调 upBookCover()；本端是异步平台面，fire-and-forget（结果由 await 点/后续读取收敛）
      this.upBookCover().then((_ok: boolean): void => {});
      if (this.book.name.length === 0) {
        this.book.name = this.book.originName.replace('.pdf', '');
      }
    }
  }

  // ── 产品 BookParser 契约适配（AppModule/ImportService/ReaderView 的调用面）──────────────

  /** 上游 getChapterList(book) 的分章；构造期 init 封面先落地（既有的 await 点形态） */
  static async parseChapters(book: Book): Promise<BookChapter[]> {
    const file: PdfFile = PdfFile.getPFile(book);
    if (file.renderer() > 0) {
      await file.constructorCover;
    }
    return file.getChapterList();
  }

  /** 上游 getContent(book, chapter)：null（取不到）在本契约里表示成空串 */
  static async loadChapterContent(book: Book, chapter: BookChapter): Promise<string> {
    const content: string | null = PdfFile.getContent(book, chapter);
    return content === null ? '' : content;
  }

  /** 上游 getImage(book, href) 的契约适配：页号非法/越界/渲染失败返回 null */
  static async readImageBytes(book: Book, imagePath: string): Promise<ArrayBuffer | null> {
    if (imagePath.indexOf(PAGE_SCHEME) !== 0) {
      return null;
    }
    const rest: string = imagePath.substring(PAGE_SCHEME.length);
    const sep: number = rest.indexOf('/');
    if (sep <= 0) {
      Logger.warn('PDF 页图 src 非法: ' + imagePath);
      return null;
    }
    const pageToken: string = rest.substring(sep + 1);
    if (!/^[0-9]+$/.test(pageToken)) {
      Logger.warn('PDF 页号非法: ' + imagePath);
      return null;
    }
    try {
      return await PdfPageCount.pageBytesFromPath(decodeURIComponent(rest.substring(0, sep)),
        Number(pageToken));
    } catch (err) {
      Logger.warn('PDF 页渲染失败: ' + imagePath + ' ' + (err as Error).message);
      return null;
    }
  }

  /** 上游 src（纯页号）→ 渲染侧页图地址（ReaderView 图片通道，产品接缝） */
  static resolveImagePath(book: Book, src: string): string {
    if (!/^[0-9]+$/.test(src)) {
      return '';
    }
    return PAGE_SCHEME + encodeURIComponent(pathOf(book.bookUrl)) + '/' + src;
  }

  /** PdfRenderer.pageCount 的鸿蒙实现入口：pdfService 真页数；-1 = 不可得 */
  static pageCount(uri: string): number {
    if (uri.length === 0) {
      return -1;
    }
    try {
      return injectedPageCount;
    } catch (err) {
      Logger.warn('PDF 页数解析失败: ' + uri + ' ' + (err as Error).message);
      return -1;
    }
  }

  /** 封面目录注入点（沿用 PdfBookParser.setCacheRoot 的调用面） */
  static setCacheRoot(dir: string): void {
    LocalBook.setCacheRoot(dir);
  }

  /** 封面落点（上游 LocalBook.getCoverPath） */
  static coverPathOf(book: Book): string {
    return LocalBook.getCoverPath(book);
  }
}
