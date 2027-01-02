// 边界替身：model/webBook/WebBook（CacheBookService 目录为空时加载详情/目录）。
import { record } from './probe';

export class WebBook {
  static infoBehavior = 'ok';
  static chapterBehavior = 'ok';
  static chapters: any[] = [];

  static reset(): void {
    WebBook.infoBehavior = 'ok';
    WebBook.chapterBehavior = 'ok';
    WebBook.chapters = [];
  }

  static async getBookInfoAwait(bookSource: any, book: any, canReName: boolean = true): Promise<any> {
    record('webBook.info:' + book.bookUrl);
    if (WebBook.infoBehavior !== 'ok') {
      throw new Error('info boom');
    }
    return book;
  }

  static async getChapterListAwait(bookSource: any, book: any, runPerJs: boolean = false): Promise<any[]> {
    record('webBook.chapters:' + book.bookUrl);
    if (WebBook.chapterBehavior !== 'ok') {
      throw new Error('chapters boom');
    }
    return WebBook.chapters;
  }
}
