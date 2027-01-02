// 上游 model/localBook/LocalBook.kt（671 行）导入路径的可编译最小集，Kotlin→TS 逐行对照。
//
// 边界与 src/io/legado/app/model/localBook/LocalBook.kt 的构造参数一一对应（见该文件头部表格）：
//   bookStore / archiveService / openStreamOrNull / saveBookFile / scriptRunner /
//   epub/umd/pdf/mobiUpBookInfo / deleteFile / onRemoveLocalUriCache / importBookFileNameRule
//
// 平台差异（不影响判定，均已按 JVM 语义显式实现）：
//   1. Kotlin 的同名重载 importFiles(Uri) / importFiles(List<Uri>)：TS 无重载，
//      列表版改名 importFilesBatch()，函数体逐行保留。
//   2. Kotlin Uri → string；FileDoc.uri 同（见 Models.ts）。
//   3. kotlin.runCatching { } → try/catch（语义相同：吞掉异常）。
//   4. .apply { } 块 → 局部变量 + 顺序赋值（无隐含 receiver）。

import {
  AppPattern,
  FileDoc,
  IllegalArgumentException,
  Pair,
} from "../../service/localBook/import/Models";
import { EmptyFileException } from "../../exception/EmptyFileException";
import { NoStackTraceException } from "../../exception/NoStackTraceException";
import { fileIo } from "@kit.CoreFileKit";
import { Book } from "../../data/entities/Book";
import type { ExtractedFile } from "../../service/localBook/import/Models";
import { BookType } from "../../constant/BookType";
import {
  addType,
  isEpub,
  isMediaFileName,
  isMobi,
  isPdf,
  isUmd,
  localBookTypeFlags,
  upKind,
} from "../../help/book/BookExtensions";
import { BookHelp } from "../../help/book/BookHelp";
import { md5Encode16 } from "../../utils/MD5Utils";
import { LocalBookSource } from "./LocalBookSource";
import { BookChapter } from "../../data/entities/BookChapter";
import { TextFile } from "./TextFile";
import { InputStream } from "../../service/localBook/Utils";
import { EncodingDetect } from "../../utils/EncodingDetect";
import { UmdFile } from "./UmdFile";
import { PdfFile } from "./PdfFile";
import { MobiFile } from "./MobiFile";
import { EpubBookParser } from "../../service/EpubBookParser";
import { importInChunks } from "./ImportChunks";
import { planLocalBookImportReuse } from "./LocalBookImportPlanner";
import {
  findGroupValues,
  isBlank,
  isNullOrBlank,
  matchesRegex,
  replaceAllLiteral,
  substringAfterLast,
  substringBeforeLast,
} from "../../service/localBook/import/Utils";

export interface CloseableLike {
  close(): void;
}

/** 边界：替代 appDb.bookDao / appDb.bookChapterDao / appDb.runInTransaction（见 stubs/ImportBoundary.kt） */
export interface BookStore {
  getBook(bookUrl: string): Book | null;
  getBookByFileName(fileName: string): Book | null;
  has(bookUrl: string): boolean;
  insert(book: Book): void;
  update(book: Book): void;
  replace(oldBook: Book, newBook: Book): void;
  delByBook(bookUrl: string): void;
  /**
   * 本端新增（产品目标 #340 本地视频/音频导入）：媒体书的单章目录（index=0、url=书籍 url）
   * 与 books 行同事务写入。上游 BookChapterDao 只有整本覆盖写 insert(bookUrl, chapters)，
   * 而翻译版导入是同步边界（见 service/localBook/import/BookStoreRdb.ets 头注），故补这个同步单行口。
   */
  insertMediaChapter(bookUrl: string, title: string): void;
  hasFile(fileName: string): boolean;
  readonly minOrder: number;
  runInTransaction<T>(block: () => T): T;
}

export interface ArchiveService {
  isArchive(fileName: string): boolean;
  getArchiveFilesName(fileDoc: FileDoc, filter: ((name: string) => boolean) | null): string[];
  deCompress(archiveFileDoc: FileDoc, filter: ((name: string) => boolean) | null): ExtractedFile[];
}

export interface LocalBookDeps {
  bookStore: BookStore;
  archiveService: ArchiveService;
  openStreamOrNull: (path: string) => CloseableLike | null;
  saveBookFile: (file: ExtractedFile, fileName: string) => string;
  scriptRunner: (js: string, tempFileName: string) => Map<string, string>;
  epubUpBookInfo: (book: Book) => void;
  umdUpBookInfo: (book: Book) => void;
  pdfUpBookInfo: (book: Book) => void;
  mobiUpBookInfo: (book: Book) => void;
  deleteFile: (path: string) => void;
  onRemoveLocalUriCache: (book: Book) => void;
  importBookFileNameRule: () => string | null;
}

/** 压缩包里的图片扩展名（漫画压缩包判定用） */
const COMIC_EXTENSIONS: string[] = ["jpg", "jpeg", "png", "webp", "gif", "avif", "bmp"];

export class LocalBook {
  /** 批量导入的单块提交规模；同时约束块事务持锁时长与书表失效次数 */
  private static readonly IMPORT_COMMIT_CHUNK: number = 200;

  // ── 平台替身（上游 LocalBook.kt / BookHelp.kt 的文件口；登记见 cases/model-m3-localbook/README.md）──
  /** 封面根目录（context.cacheDir）；由 PdfBookParser/UmdBookParser.setCacheRoot 的收口口注入 */
  private static cacheRoot: string = '';

  /** 封面根目录注入点（原 PdfBookParser.setCacheRoot / UmdBookParser.setCacheRoot 的唯一落点） */
  static setCacheRoot(dir: string): void {
    LocalBook.cacheRoot = dir;
  }

  /**
   * 上游 LocalBook.getBookInputStream(book)（LocalBook.kt:92-121）：
   * 读本地书源文件。平台替身：InputStream -> 一次性读出的字节数组（本端 UmdReader.read 吃 number[]）。
   * 文件不可读抛 Error（等价上游 FileNotFoundException）。
   */
  static getBookInputStream(book: Book): number[] {
    const path: string = LocalBookSource.pathOf(book.bookUrl);
    if (!fileIo.accessSync(path)) {
      throw new Error(path + ' 文件不存在');
    }
    const size: number = fileIo.statSync(path).size;
    if (size <= 0) {
      return [];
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
  }

  /**
   * 上游 BookHelp.getBookPFD(book) 的平台替身：ParcelFileDescriptor -> 本地文件路径 string
   * （本端 lib/mobi 的 MobiReader.readMobi(pfd: string) 直接用路径打开 PDBFile）。
   */
  static getBookPFD(book: Book): string | null {
    const path: string = LocalBookSource.pathOf(book.bookUrl);
    if (path.length === 0 || !fileIo.accessSync(path)) {
      return null;
    }
    return path;
  }

  /**
   * 上游 LocalBook.getCoverPath(book)（LocalBook.kt:233-243）：
   * externalFiles/covers/<md5Encode16(bookUrl)>.jpg -> 本端 cacheRoot/covers/<md5Encode16(bookUrl)>.jpg
   * （与既有 EPUB 封面落点同处，见 docs/known-deviations.md「PDF 封面回填」）。cacheRoot 未注入返回空串。
   */
  static getCoverPath(book: Book): string {
    if (LocalBook.cacheRoot.length === 0) {
      return '';
    }
    return LocalBook.cacheRoot + '/covers/' + md5Encode16(book.bookUrl) + '.jpg';
  }

  /**
   * 上游 LocalBook.getContent(book, chapter)（LocalBook.kt:184-212）：本地书正文读取分发。
   *   book.isEpub -> EpubFile.getContent / isUmd -> UmdFile / isPdf -> PdfFile / isMobi -> MobiFile
   *   else -> TextFile.getContent；异常吞成 "获取本地书籍内容失败\n<message>"。
   *
   * 平台差异（登记见 docs/known-deviations.md「BookHelp 内容/图片缓存批」）：
   *  - EPUB：走 EpubBookParser 的同步切片（目录已解压才可读；未解压返回 null，对应上游 String? 的缺失语义）；
   *  - TXT：产品已落库章节把字节偏移放在 url/endPos（start/end 为 null 的旧数据形态），与 TxtBookParser 同口径换算；
   *    start/end 非空时按上游语义直接用；
   *  - UMD/PDF/MOBI：复用各自已有的静态 getContent 入口。
   */
  static getContent(book: Book, chapter: BookChapter): string | null {
    try {
      if (isEpub(book)) {
        return EpubBookParser.loadChapterContentSync(book, chapter);
      }
      if (isUmd(book)) {
        return UmdFile.getContent(book, chapter);
      }
      if (isPdf(book)) {
        return PdfFile.getContent(book, chapter);
      }
      if (isMobi(book)) {
        return MobiFile.getContent(book, chapter);
      }
      return LocalBook.readTextContent(book, chapter);
    } catch (error) {
      const message: string = error instanceof Error ? error.message : String(error);
      AppLogPut('获取本地书籍内容失败\n' + message, error instanceof Error ? error : null);
      return '获取本地书籍内容失败\n' + message;
    }
  }

  /** TXT 正文：按 TextFile 构造（与 TxtBookParser 同一 TextFile 转写产物）并取本章内容 */
  private static readTextContent(book: Book, chapter: BookChapter): string {
    let start: number;
    let end: number;
    if (chapter.start !== null && chapter.end !== null) {
      start = chapter.start;
      end = chapter.end;
    } else {
      const size: number = LocalBookSource.sizeOf(book.bookUrl);
      let parsed: number = parseInt(chapter.url, 10);
      if (Number.isNaN(parsed) || parsed < 0) {
        parsed = 0;
      }
      start = parsed;
      end = chapter.endPos;
      if (end <= start || (size > 0 && end > size)) {
        end = size > 0 ? size : end;
      }
    }
    const target: BookChapter = new BookChapter();
    target.title = chapter.title;
    target.start = start;
    target.end = end;
    const file: TextFile = new TextFile(
      book,
      (): InputStream => new InputStream(new Uint8Array(LocalBook.getBookInputStream(book))),
      [],
      3000,
      (bytes: Uint8Array): string => EncodingDetect.getEncode(bytes)
    );
    return file.getContent(target);
  }

  private static readonly UNSUPPORT_ARCHIVE_ENTRY: string = "Cannot find supported files in archive";

  private static readonly NAME_AUTHOR_PATTERNS: RegExp[] = [
    new RegExp("([^\\n\\r\\u0085\\u2028\\u2029]*?)《([^《》]+)》[^\\n\\r\\u0085\\u2028\\u2029]*?作者：([^\\n\\r\\u0085\\u2028\\u2029]*)"),
    new RegExp("([^\\n\\r\\u0085\\u2028\\u2029]*?)《([^《》]+)》([^\\n\\r\\u0085\\u2028\\u2029]*)"),
    new RegExp("(^)([^\\n\\r\\u0085\\u2028\\u2029]+) 作者：([^\\n\\r\\u0085\\u2028\\u2029]+)$"),
    new RegExp("(^)([^\\n\\r\\u0085\\u2028\\u2029]+) by ([^\\n\\r\\u0085\\u2028\\u2029]+)$"),
  ];

  private readonly bookStore: BookStore;
  private readonly archiveService: ArchiveService;
  private readonly openStreamOrNull: (path: string) => CloseableLike | null;
  private readonly saveBookFile: (file: ExtractedFile, fileName: string) => string;
  private readonly scriptRunner: (js: string, tempFileName: string) => Map<string, string>;
  private readonly epubUpBookInfo: (book: Book) => void;
  private readonly umdUpBookInfo: (book: Book) => void;
  private readonly pdfUpBookInfo: (book: Book) => void;
  private readonly mobiUpBookInfo: (book: Book) => void;
  private readonly deleteFile: (path: string) => void;
  private readonly onRemoveLocalUriCache: (book: Book) => void;
  private readonly importBookFileNameRule: () => string | null;

  constructor(deps: LocalBookDeps) {
    this.bookStore = deps.bookStore;
    this.archiveService = deps.archiveService;
    this.openStreamOrNull = deps.openStreamOrNull;
    this.saveBookFile = deps.saveBookFile;
    this.scriptRunner = deps.scriptRunner;
    this.epubUpBookInfo = deps.epubUpBookInfo;
    this.umdUpBookInfo = deps.umdUpBookInfo;
    this.pdfUpBookInfo = deps.pdfUpBookInfo;
    this.mobiUpBookInfo = deps.mobiUpBookInfo;
    this.deleteFile = deps.deleteFile;
    this.onRemoveLocalUriCache = deps.onRemoveLocalUriCache;
    this.importBookFileNameRule = deps.importBookFileNameRule;
  }

  /** 上游 Book.save()：按主键 upsert（去掉 applyTagGroupRulesForBook 标签规则） */
  private save(book: Book): void {
    if (this.bookStore.has(book.bookUrl)) {
      this.bookStore.update(book);
    } else {
      this.bookStore.insert(book);
    }
  }

  private removeLocalUriCache(book: Book): void {
    this.onRemoveLocalUriCache(book);
  }

  /**
   * 导入本地文件
   */
  importFile(uri: string): Book {
    const input = FileDoc.fromUri(uri, false);
    if (input.isDir) return this.importMangaDirectory(input);
    // 上游：val (fileName, _, _, updateTime, _) = FileDoc.fromUri(uri, false).apply {
    //         if (size == 0L) throw EmptyFileException("Unexpected empty File"); bookUrl = toString() }
    const fileDoc = FileDoc.fromUri(uri, false);
    if (fileDoc.size === 0) throw new EmptyFileException("Unexpected empty File");
    const bookUrl = fileDoc.toString();
    const fileName = fileDoc.name;
    const updateTime = fileDoc.lastModified;

    let book = this.bookStore.getBook(bookUrl);
    if (book === null) {
      // 源文件被删掉后重新导入同名文件时，书架里那条记录只是文件位置失效；
      // 直接 insert 会再裂出一条同名书，应先把它接回这次导入的文件。
      const reusableBook = this.findReusableStaleLocalBook(bookUrl, fileName);
      if (reusableBook !== null) {
        return this.rebindLocalBook(reusableBook, bookUrl, fileName);
      }
      const nameAuthor = this.analyzeNameAuthor(fileName);
      // 位置参数顺序已统一成上游 data class 顺序（Book.ets 主构造），这里用字段赋值避免误序
      book = new Book();
      book.bookUrl = bookUrl;
      book.origin = BookType.localTag;
      book.originName = fileName;
      book.name = nameAuthor.first;
      book.author = nameAuthor.second;
      book.kind = null;
      book.coverUrl = null;
      book.intro = null;
      // 本端新增（#340）：按后缀分叉 type（视频 → video|local，音频 → audio|local）；
      // 上游 LocalBook.kt 此处恒为 text|local，差异登记见 docs/known-deviations.md
      book.type = localBookTypeFlags(fileName);
      book.latestChapterTime = updateTime;
      book.order = this.bookStore.minOrder - 1;
      book.wordCount = null;
      this.upBookInfo(book);
      upKind(book);
      this.bookStore.insert(book);
      this.saveMediaChapter(book);
    } else {
      this.deleteBook(book, false);
      this.upBookInfo(book);
      upKind(book);
      // 触发 isLocalModified
      book.latestChapterTime = 0;
      //已有书籍说明是更新,删除原有目录
      this.bookStore.delByBook(bookUrl);
      this.bookStore.update(book);
      this.saveMediaChapter(book);
    }
    return book;
  }

  /**
   * 本端新增（产品目标 #340 本地视频/音频导入）：媒体书没有正文可解析，落库同事务写 1 条
   * 单章目录（url = 书籍 url，即文件 uri），让既有「章节目录取 src」的播放链有源可播
   * （ui/book/video/VideoPlayerScreen.ets 的 load 读目录后 src = list[index].url）；
   * 非媒体书直接返回，目录仍由解析器补。上游无对应实现，登记见 docs/known-deviations.md。
   */
  private saveMediaChapter(book: Book): void {
    if (!isMediaFileName(book.originName)) {
      return;
    }
    this.bookStore.insertMediaChapter(book.bookUrl, book.name);
  }

  /**
   * 找出"同名、但文件已经读不到"的旧记录，用于把重新导入的同名文件接回这条记录。
   */
  private findReusableStaleLocalBook(importedBookUrl: string, fileName: string): Book | null {
    if (isBlank(fileName)) return null;
    const existingBook = this.bookStore.getBookByFileName(fileName);
    if (existingBook === null) return null;
    return planLocalBookImportReuse(
      existingBook,
      this.isBookFileReadable(existingBook),
      fileName,
      importedBookUrl,
    );
  }

  /** 记录的文件是否还读得到（只按 bookUrl 直接开一次流，不做 getLocalUri 的兜底搜索） */
  private isBookFileReadable(book: Book): boolean {
    const stream = this.openStreamOrNull(book.bookUrl);
    if (stream === null) return false;
    try {
      // 上游 stream.use { }
    } finally {
      stream.close();
    }
    return true;
  }

  /** 把失效记录迁到新文件上：保留分组、阅读进度等用户数据，清掉旧目录、缓存与封面。 */
  private rebindLocalBook(staleBook: Book, newBookUrl: string, fileName: string): Book {
    const oldBook = staleBook.copy();
    this.deleteBook(oldBook, false);
    const reboundBook = oldBook.copy({ bookUrl: newBookUrl, originName: fileName });
    // 触发 isLocalModified：旧目录的正文偏移对新文件没有意义，必须重新解析
    reboundBook.latestChapterTime = 0;
    this.upBookInfo(reboundBook);
    upKind(reboundBook);
    this.bookStore.runInTransaction((): void => {
      // 旧主键下的章节随记录一起废弃，避免留下查不到的脏行
      this.bookStore.delByBook(oldBook.bookUrl);
      this.bookStore.replace(oldBook, reboundBook);
      BookHelp.updateCacheFolder(oldBook, reboundBook);
      // 本端新增（#340）：媒体书旧目录已随记录废弃，补回那条单章目录（同一事务内）
      this.saveMediaChapter(reboundBook);
    });
    this.removeLocalUriCache(oldBook);
    this.removeLocalUriCache(reboundBook);
    return reboundBook;
  }

  importMangaDirectory(directory: FileDoc): Book {
    if (!directory.isDir) throw new IllegalArgumentException("Expected a directory");
    const bookUrl = directory.toString();
    const existing = this.bookStore.getBook(bookUrl);
    let book: Book;
    if (existing !== null) {
      book = existing;
    } else {
      book = new Book();
      book.bookUrl = bookUrl;
      book.origin = BookType.localTag;
      book.originName = directory.name;
      book.name = directory.name;
      book.author = "";
      book.kind = null;
      book.coverUrl = null;
      book.intro = null;
      book.type = BookType.local | BookType.image;
      book.latestChapterTime = directory.lastModified;
      book.order = this.bookStore.minOrder - 1;
      book.wordCount = null;
    }
    book.type = BookType.local | BookType.image;
    book.origin = BookType.localTag;
    book.originName = directory.name;
    book.latestChapterTime = directory.lastModified;
    upKind(book);
    if (existing === null) {
      this.bookStore.insert(book);
    } else {
      this.bookStore.delByBook(bookUrl);
      this.bookStore.update(book);
    }
    return book;
  }

  upBookInfo(book: Book): void {
    if (isEpub(book)) {
      this.epubUpBookInfo(book);
    } else if (isUmd(book)) {
      this.umdUpBookInfo(book);
    } else if (isPdf(book)) {
      this.pdfUpBookInfo(book);
    } else if (isMobi(book)) {
      this.mobiUpBookInfo(book);
    }
  }

  /* 导入压缩包内的书籍 */
  importArchiveFile(
    archiveFileUri: string,
    saveFileName: string | null = null,
    filter: ((name: string) => boolean) | null = null,
  ): Book[] {
    const archiveFileDoc = FileDoc.fromUri(archiveFileUri, false);
    const files = this.archiveService.deCompress(archiveFileDoc, filter);
    if (files.length === 0) {
      throw new NoStackTraceException(LocalBook.UNSUPPORT_ARCHIVE_ENTRY);
    }
    const books: Book[] = [];
    for (let i = 0; i < files.length; i++) {
      const file = files[i];
      const uri = this.saveBookFile(file, saveFileName !== null ? saveFileName : file.name);
      const imported = this.importFile(uri);
      //附加压缩包名称 以便解压文件被删后再解压
      imported.origin = BookType.localTag + "::" + archiveFileDoc.name;
      addType(imported, BookType.archive);
      upKind(imported);
      this.save(imported);
      books.push(imported);
    }
    return books;
  }

  /* 批量导入 支持自动导入压缩包的支持书籍 */
  importFiles(uri: string): Book[] {
    const books: Book[] = [];
    const fileDoc = FileDoc.fromUri(uri, false);
    if (this.archiveService.isArchive(fileDoc.name)) {
      const entries = this.archiveService.getArchiveFilesName(fileDoc, null);
      let isComicArchive = false;
      for (let i = 0; i < entries.length; i++) {
        const ext = substringAfterLast(entries[i], ".", "").toLowerCase();
        if (COMIC_EXTENSIONS.indexOf(ext) >= 0) {
          isComicArchive = true;
          break;
        }
      }
      if (isComicArchive) {
        const comic = this.importFile(uri);
        comic.type = BookType.local | BookType.image | BookType.archive;
        comic.origin = BookType.localTag;
        upKind(comic);
        this.save(comic);
        books.push(comic);
      } else {
        const archived = this.importArchiveFile(
          uri,
          null,
          (name: string): boolean => matchesRegex(AppPattern.bookFileRegex, name),
        );
        for (let i = 0; i < archived.length; i++) books.push(archived[i]);
      }
    } else {
      books.push(this.importFile(uri));
    }
    return books;
  }

  /**
   * 批量导入按块提交（骨架见 importInChunks）：块事务内不吞异常，
   * 任一本抛错即让异常越过块事务边界，该块退回逐本无事务重放。
   */
  importFilesBatch(uris: string[]): void {
    let errorCount = 0;
    importInChunks<string>(
      uris,
      LocalBook.IMPORT_COMMIT_CHUNK,
      (uri: string): void => {
        this.importFiles(uri);
      },
      (block: () => void): void => {
        this.bookStore.runInTransaction((): void => block());
      },
      (uri: string, error: Error): void => {
        const fileDoc = FileDoc.fromUri(uri, false);
        AppLogPut("ImportFile Error:\nFile " + fileDoc.toString() + "\n" + error.message, error);
        errorCount += 1;
      },
    );
    if (uris.length > 0 && errorCount >= uris.length) {
      throw new NoStackTraceException("ImportFiles Error:\nAll input files occur error");
    }
  }

  /**
   * 从文件分析书籍必要信息（书名 作者等）
   */
  private analyzeNameAuthor(fileName: string): Pair<string, string> {
    const tempFileName = substringBeforeLast(fileName, ".");
    let name = "";
    let author = "";
    const rule = this.importBookFileNameRule();
    if (!isNullOrBlank(rule)) {
      try {
        //在用户脚本后添加捕获author、name的代码，只要脚本中author、name有值就会被捕获
        const js = (rule === null ? "" : rule) + "\nJSON.stringify({author:author,name:name})";
        //在脚本中定义如何分解文件名成书名、作者名
        const bookMess = this.scriptRunner(js, tempFileName);
        const nameValue = bookMess.get("name");
        name = nameValue === undefined ? "" : nameValue;
        const authorValue = bookMess.get("author");
        if (authorValue !== undefined && authorValue.length !== tempFileName.length) {
          author = authorValue;
        } else {
          author = "";
        }
      } catch (error) {
        AppLogPut("执行导入文件名规则出错\n" + (error as Error).message, error as Error);
      }
    }
    if (isBlank(name)) {
      for (let p = 0; p < LocalBook.NAME_AUTHOR_PATTERNS.length; p++) {
        const pattern = LocalBook.NAME_AUTHOR_PATTERNS[p];
        const groups = findGroupValues(pattern, tempFileName);
        if (groups !== null) {
          name = groups[2];
          const group1 = groups[1];
          const group3 = groups[3];
          author = BookHelp.formatBookAuthor(group1 + group3);
          return new Pair<string, string>(name, author);
        }
      }
      name = BookHelp.formatBookName(tempFileName);
      const formattedAuthor = BookHelp.formatBookAuthor(replaceAllLiteral(tempFileName, name, ""));
      if (formattedAuthor.length !== tempFileName.length) {
        author = formattedAuthor;
      } else {
        author = "";
      }
    }
    return new Pair<string, string>(name, author);
  }

  deleteBook(book: Book, deleteOriginal: boolean): void {
    try {
      BookHelp.clearCache(book);
      const coverUrl = book.coverUrl;
      if (coverUrl !== null && coverUrl.length > 0) {
        this.deleteFile(coverUrl);
      }
      if (deleteOriginal) {
        this.deleteFile(book.bookUrl);
      }
    } catch (error) {
      // 上游 kotlin.runCatching { }：吞掉异常
    }
  }

  isOnBookShelf(fileName: string): boolean {
    return this.bookStore.hasFile(fileName);
  }

  //文件类书源 合并在线书籍信息 在线 > 本地
  mergeBook(localBook: Book, onLineBook: Book | null): Book {
    if (onLineBook === null) return localBook;
    localBook.name = isBlank(onLineBook.name) ? localBook.name : onLineBook.name;
    localBook.author = isBlank(onLineBook.author) ? localBook.author : onLineBook.author;
    localBook.coverUrl = onLineBook.coverUrl;
    localBook.intro =
      isNullOrBlank(onLineBook.intro) ? localBook.intro : onLineBook.intro;
    this.save(localBook);
    return localBook;
  }
}

/** 边界：替代 AppLog.put（日志出口由平台注入，见 golden harness） */
let appLogSink: (message: string, error: Error | null) => void =
  (_message: string, _error: Error | null): void => {};

export function setAppLogSink(sink: (message: string, error: Error | null) => void): void {
  appLogSink = sink;
}

function AppLogPut(message: string, error: Error | null): void {
  appLogSink(message, error);
}
