import { ReplaceRule } from '../entities/ReplaceRule';

/**
 * 替换净化规则存储契约（上游 data/dao/ReplaceRuleDao.kt）。实现见 data/ReplaceRuleDaoImpl.ets。
 *
 * 命名对齐上游：getAll（上游是 flowAll 的同步投影）、insert、update、delete、setEnabled（上游 updateEnabled）。
 * 上游的 getByGroup / findEnabledByTitleScope / findEnabledByContentScope 属范围查询，留批 4（要落 DAO 层）。
 */
export interface ReplaceRuleDao {
  /** 全部规则，按 sort_order 升序 */
  getAll(): Promise<ReplaceRule[]>;

  /** 清空（恢复备份用） */
  deleteAll(): Promise<void>;

  /** 新增，返回 rowid */
  insert(rule: ReplaceRule): Promise<number>;

  update(rule: ReplaceRule): Promise<void>;

  delete(id: number): Promise<void>;

  setEnabled(id: number, enabled: boolean): Promise<void>;

  // === 批 4 补齐：pin 的 ReplaceRuleRepository 要用的上游方法面（名字与上游一致） ===

  /** 上游 flowSearchAsc：group/name/pattern/replacement/scope 五个 LIKE，key 由调用方带 % */
  flowSearch(key: string): Promise<ReplaceRule[]>;

  /** 上游 flowGroupSearchAsc：只搜分组列，LIKE '%' || key || '%' */
  flowGroupSearch(key: string): Promise<ReplaceRule[]>;

  /** 上游 flowNoGroup：未分组（NULL / 全空白 / 含「未分组」） */
  flowNoGroup(): Promise<ReplaceRule[]>;

  /** 上游 fun flowGroups() = flowGroupsUnProcessed().map { dealGroups(it) } */
  flowGroups(): Promise<string[]>;

  /** 上游 @Query("SELECT * FROM replace_rules WHERE id = :id")；无行返回 null */
  findById(id: number): Promise<ReplaceRule | null>;

  /** 上游 @Query("SELECT * FROM replace_rules WHERE id IN (:ids)") */
  getByIds(ids: Set<number>): Promise<ReplaceRule[]>;

  /** 上游 @Query("UPDATE replace_rules SET group = NULL WHERE group IN (:groups)") */
  clearGroups(groups: string[]): Promise<void>;

  /** 上游 suspend fun updateEnabled(ids: List<Long>, enabled: Boolean)（批量版；单条版见 setEnabled） */
  updateEnabled(ids: number[], enabled: boolean): Promise<void>;

  /** 上游 @get:Query("SELECT MAX(sortOrder) FROM replace_rules") val maxOrder: Int */
  maxOrder(): Promise<number>;

  /** 上游 @get:Query("SELECT MIN(sortOrder) FROM replace_rules") val minOrder: Int */
  minOrder(): Promise<number>;

  /**
   * 上游 @Query（ReplaceRuleDao.kt:116-122 findEnabledByTitleScope）：isEnabled + scopeTitle +
   * scope/excludeScope 命中书名或书源（空 scope 视为全局）。上游 ContentProcessor.loadReplaceRules
   * （ContentProcessor.kt:112-116）就是拿它填 titleReplaceRules，换源迁移的标题净化取同一份。
   */
  findEnabledByTitleScope(name: string, origin: string): Promise<ReplaceRule[]>;
}
