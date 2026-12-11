import { HighlightTagRuleDao } from '../dao/HighlightTagRuleDao';
import { HighlightTagRule } from '../entities/HighlightTagRule';
import { HighlightTagRuleRepository } from './HighlightTagRuleRepository';

/**
 * HighlightTagRuleRepositoryImpl —— 上游 data/repository/HighlightTagRuleRepository.kt（75 行）的产品落地。
 * 契约：HighlightTagRuleRepository.ets；DAO 面：data/dao/HighlightTagRuleDao.ets。
 * 1:1 口径：10 个方法名与语义一致；批量三兄弟（enableByIds/disableByIds/deleteByIds）与上游同序：
 * 先按 ids 查、再整体 update/delete，空集短路（上游就是 `if (ids.isEmpty()) return`）。
 * 形态差异（唯一允许）：上游 appDb 直连 → 构造注入 DAO；Flow → Promise；vararg → 数组。
 */
export class HighlightTagRuleRepositoryImpl implements HighlightTagRuleRepository {
  private readonly dao: HighlightTagRuleDao;

  constructor(dao: HighlightTagRuleDao) {
    this.dao = dao;
  }

  /** 上游 fun flowAll(): Flow<List<HighlightTagRule>> */
  async flowAll(): Promise<HighlightTagRule[]> {
    return await this.dao.flowAll();
  }

  /** 上游 suspend fun getEnabled(): List<HighlightTagRule> */
  async getEnabled(): Promise<HighlightTagRule[]> {
    return await this.dao.getEnabled();
  }

  /** 上游 suspend fun insert(vararg rule) */
  async insert(rule: HighlightTagRule[]): Promise<void> {
    await this.dao.insert(rule);
  }

  /** 上游 suspend fun delete(vararg rule) */
  async delete(rule: HighlightTagRule[]): Promise<void> {
    await this.dao.delete(rule);
  }

  /** 上游 suspend fun update(vararg rule) */
  async update(rule: HighlightTagRule[]): Promise<void> {
    await this.dao.update(rule);
  }

  /** 上游 suspend fun findById(id: Long): HighlightTagRule? */
  async findById(id: number): Promise<HighlightTagRule | null> {
    return await this.dao.getById(id);
  }

  /** 上游 suspend fun getByIds(ids: Set<Long>): List<HighlightTagRule> */
  async getByIds(ids: Set<number>): Promise<HighlightTagRule[]> {
    if (ids.size === 0) return [];
    return await this.dao.getByIds(ids);
  }

  /** 上游 suspend fun enableByIds(ids: Set<Long>)：先查再 copy(enabled=true) 整批 update */
  async enableByIds(ids: Set<number>): Promise<void> {
    if (ids.size === 0) return;
    const rules: HighlightTagRule[] = await this.dao.getByIds(ids);
    const updated: HighlightTagRule[] = [];
    for (const rule of rules) {
      const copy: HighlightTagRule = HighlightTagRuleRepositoryImpl.cloneOf(rule);
      copy.enabled = true;
      updated.push(copy);
    }
    await this.dao.update(updated);
  }

  /** 上游 suspend fun disableByIds(ids: Set<Long>)：先查再 copy(enabled=false) 整批 update */
  async disableByIds(ids: Set<number>): Promise<void> {
    if (ids.size === 0) return;
    const rules: HighlightTagRule[] = await this.dao.getByIds(ids);
    const updated: HighlightTagRule[] = [];
    for (const rule of rules) {
      const copy: HighlightTagRule = HighlightTagRuleRepositoryImpl.cloneOf(rule);
      copy.enabled = false;
      updated.push(copy);
    }
    await this.dao.update(updated);
  }

  /** 上游 suspend fun deleteByIds(ids: Set<Long>)：先查再删 */
  async deleteByIds(ids: Set<number>): Promise<void> {
    if (ids.size === 0) return;
    const rules: HighlightTagRule[] = await this.dao.getByIds(ids);
    await this.dao.delete(rules);
  }

  /** 上游 suspend fun moveOrder(rules)：copy(order = index)（0 基）整批 update */
  async moveOrder(rules: HighlightTagRule[]): Promise<void> {
    const updatedRules: HighlightTagRule[] = [];
    for (let index = 0; index < rules.length; index++) {
      const copy: HighlightTagRule = HighlightTagRuleRepositoryImpl.cloneOf(rules[index]);
      copy.order = index;
      updatedRules.push(copy);
    }
    await this.dao.update(updatedRules);
  }

  /** 上游 data class 的 copy()：产品实体没有 copyOf，就地浅拷贝 */
  private static cloneOf(rule: HighlightTagRule): HighlightTagRule {
    const copy = new HighlightTagRule();
    copy.id = rule.id;
    copy.title = rule.title;
    copy.pattern = rule.pattern;
    copy.enabled = rule.enabled;
    copy.order = rule.order;
    return copy;
  }
}
