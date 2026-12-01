import { TagGroupRule } from '../entities/TagGroupRule';

/**
 * TagGroupRuleDao 存储契约 —— 上游 data/dao/TagGroupRuleDao.kt（52 行，11 个成员）逐项复刻。
 *
 * 形态差异（沿用本端数据层约定，语义不动）：
 *  - Flow<List<T>> / sync List<T> -> Promise<T[]>；suspend -> async；
 *  - vararg rule: TagGroupRule -> rule: TagGroupRule[]；
 *  - 上游属性 @get:Query val maxOrder: Int 在本端是同名方法；
 *  - replaceAll 是 @Transaction 默认实现，契约保留、实现体顺序见注释。
 */
export interface TagGroupRuleDao {
  /** 上游 @Query("SELECT * FROM tag_group_rules ORDER BY `order`")；Flow 版本 */
  flowAll(): Promise<TagGroupRule[]>;

  /** 上游 @Query("SELECT * FROM tag_group_rules ORDER BY `order` ASC") */
  getAll(): Promise<TagGroupRule[]>;

  /** 上游 @Query("SELECT * FROM tag_group_rules WHERE id = :id")；返回 TagGroupRule? */
  getById(id: number): Promise<TagGroupRule | null>;

  /** 上游 @Query("SELECT * FROM tag_group_rules WHERE id IN (:ids)") */
  getByIds(ids: Set<number>): Promise<TagGroupRule[]>;

  /** 上游 @Insert(onConflict = OnConflictStrategy.REPLACE) fun insert(vararg rule: TagGroupRule) */
  insert(rule: TagGroupRule[]): Promise<void>;

  /** 上游 @Update fun update(vararg rule: TagGroupRule) */
  update(rule: TagGroupRule[]): Promise<void>;

  /** 上游 @Delete fun delete(vararg rule: TagGroupRule) */
  delete(rule: TagGroupRule[]): Promise<void>;

  /** 上游 @Query("SELECT * FROM tag_group_rules WHERE groupName = :groupName LIMIT 1") */
  getByGroupName(groupName: string): Promise<TagGroupRule | null>;

  /** 上游 @get:Query("SELECT COALESCE(MAX(`order`), -1) FROM tag_group_rules") val maxOrder: Int（属性） */
  maxOrder(): Promise<number>;

  /** 上游 @Query("DELETE FROM tag_group_rules") */
  deleteAll(): Promise<void>;

  /** 上游 @Transaction 默认实现：deleteAll()；rules 非空时 insert(*rules.toTypedArray()) */
  replaceAll(rules: TagGroupRule[]): Promise<void>;
}
