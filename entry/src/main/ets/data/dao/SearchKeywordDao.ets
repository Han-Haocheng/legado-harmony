import { SearchKeyword } from '../entities/SearchKeyword';

/**
 * SearchKeywordDao 存储契约 —— 上游 data/dao/SearchKeywordDao.kt（8 个方法）逐方法复刻。
 * 上游是 Room 的同步 / Flow 形态，本端统一 Promise；方法注释保留上游 @Query 原文。
 */
export interface SearchKeywordDao {
  /** 上游 Query：SELECT * FROM search_keywords ORDER BY usage DESC；返回 Flow<List<SearchKeyword>> */
  flowByUsage(): Promise<SearchKeyword[]>;
  /** 上游 Query：SELECT * FROM search_keywords ORDER BY lastUseTime DESC；返回 Flow<List<SearchKeyword>> */
  flowByTime(): Promise<SearchKeyword[]>;
  /** 上游 Query：SELECT * FROM search_keywords where word like '%'||:key||'%' ORDER BY usage DESC；返回 Flow<List<SearchKeyword>> */
  flowSearch(key: string): Promise<SearchKeyword[]>;
  /** 上游 Query：select * from search_keywords where word = :key；返回 SearchKeyword? */
  get(key: string): Promise<SearchKeyword | null>;
  /** 上游 Insert；返回 Unit */
  insert(keywords: SearchKeyword): Promise<void>;
  /** 上游 Update；返回 Unit */
  update(keywords: SearchKeyword): Promise<void>;
  /** 上游 Delete；返回 Unit */
  delete(keywords: SearchKeyword): Promise<void>;
  /** 上游 Query：DELETE FROM search_keywords；返回 Unit */
  deleteAll(): Promise<void>;
}
