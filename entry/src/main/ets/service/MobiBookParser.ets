// 产品 BookParser 契约薄适配器（M-3 / #664 归位后；#345 接线新增）。
// 上游 MobiFile.kt 的 1:1 模型已落 model/localBook/MobiFile.ets；本文件只保留 AppModule/ImportService
// 的装配口（无参构造 + async BookParser），解析逻辑全部委托 MobiFile，不再另存一份实现。
import { Book } from '../data/entities/Book';
import { BookChapter } from '../data/entities/BookChapter';
import { BookParser } from './BookParser';
import { MobiFile } from '../model/localBook/MobiFile';
import { Logger } from '../utils/AppLog';

export class MobiBookParser implements BookParser {
  /** 上游 MobiFile.upBookInfo(book) */
  static upBookInfo(book: Book): void {
    MobiFile.upBookInfo(book);
  }

  /** 上游 MobiFile.getChapterList(book)：非 KF6/KF8（mobiBook 为 null）时 getChapterList 抛错，按契约归一成 [] */
  async parseChapters(book: Book): Promise<BookChapter[]> {
    try {
      return MobiFile.getChapterList(book);
    } catch (err) {
      Logger.warn('MOBI 章节解析失败: ' + book.name + ' ' + (err as Error).message);
      return [];
    }
  }

  /** 上游 MobiFile.getContent(book, chapter)：null（取不到）在本契约里表示成空串 */
  async loadChapterContent(book: Book, chapter: BookChapter): Promise<string> {
    try {
      const content: string | null = MobiFile.getContent(book, chapter);
      return content === null ? '' : content;
    } catch (err) {
      Logger.warn('MOBI 读正文失败: ' + book.name + ' #' + chapter.index.toString() + ' ' + (err as Error).message);
      return '';
    }
  }
}
