import { DictRuleDao } from '../dao/DictRuleDao';
import { DictRule } from '../entities/DictRule';
import { DictRuleRepository } from './DictRuleRepository';

/**
 * DictRuleRepositoryImpl —— 上游 data/repository/DictRuleRepository.kt（89 行）的产品落地。
 * 契约：DictRuleRepository.ets；DAO 面：data/dao/DictRuleDao.ets（与上游方法面一致）。
 *
 * 1:1 口径：14 个方法名/参数顺序与上游逐条对齐。
 * 实现差异（与旧 port 类一致，落库结果等价）：上游 enableByIds/disableByIds/deleteByIds 是
 * 「先 getByNames 再改再写」的等价实现，本端直接用 DAO 的单条语句（语义相同、少一轮读写）。
 * 形态差异（唯一允许）：Flow → Promise；vararg → 数组。
 */
export class DictRuleRepositoryImpl implements DictRuleRepository {
  private readonly dao: DictRuleDao;

  constructor(dao: DictRuleDao) {
    this.dao = dao;
  }

  /** 上游 fun flowAll(): Flow<List<DictRule>> */
  async flowAll(): Promise<DictRule[]> {
    return await this.dao.flowAll();
  }

  /** 上游 fun flowSearch(key: String): Flow<List<DictRule>> */
  async flowSearch(key: string): Promise<DictRule[]> {
    return await this.dao.flowSearch(key);
  }

  /** 上游 fun getAll(): List<DictRule>（dao.all） */
  async getAll(): Promise<DictRule[]> {
    return await this.dao.all();
  }

  /** 上游 fun getEnabled(): List<DictRule>（dao.enabled） */
  async getEnabled(): Promise<DictRule[]> {
    return await this.dao.enabled();
  }

  /** 上游 suspend fun insert(vararg rule) */
  async insert(rule: DictRule[]): Promise<void> {
    await this.dao.insert(rule);
  }

  /** 上游 suspend fun delete(vararg rule) */
  async delete(rule: DictRule[]): Promise<void> {
    await this.dao.delete(rule);
  }

  /** 上游 suspend fun update(vararg rule) */
  async update(rule: DictRule[]): Promise<void> {
    await this.dao.update(rule);
  }

  /** 上游 suspend fun replacePrimaryKey(oldName, rule) */
  async replacePrimaryKey(oldName: string, rule: DictRule): Promise<void> {
    await this.dao.replacePrimaryKey(oldName, rule);
  }

  /** 上游 suspend fun findById(id: String): DictRule? */
  async findById(id: string): Promise<DictRule | null> {
    return await this.dao.getByName(id);
  }

  /** 上游 suspend fun getByNames(names: Collection<String>): List<DictRule> */
  async getByNames(names: string[]): Promise<DictRule[]> {
    if (names.length === 0) return [];
    return await this.dao.getByNames(new Set<string>(names));
  }

  /** 上游 suspend fun enableByIds(names: Set<String>) */
  async enableByIds(names: Set<string>): Promise<void> {
    if (names.size === 0) return;
    await this.dao.updateEnabled(names, true);
  }

  /** 上游 suspend fun disableByIds(names: Set<String>) */
  async disableByIds(names: Set<string>): Promise<void> {
    if (names.size === 0) return;
    await this.dao.updateEnabled(names, false);
  }

  /** 上游 suspend fun deleteByIds(names: Set<String>) */
  async deleteByIds(names: Set<string>): Promise<void> {
    if (names.size === 0) return;
    await this.dao.deleteByIds(names);
  }

  /** 上游 suspend fun moveOrder(rules: List<DictRule>)：sortNumber = 下标 + 1 后整批 update（原地改，与上游 copy 等价落库） */
  async moveOrder(rules: DictRule[]): Promise<void> {
    const updated: DictRule[] = [];
    for (let index: number = 0; index < rules.length; index++) {
      const rule: DictRule = rules[index];
      rule.sortNumber = index + 1;
      updated.push(rule);
    }
    await this.dao.update(updated);
  }
}
