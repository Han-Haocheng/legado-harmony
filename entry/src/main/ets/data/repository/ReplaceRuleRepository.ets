import { ReplaceRule } from '../entities/ReplaceRule';

/**
 * 替换净化规则仓储契约 —— 上游 app/src/main/java/io/legado/app/data/repository/ReplaceRuleRepository.kt（239 行）。
 * 唯一实现：ReplaceRuleRepositoryImpl.ets（docs/facts/reuse-index.json 族 repositoryImplSplit）。
 *
 * 1:1 面：方法名、参数、默认值（toTop/toBottom/topByIds/bottomByIds/moveOrder 的 isDesc=false）
 * 与上游一致；排序/分组编排逻辑（upOrder、addGroup、upGroup、delGroup、moveReplaceRule、moveOrder）
 * 属「读完再整体重排」的纯计算。
 * 形态差异：上游 5 个 Flow → Promise 一次性快照；vararg rule → 数组参数。
 */
export interface ReplaceRuleRepository {
  /** 上游 fun flowGroups(): Flow<List<String>> */
  flowGroups(): Promise<string[]>;

  /** 上游 fun flowAll(): Flow<List<ReplaceRule>> */
  flowAll(): Promise<ReplaceRule[]>;

  /** 上游 fun flowNoGroup(): Flow<List<ReplaceRule>> */
  flowNoGroup(): Promise<ReplaceRule[]>;

  /** 上游 fun flowGroupSearch(key): Flow<List<ReplaceRule>> */
  flowGroupSearch(key: string): Promise<ReplaceRule[]>;

  /** 上游 fun flowSearch(key): Flow<List<ReplaceRule>> */
  flowSearch(key: string): Promise<ReplaceRule[]>;

  /** 上游 suspend fun findById(id): ReplaceRule? */
  findById(id: number): Promise<ReplaceRule | null>;

  /** 上游 suspend fun getNextOrder(): Int = dao.maxOrder + 1 */
  getNextOrder(): Promise<number>;

  /** 上游 suspend fun update(vararg rule) */
  update(rule: ReplaceRule[]): Promise<void>;

  /** 上游 suspend fun setEnabled(id, enabled) */
  setEnabled(id: number, enabled: boolean): Promise<void>;

  /** 上游 suspend fun insert(vararg rule) */
  insert(rule: ReplaceRule[]): Promise<void>;

  /** 上游 suspend fun delete(rule) */
  delete(rule: ReplaceRule): Promise<void>;

  /** 上游 suspend fun toTop(rule, isDesc = false) */
  toTop(rule: ReplaceRule, isDesc?: boolean): Promise<void>;

  /** 上游 suspend fun toBottom(rule, isDesc = false) */
  toBottom(rule: ReplaceRule, isDesc?: boolean): Promise<void>;

  /** 上游 suspend fun upOrder()：非负 order 从 1 起重新编号 */
  upOrder(): Promise<void>;

  /** 上游 suspend fun addGroup(group)：无分组规则挂到该组 */
  addGroup(group: string): Promise<void>;

  /** 上游 suspend fun upGroup(oldGroup, newGroup)：组改名（新旧都在则合并） */
  upGroup(oldGroup: string, newGroup: string | null): Promise<void>;

  /** 上游 suspend fun delGroup(group)：从每条规则的组列表里摘掉该组 */
  delGroup(group: string): Promise<void>;

  /** 上游 suspend fun clearGroups(groups) */
  clearGroups(groups: string[]): Promise<void>;

  /** 上游 suspend fun enableByIds(ids) */
  enableByIds(ids: Set<number>): Promise<void>;

  /** 上游 suspend fun disableByIds(ids) */
  disableByIds(ids: Set<number>): Promise<void>;

  /** 上游 suspend fun deleteByIds(ids)：先查再删 */
  deleteByIds(ids: Set<number>): Promise<void>;

  /** 上游 suspend fun topByIds(ids, isDesc = false) */
  topByIds(ids: Set<number>, isDesc?: boolean): Promise<void>;

  /** 上游 suspend fun bottomByIds(ids, isDesc = false) */
  bottomByIds(ids: Set<number>, isDesc?: boolean): Promise<void>;

  /** 上游 suspend fun moveReplaceRule(draggedId, anchorId, afterAnchor) */
  moveReplaceRule(draggedId: number, anchorId: number, afterAnchor: boolean): Promise<void>;

  /** 上游 suspend fun moveOrder(currentRules, isDesc = false) */
  moveOrder(currentRules: ReplaceRule[], isDesc?: boolean): Promise<void>;
}
