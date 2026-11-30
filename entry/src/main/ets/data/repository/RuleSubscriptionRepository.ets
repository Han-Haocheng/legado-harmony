import { RuleSubDao } from '../dao/RuleSubDao';
import { RuleSub } from '../entities/RuleSub';

/**
 * 上游 data/repository/RuleSubscriptionRepository.kt（14 行）—— 规则订阅仓储，逐方法对应。
 * Flow → Promise（本端无 Flow）；suspend → async。
 *
 * 映射说明：
 *   - observeAll(): Flow<List<RuleSub>> → Promise<RuleSub[]>（dao.flowAll()；本端 Flow 已收敛为一次性查询）
 *   - all(): List<RuleSub>（上游读 dao.all 属性）→ dao.flowAll()：本端 DAO 只有 flowAll()，
 *     上游 all 与 flowAll 都是「全量、按主键」的同一份数据（上游差别只在是否可订阅），语义等价。
 */
export class RuleSubscriptionRepository {
  private readonly dao: RuleSubDao;

  constructor(dao: RuleSubDao) {
    this.dao = dao;
  }

  /** 上游 fun observeAll(): Flow<List<RuleSub>> */
  async observeAll(): Promise<RuleSub[]> {
    return this.dao.flowAll();
  }

  /** 上游 suspend fun findByUrl(url): RuleSub? */
  async findByUrl(url: string): Promise<RuleSub | null> {
    return this.dao.findByUrl(url);
  }

  /** 上游 suspend fun insert(rule) */
  async insert(rule: RuleSub): Promise<void> {
    await this.dao.insert(rule);
  }

  /** 上游 suspend fun delete(rule) */
  async delete(rule: RuleSub): Promise<void> {
    await this.dao.delete(rule);
  }

  /** 上游 suspend fun all(): List<RuleSub>（dao.all；本端走 flowAll，见类注释） */
  async all(): Promise<RuleSub[]> {
    return this.dao.flowAll();
  }

  /** 上游 suspend fun update(vararg rules)：vararg → 数组 */
  async update(rules: RuleSub[]): Promise<void> {
    for (let i: number = 0; i < rules.length; i++) {
      await this.dao.update(rules[i]);
    }
  }
}
