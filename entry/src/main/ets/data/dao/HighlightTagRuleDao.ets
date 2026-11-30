import { HighlightTagRule } from '../entities/HighlightTagRule';

/**
 * HighlightTagRuleDao 存储契约 —— 上游 data/dao/HighlightTagRuleDao.kt（49 行，10 个成员）逐项复刻。
 *
 * 形态差异（沿用本端数据层约定，语义不动）：
 *  - Flow<List<T>> / sync List<T> -> Promise<T[]>；suspend -> async；
 *  - vararg rules: HighlightTagRule -> rules: HighlightTagRule[]；
 *  - 上游 replaceAll 是 @Transaction 默认实现（deleteAll(); 非空则 insert(*rules)），
 *    本端接口只声明契约，实现体的顺序写在注释里，由实现类照抄。
 */
export interface HighlightTagRuleDao {
  /** 上游 @Query("SELECT * FROM highlight_tag_rules ORDER BY `order` ASC")；Flow 版本 */
  flowAll(): Promise<HighlightTagRule[]>;

  /** 上游 @Query("SELECT * FROM highlight_tag_rules WHERE id = :id")；返回 HighlightTagRule? */
  getById(id: number): Promise<HighlightTagRule | null>;

  /** 上游 @Query("SELECT * FROM highlight_tag_rules WHERE id IN (:ids)") */
  getByIds(ids: Set<number>): Promise<HighlightTagRule[]>;

  /** 上游 @Query("SELECT * FROM highlight_tag_rules WHERE enabled = 1 ORDER BY `order` ASC") */
  getEnabled(): Promise<HighlightTagRule[]>;

  /** 上游 @Insert(onConflict = OnConflictStrategy.REPLACE) fun insert(vararg rules: HighlightTagRule) */
  insert(rules: HighlightTagRule[]): Promise<void>;

  /** 上游 @Update fun update(vararg rules: HighlightTagRule) */
  update(rules: HighlightTagRule[]): Promise<void>;

  /** 上游 @Delete fun delete(vararg rules: HighlightTagRule) */
  delete(rules: HighlightTagRule[]): Promise<void>;

  /** 上游 @Query("DELETE FROM highlight_tag_rules") */
  deleteAll(): Promise<void>;

  /** 上游 @Query("SELECT * FROM highlight_tag_rules ORDER BY `order` ASC")；同步版本 */
  getAll(): Promise<HighlightTagRule[]>;

  /** 上游 @Transaction 默认实现：deleteAll()；rules 非空时 insert(*rules.toTypedArray()) */
  replaceAll(rules: HighlightTagRule[]): Promise<void>;
}
