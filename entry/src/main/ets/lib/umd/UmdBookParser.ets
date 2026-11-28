// UMD 本地书解析器：实现产品 BookParser 契约，接在 AppModule.parserOf / ImportService 的分发上。
//
// 结构照抄既有解析器（service/TxtBookParser.ets、service/EpubBookParser.ets）的形态：
//   - 无参构造（AppModule 约定），缓存目录由 ImportService 构造时经 setCacheRoot 注入；
//   - parseChapters / loadChapterContent 是 async，内部解析是同步的（与 EpubBookParser 的 readFileBuffer 同款）。
//
// 缓存：上游 UmdFile.kt:15 是 companion 单例 + 「bookUrl 不同就重建」；这里按 bookUrl 存 Map，
// 避免详情页与阅读页各解一遍（10 MB 的书解两遍会把内存压爆）。失败不缓存，下次重试。

import { fileIo } from '@kit.CoreFileKit';
import { Book } from '../../data/entities/Book';
import { BookChapter } from '../../data/entities/BookChapter';
import { BookParser } from '../../service/BookParser';
import { Logger } from '../../utils/AppLog';
import { pathOf } from '../../service/localBook/import/ImportFiles';
import { UmdBook, UmdChapters, UmdCover, UmdError, UmdHeader, UmdReader } from './UmdStore';
import { UmdZlibInflater } from './UmdZlib';

const CACHE_DIR_NAME: string = 'umd-covers';
const FILE_PREFIX: string = 'file://';

export class UmdBookParser implements BookParser {
  private static cacheRoot: string = '';
  /** bookUrl → 解析结果（上游 UmdFile 的 static 缓存同语义） */
  private static readonly parsedByUrl: Map<string, UmdBook> = new Map<string, UmdBook>();
  private static readonly inflater: UmdZlibInflater = new UmdZlibInflater();

  /** 缓存目录注入点，与 EpubBookParser.setCacheRoot 同一约定（AppModule 保持无参构造） */
  static setCacheRoot(dir: string): void {
    UmdBookParser.cacheRoot = dir;
  }

  /**
   * 按 bookUrl 取解析结果（命中缓存直接返回）。
   * 读文件失败或解析失败返回 null，与上游「umdBook 为 null 即视为导入异常」一致。
   */
  static parse(book: Book): UmdBook | null {
    const cached: UmdBook | undefined = UmdBookParser.parsedByUrl.get(book.bookUrl);
    if (cached !== undefined) {
      return cached;
    }
    const bytes: number[] | null = UmdBookParser.readWholeFile(pathOf(book.bookUrl));
    if (bytes === null) {
      return null;
    }
    try {
      const parsed: UmdBook = new UmdReader(UmdBookParser.inflater).read(bytes);
      UmdBookParser.parsedByUrl.set(book.bookUrl, parsed);
      return parsed;
    } catch (err) {
      // UmdError 携带上游 Java 异常名，日志里带上便于对照
      const name: string = err instanceof UmdError ? (err as UmdError).javaName : 'Error';
      Logger.warn('UMD 解析失败: ' + book.name + ' ' + name + ' ' + (err as Error).message);
      UmdBookParser.parsedByUrl.delete(book.bookUrl);
      return null;
    }
  }

  /**
   * 上游 UmdFile.upBookInfo（UmdFile.kt:87-98）的移植：
   * 解析成功 → 写封面 + name/author/kind；解析失败 → intro = "书籍导入异常"。
   *
   * 与上游的差异（有意，逐条）：
   *   1. 上游直接赋值 hd.title/hd.author/hd.bookType；Java 侧这三个字段可空，ArkTS 的
   *      book.name/author/kind 是非空 string，所以为 null 时不覆盖（否则会写入字符串 "null"）；
   *   2. 封面写到 cacheDir/umd-covers/<hash>.jpg 并同时写 coverPath 与 coverUrl，
   *      与 ImportService.enrichEpubInfo 对 EPUB 的写法一致（本端没有上游的 getCoverPath）。
   */
  static upBookInfo(book: Book): void {
    const parsed: UmdBook | null = UmdBookParser.parse(book);
    if (parsed === null) {
      book.intro = '书籍导入异常';
      return;
    }
    const cover: string = UmdBookParser.writeCover(book, parsed);
    if (cover.length > 0) {
      book.coverPath = cover;
      book.coverUrl = cover;
    }
    const header: UmdHeader = parsed.getHeader();
    const title: string | null = header.getTitle();
    if (title !== null) {
      book.name = title;
    }
    const author: string | null = header.getAuthor();
    if (author !== null) {
      book.author = author;
    }
    const kind: string | null = header.getBookType();
    if (kind !== null) {
      book.kind = kind;
    }
  }

  /** 整文件读成字节数组；失败或空文件返回 null（不抛，调用方按「取不到」处理） */
  private static readWholeFile(path: string): number[] | null {
    try {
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
      const view: Uint8Array = new Uint8Array(raw, 0, readLen);
      const bytes: number[] = [];
      for (let i = 0; i < readLen; i++) {
        bytes.push(view[i]);
      }
      return bytes;
    } catch (err) {
      Logger.warn('UMD 读取文件失败: ' + path);
      return null;
    }
  }

  /** 封面落盘，返回沙箱内路径；没有封面或写失败返回空串（封面失败不影响导入） */
  private static writeCover(book: Book, parsed: UmdBook): string {
    if (UmdBookParser.cacheRoot.length === 0) {
      return '';
    }
    const cover: UmdCover = parsed.getCover();
    const data: number[] | null = cover.getCoverData();
    if (data === null || data.length === 0) {
      return '';
    }
    try {
      const dir: string = UmdBookParser.cacheRoot + '/' + CACHE_DIR_NAME;
      if (!fileIo.accessSync(dir)) {
        fileIo.mkdirSync(dir, true);
      }
      const dest: string = dir + '/' + UmdBookParser.hashOf(book.bookUrl) + '.jpg';
      const buffer: ArrayBuffer = new ArrayBuffer(data.length);
      const view: Uint8Array = new Uint8Array(buffer);
      for (let i = 0; i < data.length; i++) {
        view[i] = data[i] & 0xff;
      }
      const file = fileIo.openSync(dest,
        fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
      try {
        fileIo.writeSync(file.fd, buffer);
      } finally {
        fileIo.closeSync(file);
      }
      return dest;
    } catch (err) {
      Logger.warn('UMD 封面写入失败: ' + book.name + ' ' + (err as Error).message);
      return '';
    }
  }

  /** bookUrl → 稳定短哈希（封面文件名；FNV-1a 32 位，hex 补足 8 位） */
  private static hashOf(source: string): string {
    let hash: number = 0x811c9dc5;
    for (let i = 0; i < source.length; i++) {
      hash = hash ^ source.charCodeAt(i);
      hash = (hash * 0x01000193) >>> 0;
    }
    let text: string = hash.toString(16);
    while (text.length < 8) {
      text = '0' + text;
    }
    return text;
  }

  /** 上游 UmdFile.getChapterList（UmdFile.kt:104-117）：标题来自 chapters.titles，url 是序号 */
  async parseChapters(book: Book): Promise<BookChapter[]> {
    const list: BookChapter[] = [];
    const parsed: UmdBook | null = UmdBookParser.parse(book);
    if (parsed === null) {
      return list;
    }
    const chapters: UmdChapters = parsed.getChapters();
    const count: number = chapters.getTitles().length;
    for (let index = 0; index < count; index++) {
      const chapter: BookChapter = new BookChapter();
      chapter.title = chapters.getTitle(index);
      chapter.index = index;
      chapter.bookUrl = book.bookUrl;
      chapter.url = index.toString();
      list.push(chapter);
    }
    return list;
  }

  /** 上游 UmdFile.getContent（UmdFile.kt:100-102）：按 index 取正文，0x2029 已换成换行 */
  async loadChapterContent(book: Book, chapter: BookChapter): Promise<string> {
    const parsed: UmdBook | null = UmdBookParser.parse(book);
    if (parsed === null) {
      return '';
    }
    try {
      return parsed.getChapters().getContentString(chapter.index);
    } catch (err) {
      const name: string = err instanceof UmdError ? (err as UmdError).javaName : 'Error';
      Logger.warn('UMD 读正文失败: ' + book.name + ' #' + chapter.index.toString() + ' ' + name);
      return '';
    }
  }
}
