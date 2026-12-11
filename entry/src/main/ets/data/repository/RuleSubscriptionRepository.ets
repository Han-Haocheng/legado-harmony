import { RuleSub } from '../entities/RuleSub';

/**
 * 规则订阅仓储契约 —— 上游 app/src/main/java/io/legado/app/data/repository/RuleSubscriptionRepository.kt（14 行）。
 * 唯一实现：RuleSubscriptionRepositoryImpl.ets（docs/facts/reuse-index.json 族 repositoryImplSplit）。
 * 形态差异：Flow → Promise；vararg → 数组。
 * all() 与 observeAll() 同源：本端 DAO 只有 flowAll()，上游 all 与 flowAll 都是「全量、按主键」的同一份数据。
 */
export interface RuleSubscriptionRepository {
  /** 上游 fun observeAll(): Flow<List<RuleSub>> */
  observeAll(): Promise<RuleSub[]>;

  /** 上游 suspend fun findByUrl(url): RuleSub? */
  findByUrl(url: string): Promise<RuleSub | null>;

  /** 上游 suspend fun insert(rule) */
  insert(rule: RuleSub): Promise<void>;

  /** 上游 suspend fun delete(rule) */
  delete(rule: RuleSub): Promise<void>;

  /** 上游 suspend fun all(): List<RuleSub>（dao.all；本端走 flowAll，见类注释） */
  all(): Promise<RuleSub[]>;

  /** 上游 suspend fun update(vararg rules) */
  update(rules: RuleSub[]): Promise<void>;
}
