import { TxtTocRule } from '../entities/TxtTocRule';

/**
 * TXT 目录规则仓储契约 —— 上游 app/src/main/java/io/legado/app/data/repository/TxtTocRuleRepository.kt（56 行）。
 * 唯一实现：TxtTocRuleRepositoryImpl.ets（docs/facts/reuse-index.json 族 repositoryImplSplit）。
 * 形态差异：Flow → Promise；vararg → 数组；Collection<Long> → number[]。
 */
export interface TxtTocRuleRepository {
  /** 上游 fun flowAll(): Flow<List<TxtTocRule>>（dao.observeAll） */
  flowAll(): Promise<TxtTocRule[]>;

  /** 上游 fun flowSearch(key): Flow<List<TxtTocRule>> */
  flowSearch(key: string): Promise<TxtTocRule[]>;

  /** 上游 suspend fun insert(vararg rules) */
  insert(rules: TxtTocRule[]): Promise<void>;

  /** 上游 suspend fun update(vararg rules) */
  update(rules: TxtTocRule[]): Promise<void>;

  /** 上游 suspend fun delete(vararg rules) */
  delete(rules: TxtTocRule[]): Promise<void>;

  /** 上游 suspend fun findById(id): TxtTocRule? */
  findById(id: number): Promise<TxtTocRule | null>;

  /** 上游 suspend fun deleteByIds(ids: Collection<Long>) */
  deleteByIds(ids: number[]): Promise<void>;

  /** 上游 suspend fun enableByIds(ids: Collection<Long>, enable: Boolean) */
  enableByIds(ids: number[], enable: boolean): Promise<void>;

  /** 上游 suspend fun saveOrder(rules)：serialNumber = 下标 + 1 后整批 update */
  saveOrder(rules: TxtTocRule[]): Promise<void>;

  /** 上游 fun all(): List<TxtTocRule>（dao.all） */
  all(): Promise<TxtTocRule[]>;

  /** 上游 fun enabled(): List<TxtTocRule>（dao.enabled） */
  enabled(): Promise<TxtTocRule[]>;

  /** 上游 fun count(): Int（dao.count） */
  count(): Promise<number>;
}
