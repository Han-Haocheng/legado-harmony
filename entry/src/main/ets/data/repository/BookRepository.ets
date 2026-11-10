import { Book } from '../entities/Book';

/**
 * 书籍存储契约（上游 data/repository/BookRepository.kt）。实现见 data/BookRepositoryImpl.ets。
 *
 * 方法名对齐上游：getAll / getBook / insert / update / delete / upReadProgress。
 */
export interface BookRepository {
  insert(book: Book): Promise<number>;

  update(book: Book): Promise<void>;

  delete(bookUrl: string): Promise<void>;

  getAll(): Promise<Book[]>;

  getBook(bookUrl: string): Promise<Book | null>;

  /** 累加阅读时长（毫秒） */
  addReadTime(bookUrl: string, millis: number): Promise<void>;

  upReadProgress(bookUrl: string, chapterIndex: number, chapterPos: number): Promise<void>;
}
