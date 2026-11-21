import { BookContentProcess } from '../entities/BookContentProcess';

/**
 * BookContentProcessDao 存储契约 —— 上游 data/dao/BookContentProcessDao.kt（8 个方法）逐方法复刻。
 * 上游是 Room 的同步 / Flow 形态，本端统一 Promise；方法注释保留上游 @Query 原文。
 */
export interface BookContentProcessDao {
  /** 上游 Query：select * from book_content_processes where id = :id；返回 BookContentProcess? */
  getById(id: string): Promise<BookContentProcess | null>;
  /** 上游 Query： select * from book_content_processes where bookUrl = :bookUrl and (:chapterIndex is null or chapterIndex is null or chapterIndex = :chapterIndex) and status != ${BookContentProcess.STATUS_DELETED} order by sortOrder, createdAt ；返回 List<BookContentProcess> */
  getForChapter(bookUrl: string, chapterIndex: number): Promise<BookContentProcess[]>;
  /** 上游 Query： select * from book_content_processes where bookUrl = :bookUrl and (:chapterIndex is null or chapterIndex is null or chapterIndex = :chapterIndex) and status != ${BookContentProcess.STATUS_DELETED} order by sortOrder, createdAt ；返回 List<BookContentProcess> */
  getForChapterSync(bookUrl: string, chapterIndex: number): Promise<BookContentProcess[]>;
  /** 上游 Query： select * from book_content_processes where bookUrl = :bookUrl and (:chapterIndex is null or chapterIndex is null or chapterIndex = :chapterIndex) and status != ${BookContentProcess.STATUS_DELETED} order by sortOrder, createdAt ；返回 Flow<List<BookContentProcess>> */
  flowForChapter(bookUrl: string, chapterIndex: number): Promise<BookContentProcess[]>;
  /** 上游 Query：select coalesce(max(sortOrder), 0) from book_content_processes where bookUrl = :bookUrl；返回 Int */
  maxOrder(bookUrl: string): Promise<number>;
  /** 上游 Insert；返回 Unit */
  upsert(process: BookContentProcess): Promise<void>;
  /** 上游 Query：update book_content_processes set enabled = :enabled, updatedAt = :updatedAt where id = :id；返回 Unit */
  setEnabled(id: string, enabled: boolean, updatedAt: number): Promise<void>;
  /** 上游 Query：update book_content_processes set status = ${BookContentProcess.STATUS_DELETED}, updatedAt = :updatedAt where id = :id；返回 Unit */
  markDeleted(id: string, updatedAt: number): Promise<void>;
}
