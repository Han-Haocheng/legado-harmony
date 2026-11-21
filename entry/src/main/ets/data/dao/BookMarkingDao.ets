import { BookMarking } from '../entities/BookMarking';

/**
 * 划线笔记存储契约 —— 上游 data/dao/BookMarkingDao.kt 逐方法复刻（表 book_marks）。
 * 实现见 data/BookMarkingDaoImpl.ets。
 *
 * 形态差异（统一口径，同其它 DAO）：上游是同步 / Flow，本端一律 Promise；
 * 上游的属性 val all 在本端写成 getAll()。
 */
export interface BookMarkingDao {
  /** 上游 val all：全部划线，按 书名/作者/章序/创建时间 排序（collate localized 在 SQLite 里是 no-op，照抄） */
  getAll(): Promise<BookMarking[]>;

  /** 上游 flowAll() */
  flowAll(): Promise<BookMarking[]>;

  /**
   * 上游 getForChapterSync(bookUrl, chapterIndex?)：按创建时的源查。
   * chapterIndex 传 null 表示「不按章过滤」——上游 SQL 里 (:chapterIndex is null or ...)。
   */
  getForChapterSync(bookUrl: string, chapterIndex: number | null): Promise<BookMarking[]>;

  /** 上游 getByBook(bookName, bookAuthor, chapterIndex?)：按书名+作者跨源查 */
  getByBook(bookName: string, bookAuthor: string, chapterIndex: number | null): Promise<BookMarking[]>;

  /** 上游 flowByBook(bookName, bookAuthor) */
  flowByBook(bookName: string, bookAuthor: string): Promise<BookMarking[]>;

  /** 上游 getById(id) */
  getById(id: string): Promise<BookMarking | null>;

  /** 上游 insert(vararg) 的单条等价（OnConflictStrategy.REPLACE） */
  insert(marking: BookMarking): Promise<void>;

  /** 上游 vararg 的批量等价（备份恢复用，同 id 覆盖） */
  insertAll(markings: BookMarking[]): Promise<void>;

  /** 上游 upsert(bookMarking) */
  upsert(marking: BookMarking): Promise<void>;

  /** 上游 setEnabled(id, enabled, updatedAt) */
  setEnabled(id: string, enabled: boolean, updatedAt: number): Promise<void>;

  /** 上游 delete(id) */
  delete(id: string): Promise<void>;
}
