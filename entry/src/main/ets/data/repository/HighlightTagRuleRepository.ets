import { HighlightTagRule } from '../entities/HighlightTagRule';

/**
 * 高亮标签规则仓储契约 —— 上游 app/src/main/java/io/legado/app/data/repository/HighlightTagRuleRepository.kt（75 行）。
 * 唯一实现：HighlightTagRuleRepositoryImpl.ets（docs/facts/reuse-index.json 族 repositoryImplSplit）。
 * 1:1 口径：10 个方法名与语义一致；批量三兄弟（enableByIds/disableByIds/deleteByIds）与上游同序：
 * 先按 ids 查、再整体 update/delete，空集短路。
 * 形态差异（唯一允许）：上游 appDb 直连 → 构造注入 DAO；Flow → Promise 一次性快照；vararg → 数组。
 */
export interface HighlightTagRuleRepository {
  /** 上游 fun flowAll(): Flow<List<HighlightTagRule>> */
  flowAll(): Promise<HighlightTagRule[]>;

  /** 上游 suspend fun getEnabled(): List<HighlightTagRule> */
  getEnabled(): Promise<HighlightTagRule[]>;

  /** 上游 suspend fun insert(vararg rule) */
  insert(rule: HighlightTagRule[]): Promise<void>;

  /** 上游 suspend fun delete(vararg rule) */
  delete(rule: HighlightTagRule[]): Promise<void>;

  /** 上游 suspend fun update(vararg rule) */
  update(rule: HighlightTagRule[]): Promise<void>;

  /** 上游 suspend fun findById(id: Long): HighlightTagRule? */
  findById(id: number): Promise<HighlightTagRule | null>;

  /** 上游 suspend fun getByIds(ids: Set<Long>): List<HighlightTagRule> */
  getByIds(ids: Set<number>): Promise<HighlightTagRule[]>;

  /** 上游 suspend fun enableByIds(ids: Set<Long>) */
  enableByIds(ids: Set<number>): Promise<void>;

  /** 上游 suspend fun disableByIds(ids: Set<Long>) */
  disableByIds(ids: Set<number>): Promise<void>;

  /** 上游 suspend fun deleteByIds(ids: Set<Long>) */
  deleteByIds(ids: Set<number>): Promise<void>;

  /** 上游 suspend fun moveOrder(rules: List<HighlightTagRule>)：order = 下标（0 基） */
  moveOrder(rules: HighlightTagRule[]): Promise<void>;
}
