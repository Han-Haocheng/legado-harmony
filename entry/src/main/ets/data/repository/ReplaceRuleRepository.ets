import { ReplaceRuleDao } from '../dao/ReplaceRuleDao';
import { ReplaceRule } from '../entities/ReplaceRule';

/**
 * 替换净化规则仓储。上游：`app/src/main/java/io/legado/app/data/repository/ReplaceRuleRepository.kt`（239 行）。
 *
 * 1:1 面：22 个方法名、参数、默认值（toTop/toBottom/topByIds/bottomByIds/moveOrder 的 isDesc=false）
 * 与上游一致；排序/分组编排逻辑（upOrder、addGroup、upGroup、delGroup、moveReplaceRule、moveOrder）
 * 逐行搬运——这些都是「读完再整体重排」的纯计算，不依赖 SQL 分页。
 *
 * 形态差异：上游 5 个 Flow → 本端一次性 Promise 快照；vararg rule → 数组参数。
 *
 * ⚠️ 依赖缺口（类头重复，避免扫读漏看）：产品 ReplaceRuleDao 只有 6 个方法
 *   （getAll / insert / update / delete / setEnabled / deleteAll），上游 DAO 的
 *   flowGroups / flowAll / flowNoGroup / flowGroupSearch / flowSearch / findById / maxOrder / minOrder /
 *   noGroup / getByGroup / clearGroups / getByIds / updateEnabled(List) 都没有。因此：
 *   1. 四个搜索类 flow*（除 flowAll）显式抛「SQL 面缺失」，**不用内存过滤冒充 SQL**；
 *   2. clearGroups 显式抛「未转写」；
 *   3. maxOrder/minOrder/findById/getByIds/noGroup/getByGroup 用「读全表再筛选」替代
 *      （行集等价、性能不等价，已逐处标 TODO）；批量写退化为逐行 update（原子性不等价，同样标 TODO）。
 *
 * 另：TextUtils.join(",", set) → 本地 joinGroups()；splitNotBlank(",") → 本地 splitGroups()
 *   （按逗号切、去空白、丢空项，与上游扩展一致）。
 */
export class ReplaceRuleRepository {
  private readonly dao: ReplaceRuleDao;

  constructor(dao: ReplaceRuleDao) {
    this.dao = dao;
  }

  /** 上游 fun flowGroups(): Flow<List<String>>（依赖 DAO flowGroups 的 SQL） */
  async flowGroups(): Promise<string[]> {
    throw new Error('ReplaceRuleRepository.flowGroups: ReplaceRuleDao.flowGroups 未转写');
  }

  /** 上游 fun flowAll(): Flow<List<ReplaceRule>> */
  async flowAll(): Promise<ReplaceRule[]> {
    return await this.dao.getAll();
  }

  /** 上游 fun flowNoGroup(): Flow<List<ReplaceRule>>（依赖 SQL WHERE group 为空） */
  async flowNoGroup(): Promise<ReplaceRule[]> {
    throw new Error('ReplaceRuleRepository.flowNoGroup: ReplaceRuleDao.flowNoGroup 未转写');
  }

  /** 上游 fun flowGroupSearch(key): Flow<List<ReplaceRule>> */
  async flowGroupSearch(key: string): Promise<ReplaceRule[]> {
    throw new Error('ReplaceRuleRepository.flowGroupSearch: ReplaceRuleDao.flowGroupSearch 未转写');
  }

  /** 上游 fun flowSearch(key): Flow<List<ReplaceRule>> */
  async flowSearch(key: string): Promise<ReplaceRule[]> {
    throw new Error('ReplaceRuleRepository.flowSearch: ReplaceRuleDao.flowSearch 未转写');
  }

  /** 上游 suspend fun findById(id): ReplaceRule? */
  async findById(id: number): Promise<ReplaceRule | null> {
    // TODO(DAO 缺 findById)：读全表再按主键筛，行集等价、性能不等价
    const all: ReplaceRule[] = await this.dao.getAll();
    for (const rule of all) {
      if (rule.id === id) return rule;
    }
    return null;
  }

  /** 上游 suspend fun getNextOrder(): Int = dao.maxOrder + 1 */
  async getNextOrder(): Promise<number> {
    // TODO(DAO 缺 maxOrder)：全表取最大 order
    return (await this.maxOrder()) + 1;
  }

  /** 上游 suspend fun update(vararg rule) */
  async update(rule: ReplaceRule[]): Promise<void> {
    // TODO(DAO 只有单条 update)：逐行写，非单事务（上游是单个 DAO 调用）
    for (const item of rule) await this.dao.update(item);
  }

  /** 上游 suspend fun setEnabled(id, enabled) */
  async setEnabled(id: number, enabled: boolean): Promise<void> {
    await this.dao.setEnabled(id, enabled);
  }

  /** 上游 suspend fun insert(vararg rule) */
  async insert(rule: ReplaceRule[]): Promise<void> {
    for (const item of rule) await this.dao.insert(item);
  }

  /** 上游 suspend fun delete(rule) */
  async delete(rule: ReplaceRule): Promise<void> {
    await this.dao.delete(rule.id);
  }

  /** 上游 suspend fun toTop(rule, isDesc = false)：改 order 后写回（会改动入参，与上游一致） */
  async toTop(rule: ReplaceRule, isDesc: boolean = false): Promise<void> {
    rule.order = isDesc ? (await this.maxOrder()) + 1 : (await this.minOrder()) - 1;
    await this.dao.update(rule);
  }

  /** 上游 suspend fun toBottom(rule, isDesc = false) */
  async toBottom(rule: ReplaceRule, isDesc: boolean = false): Promise<void> {
    rule.order = isDesc ? (await this.minOrder()) - 1 : (await this.maxOrder()) + 1;
    await this.dao.update(rule);
  }

  /** 上游 suspend fun upOrder()：把非负 order 从 1 起重新编号 */
  async upOrder(): Promise<void> {
    const rules: ReplaceRule[] = await this.dao.getAll();
    let normalOrder: number = 1;
    for (const rule of rules) {
      if (rule.order >= 0) rule.order = normalOrder++;
    }
    for (const rule of rules) await this.dao.update(rule);
  }

  /** 上游 suspend fun addGroup(group)：把无分组规则挂到该组 */
  async addGroup(group: string): Promise<void> {
    const rules: ReplaceRule[] = await this.dao.getAll();
    for (const rule of rules) {
      const g: string | null = rule.group;
      if (g === null || g.trim().length === 0) rule.group = group;
    }
    for (const rule of rules) await this.dao.update(rule);
  }

  /** 上游 suspend fun upGroup(oldGroup, newGroup)：组改名（新旧都在则合并） */
  async upGroup(oldGroup: string, newGroup: string | null): Promise<void> {
    const rules: ReplaceRule[] = await this.dao.getAll();
    for (const rule of rules) {
      if (!ReplaceRuleRepository.hasGroup(rule.group, oldGroup)) continue;
      const names: Set<string> = ReplaceRuleRepository.splitGroups(rule.group);
      names.delete(oldGroup);
      if (newGroup !== null && newGroup.length > 0) names.add(newGroup);
      rule.group = ReplaceRuleRepository.joinGroups(names);
    }
    for (const rule of rules) await this.dao.update(rule);
  }

  /** 上游 suspend fun delGroup(group)：从每条规则的组列表里摘掉该组 */
  async delGroup(group: string): Promise<void> {
    const rules: ReplaceRule[] = await this.dao.getAll();
    for (const rule of rules) {
      if (!ReplaceRuleRepository.hasGroup(rule.group, group)) continue;
      const names: Set<string> = ReplaceRuleRepository.splitGroups(rule.group);
      names.delete(group);
      rule.group = ReplaceRuleRepository.joinGroups(names);
    }
    for (const rule of rules) await this.dao.update(rule);
  }

  /** 上游 suspend fun clearGroups(groups) */
  async clearGroups(groups: string[]): Promise<void> {
    // TODO(DAO 缺 clearGroups)：上游是一条批量 SQL；不逐个 update 冒充（会丢事务语义）
    throw new Error('ReplaceRuleRepository.clearGroups: ReplaceRuleDao.clearGroups 未转写');
  }

  /** 上游 suspend fun enableByIds(ids) */
  async enableByIds(ids: Set<number>): Promise<void> {
    if (ids.size === 0) return;
    // TODO(DAO 缺 updateEnabled(List))：逐条写，非单事务
    for (const id of Array.from(ids)) await this.dao.setEnabled(id, true);
  }

  /** 上游 suspend fun disableByIds(ids) */
  async disableByIds(ids: Set<number>): Promise<void> {
    if (ids.size === 0) return;
    for (const id of Array.from(ids)) await this.dao.setEnabled(id, false);
  }

  /** 上游 suspend fun deleteByIds(ids)：先查再删 */
  async deleteByIds(ids: Set<number>): Promise<void> {
    if (ids.size === 0) return;
    const rules: ReplaceRule[] = await this.byIds(ids);
    for (const rule of rules) await this.dao.delete(rule.id);
  }

  /** 上游 suspend fun topByIds(ids, isDesc = false) */
  async topByIds(ids: Set<number>, isDesc: boolean = false): Promise<void> {
    if (ids.size === 0) return;
    const rules: ReplaceRule[] = await this.byIds(ids);
    if (isDesc) {
      let maxOrder: number = await this.maxOrder();
      for (const rule of rules) {
        maxOrder++;
        rule.order = maxOrder;
        await this.dao.update(rule);
      }
    } else {
      let minOrder: number = await this.minOrder();
      for (const rule of rules) {
        minOrder--;
        rule.order = minOrder;
        await this.dao.update(rule);
      }
    }
  }

  /** 上游 suspend fun bottomByIds(ids, isDesc = false) */
  async bottomByIds(ids: Set<number>, isDesc: boolean = false): Promise<void> {
    if (ids.size === 0) return;
    const rules: ReplaceRule[] = await this.byIds(ids);
    if (isDesc) {
      let minOrder: number = await this.minOrder();
      for (const rule of rules) {
        minOrder--;
        rule.order = minOrder;
        await this.dao.update(rule);
      }
    } else {
      let maxOrder: number = await this.maxOrder();
      for (const rule of rules) {
        maxOrder++;
        rule.order = maxOrder;
        await this.dao.update(rule);
      }
    }
  }

  /** 上游 suspend fun moveReplaceRule(draggedId, anchorId, afterAnchor)：拖到锚点前后并整体重排 */
  async moveReplaceRule(draggedId: number, anchorId: number, afterAnchor: boolean): Promise<void> {
    const rules: ReplaceRule[] = await this.dao.getAll();
    let draggedIndex: number = -1;
    for (let index = 0; index < rules.length; index++) {
      if (rules[index].id === draggedId) draggedIndex = index;
    }
    if (draggedIndex < 0) return;
    const dragged: ReplaceRule = rules[draggedIndex];
    const remaining: ReplaceRule[] = [];
    for (let index = 0; index < rules.length; index++) {
      if (index !== draggedIndex) remaining.push(rules[index]);
    }
    let anchorIndex: number = -1;
    for (let index = 0; index < remaining.length; index++) {
      if (remaining[index].id === anchorId) anchorIndex = index;
    }
    if (anchorIndex < 0) return;
    let insertIndex: number = anchorIndex + (afterAnchor ? 1 : 0);
    if (insertIndex < 0) insertIndex = 0;
    if (insertIndex > remaining.length) insertIndex = remaining.length;
    remaining.splice(insertIndex, 0, dragged);
    for (let index = 0; index < remaining.length; index++) remaining[index].order = index + 1;
    for (const rule of remaining) await this.dao.update(rule);
  }

  /** 上游 suspend fun moveOrder(currentRules, isDesc = false)：按当前顺序重写 order */
  async moveOrder(currentRules: ReplaceRule[], isDesc: boolean = false): Promise<void> {
    const size: number = currentRules.length;
    for (let index = 0; index < size; index++) {
      currentRules[index].order = isDesc ? size - index : index + 1;
    }
    for (const rule of currentRules) await this.dao.update(rule);
  }

  /** 上游 dao.getByIds(ids)（DAO 缺该方法 → 全表筛，TODO 同 findById） */
  private async byIds(ids: Set<number>): Promise<ReplaceRule[]> {
    const all: ReplaceRule[] = await this.dao.getAll();
    const result: ReplaceRule[] = [];
    for (const rule of all) {
      if (ids.has(rule.id)) result.push(rule);
    }
    return result;
  }

  /** 上游 dao.maxOrder */
  private async maxOrder(): Promise<number> {
    const all: ReplaceRule[] = await this.dao.getAll();
    let max: number = 0;
    for (const rule of all) {
      if (rule.order > max) max = rule.order;
    }
    return max;
  }

  /** 上游 dao.minOrder */
  private async minOrder(): Promise<number> {
    const all: ReplaceRule[] = await this.dao.getAll();
    let min: number | null = null;
    for (const rule of all) {
      if (min === null || rule.order < min) min = rule.order;
    }
    return min === null ? 0 : min;
  }

  /** 上游 String?.splitNotBlank(",") 的等价：按逗号切、去空白、丢空项 */
  private static splitGroups(group: string | null): Set<string> {
    const result: Set<string> = new Set<string>();
    if (group === null) return result;
    for (const part of group.split(',')) {
      const trimmed: string = part.trim();
      if (trimmed.length > 0) result.add(trimmed);
    }
    return result;
  }

  /** 上游 TextUtils.join(",", set) */
  private static joinGroups(names: Set<string>): string {
    const out: string[] = [];
    names.forEach((name: string) => {
      out.push(name);
    });
    return out.join(',');
  }

  private static hasGroup(group: string | null, target: string): boolean {
    if (group === null) return false;
    return ReplaceRuleRepository.splitGroups(group).has(target);
  }
}
