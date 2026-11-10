import { Book } from '../entities/Book';

/**
 * 书籍存储契约。实现见 data/BookRepositoryImpl.ets。
 */
export interface BookRepository {
  insert(book: Book): Promise<number>;

  update(book: Book): Promise<void>;

  delete(bookUrl: string): Promise<void>;

  queryAll(): Promise<Book[]>;

  queryByUrl(bookUrl: string): Promise<Book | null>;

  /** 累加阅读时长（毫秒） */
  addReadTime(bookUrl: string, millis: number): Promise<void>;

  updateProgress(bookUrl: string, chapterIndex: number, chapterPos: number): Promise<void>;
}
