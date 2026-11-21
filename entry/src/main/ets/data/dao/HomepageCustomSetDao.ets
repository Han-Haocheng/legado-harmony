import { HomepageCustomSet } from '../entities/HomepageCustomSet';

/**
 * HomepageCustomSetDao 存储契约 —— 上游 data/dao/HomepageCustomSetDao.kt（9 个方法）逐方法复刻。
 * 上游是 Room 的同步 / Flow 形态，本端统一 Promise；方法注释保留上游 @Query 原文。
 */
export interface HomepageCustomSetDao {
  /** 上游 Query：SELECT * FROM homepage_custom_sets ORDER BY sortOrder ASC；返回 Flow<List<HomepageCustomSet>> */
  flowAll(): Promise<HomepageCustomSet[]>;
  /** 上游 Query：SELECT * FROM homepage_custom_sets WHERE id = :id；返回 HomepageCustomSet? */
  getById(id: string): Promise<HomepageCustomSet | null>;
  /** 上游 Insert；返回 Unit */
  upsert(customSet: HomepageCustomSet): Promise<void>;
  /** 上游 Query：UPDATE homepage_custom_sets SET name = :name WHERE id = :id；返回 Unit */
  rename(id: string, name: string): Promise<void>;
  /** 上游 Query：UPDATE homepage_custom_sets SET sortOrder = :order WHERE id = :id；返回 Unit */
  setSortOrder(id: string, order: number): Promise<void>;
  /** 上游 Query：DELETE FROM homepage_custom_sets WHERE id = :id；返回 Unit */
  delete(id: string): Promise<void>;
  /** 上游 Query：SELECT * FROM homepage_custom_sets ORDER BY sortOrder ASC；返回 List<HomepageCustomSet> */
  getAll(): Promise<HomepageCustomSet[]>;
  /** 上游 Query：DELETE FROM homepage_custom_sets；返回 Unit */
  deleteAll(): Promise<void>;
  /** 上游 Insert；返回 Unit */
  insertAll(sets: HomepageCustomSet[]): Promise<void>;
}
