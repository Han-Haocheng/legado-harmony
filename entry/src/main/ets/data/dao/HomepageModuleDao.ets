import { HomepageModule } from '../entities/HomepageModule';

/**
 * HomepageModuleDao 存储契约 —— 上游 data/dao/HomepageModuleDao.kt（67 行，16 个成员）逐项复刻。
 *
 * 形态差异（沿用本端数据层约定，语义不动）：
 *  - Flow<List<T>> -> Promise<T[]>（一次性快照）；suspend -> async；
 *  - Map<String, Int> -> Map<string, number>（batchSetSortOrders 的参数）；
 *  - replaceAll 是 @Transaction 默认实现（deleteAll(); 非空则 upsertAll(modules)），
 *    接口只留契约，实现体顺序见注释。
 */
export interface HomepageModuleDao {
  /** 上游 @Query("SELECT * FROM homepage_modules WHERE isEnabled = 1 ORDER BY sortOrder ASC")；Flow 版本 */
  flowEnabled(): Promise<HomepageModule[]>;

  /** 上游 @Query("SELECT * FROM homepage_modules WHERE sourceUrl = :sourceUrl ORDER BY sortOrder ASC")；Flow 版本 */
  flowBySource(sourceUrl: string): Promise<HomepageModule[]>;

  /** 上游 @Query("SELECT * FROM homepage_modules WHERE id = :id")；返回 HomepageModule? */
  getById(id: string): Promise<HomepageModule | null>;

  /** 上游 @Insert(onConflict = OnConflictStrategy.REPLACE) fun upsertAll(modules: List<HomepageModule>) */
  upsertAll(modules: HomepageModule[]): Promise<void>;

  /** 上游 @Query("UPDATE homepage_modules SET isEnabled = :enabled WHERE id = :id") */
  setEnabled(id: string, enabled: boolean): Promise<void>;

  /** 上游 @Query("UPDATE homepage_modules SET sortOrder = :order WHERE id = :id") */
  setSortOrder(id: string, order: number): Promise<void>;

  /** 上游 @Transaction 默认实现：orders.forEach { (id, order) -> setSortOrder(id, order) } */
  batchSetSortOrders(orders: Map<string, number>): Promise<void>;

  /** 上游 @Query("UPDATE homepage_modules SET customSetTitle = :title WHERE id = :id") */
  setCustomSetTitle(id: string, title: string | null): Promise<void>;

  /** 上游 @Query("UPDATE homepage_modules SET customSetId = :setId WHERE id = :id") */
  setCustomSetId(id: string, setId: string | null): Promise<void>;

  /** 上游 @Query("DELETE FROM homepage_modules WHERE id = :id") */
  delete(id: string): Promise<void>;

  /** 上游 @Query("DELETE FROM homepage_modules WHERE customSetId = :setId") */
  deleteByCustomSetId(setId: string): Promise<void>;

  /** 上游 @Query("DELETE FROM homepage_modules WHERE sourceUrl = :sourceUrl AND isUserCreated = 0 AND id NOT IN (:currentIds)") */
  deleteStale(sourceUrl: string, currentIds: string[]): Promise<void>;

  /** 上游 @Query("SELECT * FROM homepage_modules ORDER BY sortOrder ASC")；Flow 版本 */
  flowAll(): Promise<HomepageModule[]>;

  /** 上游 @Query("SELECT * FROM homepage_modules ORDER BY sortOrder ASC")；同步版本 */
  getAll(): Promise<HomepageModule[]>;

  /** 上游 @Query("DELETE FROM homepage_modules") */
  deleteAll(): Promise<void>;

  /** 上游 @Transaction 默认实现：deleteAll()；modules 非空时 upsertAll(modules) */
  replaceAll(modules: HomepageModule[]): Promise<void>;
}
