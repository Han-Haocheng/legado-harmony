import { BookChapter } from '../model/BookChapter';

/**
 * 章节存储契约。实现见 data/ChapterRepositoryImpl.ets。
 */
export interface ChapterRepository {
  /** 覆盖式写入整本书的章节目录 */
  replaceAll(bookUrl: string, chapters: BookChapter[]): Promise<void>;

  queryAll(bookUrl: string): Promise<BookChapter[]>;

  queryByIndex(bookUrl: string, index: number): Promise<BookChapter | null>;

  deleteByBook(bookUrl: string): Promise<void>;
}
