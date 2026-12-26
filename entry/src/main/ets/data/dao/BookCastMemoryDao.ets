import { BookCastMemory } from '../entities/BookCastMemory';

/**
 * BookCastMemoryDao 存储契约 —— 上游 data/dao/BookCastMemoryDao.kt（3 个方法）逐方法复刻。
 * 上游是 Room 的同步 / Flow 形态，本端统一 Promise；方法注释保留上游 @Query 原文。
 */
export interface BookCastMemoryDao {
  /** 上游 Query：SELECT * FROM book_cast_memory WHERE bookUrl = :bookUrl；返回 BookCastMemory? */
  get(bookUrl: string): Promise<BookCastMemory | null>;
  /** 上游 @Upsert fun upsert(memory: BookCastMemory) */
  upsert(memory: BookCastMemory): Promise<void>;
  /** 上游 Query：DELETE FROM book_cast_memory WHERE bookUrl = :bookUrl；返回 Unit */
  delete(bookUrl: string): Promise<void>;
}
