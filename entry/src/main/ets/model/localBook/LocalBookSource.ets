import { fileIo } from '@kit.CoreFileKit';
import { Book } from '../../data/entities/Book';
import { BookType } from '../../constant/BookType';
import { Logger } from '../../utils/AppLog';

const FILE_PREFIX: string = 'file://';

/**
 * 本地书源文件探针：把「这本书的源文件在不在」问清楚。
 *
 * 为什么需要它：备份恢复（help/storage/BookRestorePlanner + Backup）只带回 books / chapters
 * 两张表的行，**不带书籍文件**——文件在 filesDir/books/ 下，备份包里没有。此时上游 Kotlin 由
 * LocalBook.getChapterList 直接抛异常，详情页把 tocLoadFailed 置真；鸿蒙端的
 * TxtBookParser.parseChapters 把异常吞成「返回空数组」（service/TxtBookParser.ets:44-49），
 * 于是"文件缺失"与"目录为空"在 UI 上分不出来，只剩一句「未解析到章节，请返回书架重新导入」。
 *
 * 本类只回答存在性，不解析、不伪造正文/目录：真值只由 fileIo.statSync 给出。
 *
 * 判据与 AppModule.isLocalBook 逐字一致（origin 是 loc_book / webdav 前缀，或 type 带 local 位）。
 * 这里不复用 AppModule 是因为 model/ 不能反向依赖 di/（di 已经 import 了 model），会形成循环。
 */
export enum LocalSourceKind {
  /** 不是本地书：正文来自书源，没有"源文件"这回事 */
  NOT_LOCAL = 0,
  /** 本地书且源文件可读 */
  PRESENT = 1,
  /** 本地书但源文件读不到（备份恢复 / 文件被删 / 沙箱被清） */
  MISSING = 2
}

export class LocalBookSource {
  /** file:// 沙箱 URI → 绝对路径（与 service/TxtFileAdapter.pathOf 同一换算） */
  static pathOf(bookUrl: string): string {
    if (bookUrl.indexOf(FILE_PREFIX) === 0) {
      return bookUrl.substring(FILE_PREFIX.length);
    }
    return bookUrl;
  }

  /** 文件字节长度；读不到返回 -1（等价 java.io.File.length() 的不可用态） */
  static sizeOf(bookUrl: string): number {
    try {
      return fileIo.statSync(LocalBookSource.pathOf(bookUrl)).size;
    } catch (err) {
      return -1;
    }
  }

  /** 三态判定：在线 / 本地可读 / 本地文件缺失 */
  static kindOf(book: Book): LocalSourceKind {
    if (!LocalBookSource.isLocal(book)) {
      return LocalSourceKind.NOT_LOCAL;
    }
    if (LocalBookSource.sizeOf(book.bookUrl) <= 0) {
      Logger.warn('本地书源文件读不到: ' + book.bookUrl);
      return LocalSourceKind.MISSING;
    }
    return LocalSourceKind.PRESENT;
  }

  /** 与 AppModule.isLocalBook 同一判据 */
  static isLocal(book: Book): boolean {
    return book.origin === BookType.localTag || book.origin.startsWith(BookType.webDavTag) ||
      (book.type & BookType.local) > 0;
  }
}
