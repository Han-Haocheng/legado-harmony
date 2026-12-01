import { HighlightTagRuleDao } from '../dao/HighlightTagRuleDao';
import { HighlightTagRule } from '../entities/HighlightTagRule';

/**
 * 高亮标签规则仓储（DAO 透传）。上游：`app/src/main/java/io/legado/app/data/repository/HighlightTagRuleRepository.kt`（75 行）。
 *
 * 1:1 口径：10 个方法名与语义一致；差异只有形态两处：
 *   1. 上游 `AppDatabase.highlightTagRuleDao` 直连 → 本端构造注入 DAO；
 *   2. 上游 `flowAll(): Flow` → 本端一次性快照（`dao.flowAll()` 同 Promise）；
 *      `vararg rule` → 数组参数（产品 DAO 就是数组签名）。
 * 批量三兄弟（enableByIds / disableByIds / deleteByIds）与上游同序：先按 ids 查、再整体 update/delete，
 * 空集短路（上游就是 `if (ids.isEmpty()) return`），不留空转查询。
 */
export class HighlightTagRuleRepository {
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

  /** 上游 suspend fun enableByIds(ids: Set<Long>) */
  async enableByIds(ids: Set<number>): Promise<void> {
    if (ids.size === 0) return;
    const rules: HighlightTagRule[] = await this.dao.getByIds(ids);
    const updated: HighlightTagRule[] = [];
    for (const rule of rules) {
      const copy: HighlightTagRule = HighlightTagRuleRepository.cloneOf(rule);
      copy.enabled = true;
      updated.push(copy);
    }
    await this.dao.update(updated);
  }

  /** 上游 suspend fun disableByIds(ids: Set<Long>) */
  async disableByIds(ids: Set<number>): Promise<void> {
    if (ids.size === 0) return;
    const rules: HighlightTagRule[] = await this.dao.getByIds(ids);
    const updated: HighlightTagRule[] = [];
    for (const rule of rules) {
      const copy: HighlightTagRule = HighlightTagRuleRepository.cloneOf(rule);
      copy.enabled = false;
      updated.push(copy);
    }
    await this.dao.update(updated);
  }

  /** 上游 suspend fun deleteByIds(ids: Set<Long>) */
  async deleteByIds(ids: Set<number>): Promise<void> {
    if (ids.size === 0) return;
    const rules: HighlightTagRule[] = await this.dao.getByIds(ids);
    await this.dao.delete(rules);
  }

  /** 上游 data class 的 copy()：产品实体没有 copyOf，就地浅拷贝 5 字段 */
  private static cloneOf(rule: HighlightTagRule): HighlightTagRule {
    const copy = new HighlightTagRule();
    copy.id = rule.id;
    copy.title = rule.title;
    copy.pattern = rule.pattern;
    copy.enabled = rule.enabled;
    copy.order = rule.order;
    return copy;
  }

  /** 上游 suspend fun moveOrder(rules: List<HighlightTagRule>)：按新顺序重写 order = index */
  async moveOrder(rules: HighlightTagRule[]): Promise<void> {
    const updated: HighlightTagRule[] = [];
    for (let index = 0; index < rules.length; index++) {
      const copy: HighlightTagRule = HighlightTagRuleRepository.cloneOf(rules[index]);
      copy.order = index;
      updated.push(copy);
    }
    await this.dao.update(updated);
  }
}
