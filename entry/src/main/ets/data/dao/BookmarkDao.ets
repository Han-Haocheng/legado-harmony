import { Bookmark } from '../entities/Bookmark';

/**
 * 书签存储契约 —— 上游 data/dao/BookmarkDao.kt 的方法面（按本仓消费方法收敛）。
 * 实现：data/BookmarkDaoImpl.ets。
 *
 * 排序口径与上游 @Query 一致：bookName → bookAuthor → chapterIndex → chapterPos。
 * 上游按「书名+作者」定位一本书（换源后书签跟随），book_url 只是冗余存储列。
 */
export interface BookmarkDao {
  /** 上游 flowAll(): Flow<List<Bookmark>>（本端一次性快照） */
  flowAll(): Promise<Bookmark[]>;

  /** 清空（恢复备份用；上游 deleteAll()） */
  deleteAll(): Promise<void>;

  /** 上游 getByBook(bookName, bookAuthor)：某本书的全部书签，按章节升序 */
  getByBook(bookName: string, bookAuthor: string): Promise<Bookmark[]>;

  /** 是否已在同一章节的同一位置加过书签（按 bookUrl 定位；上游无该方法，本端阅读页在用） */
  exists(bookUrl: string, chapterIndex: number, chapterPos: number): Promise<boolean>;

  /** 上游 insert(vararg bookmark)（本端单条，调用方自行循环） */
  insert(bookmark: Bookmark): Promise<void>;

  /** 上游 delete(vararg bookmark)（按主键 time） */
  delete(time: number): Promise<void>;

  /** 按 bookUrl 清书签（上游 @Query delete ... where bookUrl） */
  deleteByBook(bookUrl: string): Promise<void>;

  /** 上游 getByChapterRange(bookName, bookAuthor, chapterIndex, startPos, endPos)：区间含头不含尾 */
  getByChapterRange(bookName: string, bookAuthor: string, chapterIndex: number,
    startPos: number, endPos: number): Promise<Bookmark[]>;
}
