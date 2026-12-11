import { RuleSubDao } from '../dao/RuleSubDao';
import { RuleSub } from '../entities/RuleSub';
import { RuleSubscriptionRepository } from './RuleSubscriptionRepository';

/**
 * RuleSubscriptionRepositoryImpl —— 上游 data/repository/RuleSubscriptionRepository.kt（14 行）的产品落地。
 * 契约：RuleSubscriptionRepository.ets；DAO 面：data/dao/RuleSubDao.ets（与上游方法面一致）。
 *
 * 1:1 口径：6 个方法名/参数顺序与上游逐条对齐。
 * 形态差异（唯一允许）：Flow → Promise；vararg → 数组逐条；all() 走 dao.flowAll()（上游 all 与
 * flowAll 同源全量查询，语义等价，见契约文件头注记）。
 */
export class RuleSubscriptionRepositoryImpl implements RuleSubscriptionRepository {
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

  /** 上游 suspend fun all(): List<RuleSub>（dao.all；本端走 flowAll，见契约文件头） */
  async all(): Promise<RuleSub[]> {
    return this.dao.flowAll();
  }

  /** 上游 suspend fun update(vararg rules)：vararg → 逐条 */
  async update(rules: RuleSub[]): Promise<void> {
    for (let i: number = 0; i < rules.length; i++) {
      await this.dao.update(rules[i]);
    }
  }
}
