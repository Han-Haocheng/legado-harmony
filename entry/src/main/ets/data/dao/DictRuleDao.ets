import { DictRule } from '../entities/DictRule';

/**
 * DictRuleDao 存储契约 —— 上游 data/dao/DictRuleDao.kt（58 行，13 个成员）逐项复刻。
 *
 * 形态差异（沿用本端数据层约定，语义不动）：
 *  - @get:Query 属性（all / enabled）在本端是同名方法；
 *  - Flow<List<T>> / sync List<T> -> Promise<T[]>；suspend -> async；
 *  - vararg -> 数组；Set<String> 原样保留；
 *  - replacePrimaryKey 是 @Transaction 默认实现（deleteByName(oldName); insert(rule)），
 *    接口只留契约，实现体顺序见注释。
 */
export interface DictRuleDao {
  /** 上游 @get:Query("select * from dictRules order by sortNumber") val all: List<DictRule>（属性） */
  all(): Promise<DictRule[]>;

  /** 上游 @get:Query("select * from dictRules where enabled = 1 order by sortNumber") val enabled（属性） */
  enabled(): Promise<DictRule[]>;

  /** 上游 @Query("select * from dictRules order by sortNumber")；Flow 版本 */
  flowAll(): Promise<DictRule[]>;

  /** 上游 @Query("select * from dictRules where name LIKE '%' || :key || '%' order by sortNumber")；Flow 版本 */
  flowSearch(key: string): Promise<DictRule[]>;

  /** 上游 @Query("select * from dictRules where name = :name")；返回 DictRule? */
  getByName(name: string): Promise<DictRule | null>;

  /** 上游 @Query("SELECT * FROM dictRules WHERE name IN (:names)") */
  getByNames(names: Set<string>): Promise<DictRule[]>;

  /** 上游 @Insert(onConflict = OnConflictStrategy.REPLACE) fun insert(vararg dictRule: DictRule) */
  insert(dictRule: DictRule[]): Promise<void>;

  /** 上游 @Update fun update(vararg dictRule: DictRule) */
  update(dictRule: DictRule[]): Promise<void>;

  /** 上游 @Delete fun delete(vararg dictRule: DictRule) */
  delete(dictRule: DictRule[]): Promise<void>;

  /** 上游 @Query("UPDATE dictRules SET enabled = :enabled WHERE name IN (:names)") */
  updateEnabled(names: Set<string>, enabled: boolean): Promise<void>;

  /** 上游 @Query("DELETE FROM dictRules WHERE name IN (:names)") */
  deleteByIds(names: Set<string>): Promise<void>;

  /** 上游 @Query("DELETE FROM dictRules WHERE name = :name") */
  deleteByName(name: string): Promise<void>;

  /** 上游 @Transaction 默认实现：deleteByName(oldName); insert(rule) */
  replacePrimaryKey(oldName: string, rule: DictRule): Promise<void>;
}
