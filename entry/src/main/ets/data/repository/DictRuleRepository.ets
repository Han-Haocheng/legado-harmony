import { DictRule } from '../entities/DictRule';

/**
 * 字典规则仓储契约 —— 上游 app/src/main/java/io/legado/app/data/repository/DictRuleRepository.kt（89 行）。
 * 唯一实现：DictRuleRepositoryImpl.ets（docs/facts/reuse-index.json 族 repositoryImplSplit）。
 * 形态差异：Flow → Promise；vararg → 数组；Collection<String> → string[]；Set<String> → Set<string>。
 */
export interface DictRuleRepository {
  /** 上游 fun flowAll(): Flow<List<DictRule>> */
  flowAll(): Promise<DictRule[]>;

  /** 上游 fun flowSearch(key: String): Flow<List<DictRule>> */
  flowSearch(key: string): Promise<DictRule[]>;

  /** 上游 fun getAll(): List<DictRule>（dao.all） */
  getAll(): Promise<DictRule[]>;

  /** 上游 fun getEnabled(): List<DictRule>（dao.enabled） */
  getEnabled(): Promise<DictRule[]>;

  /** 上游 suspend fun insert(vararg rule) */
  insert(rule: DictRule[]): Promise<void>;

  /** 上游 suspend fun delete(vararg rule) */
  delete(rule: DictRule[]): Promise<void>;

  /** 上游 suspend fun update(vararg rule) */
  update(rule: DictRule[]): Promise<void>;

  /** 上游 suspend fun replacePrimaryKey(oldName, rule) */
  replacePrimaryKey(oldName: string, rule: DictRule): Promise<void>;

  /** 上游 suspend fun findById(id: String): DictRule? */
  findById(id: string): Promise<DictRule | null>;

  /** 上游 suspend fun getByNames(names: Collection<String>): List<DictRule> */
  getByNames(names: string[]): Promise<DictRule[]>;

  /** 上游 suspend fun enableByIds(names: Set<String>) */
  enableByIds(names: Set<string>): Promise<void>;

  /** 上游 suspend fun disableByIds(names: Set<String>) */
  disableByIds(names: Set<string>): Promise<void>;

  /** 上游 suspend fun deleteByIds(names: Set<String>) */
  deleteByIds(names: Set<string>): Promise<void>;

  /** 上游 suspend fun moveOrder(rules: List<DictRule>)：sortNumber = 下标 + 1 */
  moveOrder(rules: DictRule[]): Promise<void>;
}
