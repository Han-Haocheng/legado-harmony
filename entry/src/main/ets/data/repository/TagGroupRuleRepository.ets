import { TagGroupRuleDao } from '../dao/TagGroupRuleDao';
import { TagGroupRule } from '../entities/TagGroupRule';

/**
 * 上游 data/repository/TagGroupRuleRepository.kt（67 行）—— 标签分组规则仓储，逐方法对应。
 * Flow → Promise；withContext(Dispatchers.IO) → 直接 await；vararg → 数组；Set<Long> → Set<number>。
 *
 * 差异（内部实现，落库结果等价）：上游 dao 是 appDb.tagGroupRuleDao 全局单例，本端按构造注入（便于装配与替身）；
 * moveOrder 里上游 rule.copy(order = index) 生成新实例，本端原地改 order 后整批 update（实体没有 data class 的 copy）。
 */
export class TagGroupRuleRepository {
  private readonly dao: TagGroupRuleDao;

  constructor(dao: TagGroupRuleDao) {
    this.dao = dao;
  }

  /** 上游 fun flowAll(): Flow<List<TagGroupRule>> */
  async flowAll(): Promise<TagGroupRule[]> {
    return this.dao.flowAll();
  }

  /** 上游 suspend fun getAll(): List<TagGroupRule> */
  async getAll(): Promise<TagGroupRule[]> {
    return this.dao.getAll();
  }

  /** 上游 suspend fun insert(vararg rule) */
  async insert(rules: TagGroupRule[]): Promise<void> {
    await this.dao.insert(rules);
  }

  /** 上游 suspend fun delete(vararg rule) */
  async delete(rules: TagGroupRule[]): Promise<void> {
    await this.dao.delete(rules);
  }

  /** 上游 suspend fun getByGroupName(groupName): TagGroupRule? */
  async getByGroupName(groupName: string): Promise<TagGroupRule | null> {
    return this.dao.getByGroupName(groupName);
  }

  /** 上游 suspend fun update(vararg rule) */
  async update(rules: TagGroupRule[]): Promise<void> {
    await this.dao.update(rules);
  }

  /** 上游 suspend fun findById(id): TagGroupRule? */
  async findById(id: number): Promise<TagGroupRule | null> {
    return this.dao.getById(id);
  }

  /** 上游 suspend fun getByIds(ids: Set<Long>)：空集合提前返回（不查库） */
  async getByIds(ids: Set<number>): Promise<TagGroupRule[]> {
    if (ids.size === 0) {
      return [];
    }
    return this.dao.getByIds(ids);
  }

  /** 上游 suspend fun deleteByIds(ids: Set<Long>)：空集合提前返回；先取出再逐条删 */
  async deleteByIds(ids: Set<number>): Promise<void> {
    if (ids.size === 0) {
      return;
    }
    const rules: TagGroupRule[] = await this.dao.getByIds(ids);
    await this.dao.delete(rules);
  }

  /** 上游 suspend fun moveOrder(rules)：按入参顺序把 order 重排成 0 基下标后整批 update */
  async moveOrder(rules: TagGroupRule[]): Promise<void> {
    const updated: TagGroupRule[] = [];
    for (let index: number = 0; index < rules.length; index++) {
      const rule: TagGroupRule = rules[index];
      rule.order = index;
      updated.push(rule);
    }
    await this.dao.update(updated);
  }

  /** 上游 fun getMaxOrder(): Int（dao.maxOrder，SQL max(order)） */
  async getMaxOrder(): Promise<number> {
    return this.dao.maxOrder();
  }
}
