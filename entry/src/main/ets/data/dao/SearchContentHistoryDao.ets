import { SearchContentHistory } from '../entities/SearchContentHistory';

/**
 * SearchContentHistoryDao 存储契约 —— 上游 data/dao/SearchContentHistoryDao.kt 的 7 个方法逐个对应。
 * 实现见 data/SearchContentHistoryDaoImpl.ets。
 *
 * 本文件原先是上一批的「同步最小集」（void / 同步返回值，也没有实现文件），本批按上游收敛成
 * Promise 形态，并把上游两条 Flow 查询（getAll / getByBook）补上：本端统一 Promise，
 * 调用方按「一次性取快照」使用。
 */
export interface SearchContentHistoryDao {
  /** 上游 getAll(): Flow<List<SearchContentHistory>>，time DESC */
  getAll(): Promise<SearchContentHistory[]>;

  /** 上游 getByBook(bookName, bookAuthor)，time DESC */
  getByBook(bookName: string, bookAuthor: string): Promise<SearchContentHistory[]>;

  /** 上游 @Insert(onConflict = REPLACE) */
  insert(history: SearchContentHistory): Promise<void>;

  /** 上游 delete(id) */
  delete(id: number): Promise<void>;

  /** 上游 deleteByBook(bookName, bookAuthor) */
  deleteByBook(bookName: string, bookAuthor: string): Promise<void>;

  /** 上游 deleteAll() */
  deleteAll(): Promise<void>;

  /** 上游 get(bookName, bookAuthor, query)；query 是 SQL 关键字列，必须反引号 */
  get(bookName: string, bookAuthor: string, query: string): Promise<SearchContentHistory | null>;
}
