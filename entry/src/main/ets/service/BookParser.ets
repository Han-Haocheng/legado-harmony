import { Book } from '../data/entities/Book';
import { BookChapter } from '../data/entities/BookChapter';

/**
 * 书籍解析契约：解析目录 + 读取章节正文。
 * 实现：service/TxtBookParser.ets、service/EpubBookParser.ets。
 */
export interface BookParser {
  /** 解析出完整章节目录，不写入数据库 */
  parseChapters(book: Book): Promise<BookChapter[]>;

  /** 读取单章正文（纯文本，已去掉 HTML 标签） */
  loadChapterContent(book: Book, chapter: BookChapter): Promise<string>;
}
