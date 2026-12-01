import { HighlightRule } from '../entities/HighlightRule';

/**
 * HighlightRuleDao 存储契约 —— 上游 data/dao/HighlightRuleDao.kt（50 行，10 个成员）逐项复刻。
 *
 * 形态差异（沿用本端数据层约定，语义不动）：
 *  - Room 同步返回 -> Promise；方法名、参数名与上游一致；
 *  - 两个 @Transaction 默认实现（replaceAll / replaceGlobal）只保留契约，
 *    实现体顺序写在各方法注释里，由实现类照抄。
 */
export interface HighlightRuleDao {
  /** 上游 @Query("SELECT * FROM highlightRules ORDER BY position ASC") */
  getAll(): Promise<HighlightRule[]>;

  /** 上游 @Query("SELECT * FROM highlightRules WHERE enabled = 1 AND pattern != '' ORDER BY position ASC") */
  getEnabled(): Promise<HighlightRule[]>;

  /** 上游 @Insert(onConflict = OnConflictStrategy.REPLACE) fun insertAll(rules: List<HighlightRule>) */
  insertAll(rules: HighlightRule[]): Promise<void>;

  /** 上游 @Update fun update(rule: HighlightRule) */
  update(rule: HighlightRule): Promise<void>;

  /** 上游 @Delete fun delete(rule: HighlightRule) */
  delete(rule: HighlightRule): Promise<void>;

  /** 上游 @Query("DELETE FROM highlightRules") */
  deleteAll(): Promise<void>;

  /** 上游 @Query("DELETE FROM highlightRules WHERE configName IS NULL") */
  deleteGlobal(): Promise<void>;

  /** 上游 @Query("SELECT COUNT(*) FROM highlightRules") fun count(): Int */
  count(): Promise<number>;

  /** 上游 @Transaction 默认实现：deleteAll(); insertAll(rules) */
  replaceAll(rules: HighlightRule[]): Promise<void>;

  /** 上游 @Transaction 默认实现：deleteGlobal(); insertAll(rules) */
  replaceGlobal(rules: HighlightRule[]): Promise<void>;
}
