import { TagGroupRule } from '../entities/TagGroupRule';

/**
 * 标签分组规则仓储契约 —— 上游 app/src/main/java/io/legado/app/data/repository/TagGroupRuleRepository.kt（67 行）。
 * 唯一实现：TagGroupRuleRepositoryImpl.ets（docs/facts/reuse-index.json 族 repositoryImplSplit）。
 * 形态差异：Flow → Promise；vararg → 数组；Set<Long> → Set<number>。
 */
export interface TagGroupRuleRepository {
  /** 上游 fun flowAll(): Flow<List<TagGroupRule>> */
  flowAll(): Promise<TagGroupRule[]>;

  /** 上游 suspend fun getAll(): List<TagGroupRule> */
  getAll(): Promise<TagGroupRule[]>;

  /** 上游 suspend fun insert(vararg rule) */
  insert(rules: TagGroupRule[]): Promise<void>;

  /** 上游 suspend fun delete(vararg rule) */
  delete(rules: TagGroupRule[]): Promise<void>;

  /** 上游 suspend fun getByGroupName(groupName): TagGroupRule? */
  getByGroupName(groupName: string): Promise<TagGroupRule | null>;

  /** 上游 suspend fun update(vararg rule) */
  update(rules: TagGroupRule[]): Promise<void>;

  /** 上游 suspend fun findById(id): TagGroupRule? */
  findById(id: number): Promise<TagGroupRule | null>;

  /** 上游 suspend fun getByIds(ids: Set<Long>)：空集合提前返回（不查库） */
  getByIds(ids: Set<number>): Promise<TagGroupRule[]>;

  /** 上游 suspend fun deleteByIds(ids: Set<Long>)：空集合提前返回；先取出再删 */
  deleteByIds(ids: Set<number>): Promise<void>;

  /** 上游 suspend fun moveOrder(rules)：order 重排成 0 基下标后整批 update */
  moveOrder(rules: TagGroupRule[]): Promise<void>;

  /** 上游 fun getMaxOrder(): Int（dao.maxOrder） */
  getMaxOrder(): Promise<number>;
}
