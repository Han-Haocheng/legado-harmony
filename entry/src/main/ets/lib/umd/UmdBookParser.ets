// 产品 BookParser 契约薄适配器（M-3 / #664 归位后）。
// 上游 UmdFile.kt 的 1:1 模型已落 model/localBook/UmdFile.ets；本文件只保留 AppModule/ImportService
// 的装配口（无参构造 + async BookParser），解析逻辑全部委托 UmdFile，不再另存一份实现。
import { Book } from '../../data/entities/Book';
import { BookChapter } from '../../data/entities/BookChapter';
import { BookParser } from '../../service/BookParser';
import { LocalBook } from '../../model/localBook/LocalBook';
import { UmdFile } from '../../model/localBook/UmdFile';
import { Logger } from '../../utils/AppLog';

export class UmdBookParser implements BookParser {
  /** 缓存目录注入点（AppModule 无参构造约定）：归一到 LocalBook 的封面根目录 */
  static setCacheRoot(dir: string): void {
    LocalBook.setCacheRoot(dir);
  }

  /** 上游 UmdFile.upBookInfo(book) */
  static upBookInfo(book: Book): void {
    UmdFile.upBookInfo(book);
  }

  /** 上游 UmdFile.getChapterList(book) */
  async parseChapters(book: Book): Promise<BookChapter[]> {
    try {
      return UmdFile.getChapterList(book);
    } catch (err) {
      Logger.warn('UMD 章节解析失败: ' + book.name + ' ' + (err as Error).message);
      return [];
    }
  }

  /** 上游 UmdFile.getContent(book, chapter)：null（取不到）在本契约里表示成空串 */
  async loadChapterContent(book: Book, chapter: BookChapter): Promise<string> {
    try {
      const content: string | null = UmdFile.getContent(book, chapter);
      return content === null ? '' : content;
    } catch (err) {
      Logger.warn('UMD 读正文失败: ' + book.name + ' #' + chapter.index.toString() + ' ' + (err as Error).message);
      return '';
    }
  }
}
