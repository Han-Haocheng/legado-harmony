// 上游 app/src/main/java/io/legado/app/model/localBook/UmdFile.kt（122 行）1:1 转写。
//
// 结构：上游 `class UmdFile(var book: Book)` + `companion object : BaseLocalBookParse`。
// ArkTS 没有 companion object：companion 的四个静态方法直接写成 UmdFile 的 static 方法
// （getChapterList / getContent / getImage / upBookInfo），单例缓存字段 uFile 同为 static。
//
// 平台替身（B 档，登记见 cases/model-m3-localbook/README.md 与 PR 正文）：
//   1) me.ag2s.umdlib（UmdReader/UmdBook/UmdChapters/UmdHeader/UmdCover）-> 本地 lib/umd（UmdStore + UmdZlib）。
//      UmdReader.read 吃 number[]（本端 UmdStore 的读方向口径），LocalBook.getBookInputStream 同口径一次性读出。
//   2) java.io.InputStream -> 本端无流类型：getImage 返回 Promise<Uint8Array | null>（见 BaseLocalBookParse.ets）。
//   3) FileUtils.writeBytes + File.exists -> 产品 canonical utils/FileUtils.ets#writeBytes + fileIo.accessSync。
//   4) LocalBook.getBookInputStream / getCoverPath -> model/localBook/LocalBook.ets 的同名静态替身
//      （文件一次性读 / cacheRoot/covers/<md5Encode16>.jpg）。
//   5) DebugLog.d(javaClass.name, chapter.url) 调试日志不搬（日志内容允许差异）。
//   6) 异常处理细节：上游 readUmd 不捕获（getBookInputStream 抛错会向上冒）；本端在 readUmd 内捕获并
//      记 warn 返回 null，落进上游既有的 umdBook == null 分支（intro = 书籍导入异常），与既有产品行为一致。
import { fileIo } from '@kit.CoreFileKit';
import { Book } from '../../data/entities/Book';
import { BookChapter } from '../../data/entities/BookChapter';
import { Logger } from '../../utils/AppLog';
import { FileUtils } from '../../utils/FileUtils';
import { UmdBook, UmdChapters, UmdCover, UmdHeader, UmdReader } from '../../lib/umd/UmdStore';
import { UmdZlibInflater } from '../../lib/umd/UmdZlib';
import { LocalBook } from './LocalBook';

export class UmdFile {
  private static uFile: UmdFile | null = null;
  private static readonly inflater: UmdZlibInflater = new UmdZlibInflater();

  book: Book;
  private umdBookField: UmdBook | null = null;

  constructor(book: Book) {
    this.book = book;
    this.upBookCover(true);
  }

  private static getUFile(book: Book): UmdFile {
    if (UmdFile.uFile === null || UmdFile.uFile.book.bookUrl !== book.bookUrl) {
      UmdFile.uFile = new UmdFile(book);
      return UmdFile.uFile;
    }
    UmdFile.uFile.book = book;
    return UmdFile.uFile;
  }

  static getChapterList(book: Book): BookChapter[] {
    return UmdFile.getUFile(book).getChapterList();
  }

  static getContent(book: Book, chapter: BookChapter): string | null {
    return UmdFile.getUFile(book).getContent(chapter);
  }

  static getImage(book: Book, href: string): Promise<Uint8Array | null> {
    return Promise.resolve(UmdFile.getUFile(book).getImage(href));
  }

  static upBookInfo(book: Book): void {
    UmdFile.getUFile(book).upBookInfo();
  }

  /** 上游 `private var umdBook: UmdBook? get() { if (field != null) return field; field = readUmd(); return field }` */
  private get umdBook(): UmdBook | null {
    if (this.umdBookField !== null) {
      return this.umdBookField;
    }
    this.umdBookField = this.readUmd();
    return this.umdBookField;
  }

  private readUmd(): UmdBook | null {
    try {
      const input: number[] = LocalBook.getBookInputStream(this.book);
      return new UmdReader(UmdFile.inflater).read(input);
    } catch (err) {
      Logger.warn('UMD 解析失败: ' + this.book.name + ' ' + (err as Error).message);
      return null;
    }
  }

  private upBookCover(fastCheck: boolean = false): void {
    try {
      const parsed: UmdBook | null = this.umdBook;
      if (parsed !== null) {
        if (this.book.coverUrl === null || this.book.coverUrl.length === 0) {
          this.book.coverUrl = LocalBook.getCoverPath(this.book);
        }
        const coverUrl: string | null = this.book.coverUrl;
        if (fastCheck && coverUrl !== null && coverUrl.length > 0 && fileIo.accessSync(coverUrl)) {
          return;
        }
        const cover: UmdCover = parsed.getCover();
        const coverData: number[] | null = cover.getCoverData();
        if (coverUrl !== null && coverUrl.length > 0 && coverData !== null) {
          const data: Uint8Array = new Uint8Array(coverData.length);
          for (let i = 0; i < coverData.length; i++) {
            data[i] = coverData[i] & 0xff;
          }
          FileUtils.writeBytes(coverUrl, data);
        }
      }
    } catch (err) {
      Logger.warn('UMD 封面写入失败: ' + (err as Error).message);
    }
  }

  private upBookInfo(): void {
    if (this.umdBook === null) {
      UmdFile.uFile = null;
      this.book.intro = '书籍导入异常';
    } else {
      this.upBookCover();
      const hd: UmdHeader = this.umdBook.getHeader();
      const title: string | null = hd.getTitle();
      if (title !== null) {
        this.book.name = title;
      }
      const author: string | null = hd.getAuthor();
      if (author !== null) {
        this.book.author = author;
      }
      const kind: string | null = hd.getBookType();
      if (kind !== null) {
        this.book.kind = kind;
      }
    }
  }

  private getContent(chapter: BookChapter): string | null {
    const parsed: UmdBook | null = this.umdBook;
    if (parsed === null) {
      return null;
    }
    return parsed.getChapters().getContentString(chapter.index);
  }

  private getChapterList(): BookChapter[] {
    const chapterList: BookChapter[] = [];
    const parsed: UmdBook | null = this.umdBook;
    if (parsed === null) {
      return chapterList;
    }
    const chapters: UmdChapters = parsed.getChapters();
    const titles: number[][] = chapters.getTitles();
    for (let index = 0; index < titles.length; index++) {
      const title: string = chapters.getTitle(index);
      const chapter: BookChapter = new BookChapter();
      chapter.title = title;
      chapter.index = index;
      chapter.bookUrl = this.book.bookUrl;
      chapter.url = index.toString();
      chapterList.push(chapter);
    }
    return chapterList;
  }

  private getImage(href: string): Uint8Array | null {
    // 上游 getImage(href): InputStream? 恒 null（参数标注 UNUSED_PARAMETER）
    return null;
  }
}
