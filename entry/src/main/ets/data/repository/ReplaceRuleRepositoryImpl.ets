import { ReplaceRuleDao } from '../dao/ReplaceRuleDao';
import { AppDatabase } from '../AppDatabase';
import { ReplaceRule } from '../entities/ReplaceRule';
import { ReplaceRuleRepository } from './ReplaceRuleRepository';

/**
 * ReplaceRuleRepositoryImpl —— 上游 data/repository/ReplaceRuleRepository.kt（239 行）的产品落地。
 * 契约：ReplaceRuleRepository.ets；DAO 面：data/dao/ReplaceRuleDao.ets（2026-11-30 回填）。
 *
 * 1:1 面：方法名、参数、默认值（toTop/toBottom/topByIds/bottomByIds/moveOrder 的 isDesc=false）
 * 与上游一致；排序/分组编排逻辑（upOrder、addGroup、upGroup、delGroup、moveReplaceRule、moveOrder）
 * 逐行搬运——这些都是「读完再整体重排」的纯计算，不依赖 SQL 分页。
 *
 * 形态差异：上游 5 个 Flow → 本端一次性 Promise 快照；vararg rule → 数组参数。
 *
 * SQL 面来源：flowGroups / flowAll / flowNoGroup / flowGroupSearch / flowSearch / findById /
 *   maxOrder / minOrder / clearGroups / getByIds / updateEnabled 全部走 ReplaceRuleDao 的对应方法。
 *   仍差一个 `getByGroup(groups)`：addGroup/upGroup/delGroup 里与组名匹配的行集改由「读全表 +
 *   内存筛选」得到（行集等价、性能不等价，已就地标注）。
 *
 * 另：TextUtils.join(",", set) → 本地 joinGroups()；splitNotBlank(",") → 本地 splitGroups()
 *   （按逗号切、去空白、丢空项，与上游扩展一致）。
 */
import { splitNotBlank } from '../../utils/StringExtensions';

export class ReplaceRuleRepositoryImpl implements ReplaceRuleRepository {
  private readonly dao: ReplaceRuleDao;

  constructor(dao: ReplaceRuleDao) {
    this.dao = dao;
  }

  /** 上游 fun flowGroups(): Flow<List<String>> */
  async flowGroups(): Promise<string[]> {
    return await this.dao.flowGroups();
  }

  /** 上游 fun flowAll(): Flow<List<ReplaceRule>> */
  async flowAll(): Promise<ReplaceRule[]> {
    return await this.dao.getAll();
  }

  /** 上游 fun flowNoGroup(): Flow<List<ReplaceRule>> */
  async flowNoGroup(): Promise<ReplaceRule[]> {
    return await this.dao.flowNoGroup();
  }

  /** 上游 fun flowGroupSearch(key): Flow<List<ReplaceRule>> */
  async flowGroupSearch(key: string): Promise<ReplaceRule[]> {
    return await this.dao.flowGroupSearch(key);
  }

  /** 上游 fun flowSearch(key): Flow<List<ReplaceRule>> */
  async flowSearch(key: string): Promise<ReplaceRule[]> {
    return await this.dao.flowSearch(key);
  }

  /** 上游 suspend fun findById(id): ReplaceRule? */
  async findById(id: number): Promise<ReplaceRule | null> {
    return await this.dao.findById(id);
  }

  /** 上游 suspend fun getNextOrder(): Int = dao.maxOrder + 1 */
  async getNextOrder(): Promise<number> {
    return (await this.maxOrder()) + 1;
  }

  /** 上游 suspend fun update(vararg rule) */
  async update(rule: ReplaceRule[]): Promise<void> {
    // DAO 只有单条 update（Room 的 vararg 在 SQLite 里也是一行一条语句），
    // 这里把整批包成一个事务：改前逐行写，中途失败会留下「批量编辑只生效前 k 条」
    await this.updateAll(rule);
  }

  /** 上游 suspend fun setEnabled(id, enabled) */
  async setEnabled(id: number, enabled: boolean): Promise<void> {
    await this.dao.setEnabled(id, enabled);
  }

  /** 上游 suspend fun insert(vararg rule) */
  async insert(rule: ReplaceRule[]): Promise<void> {
    // 同 update：整批插入包一个事务，避免「前几条已入库、后面失败」的半批导入
    await AppDatabase.withTransaction(async (): Promise<void> => {
      for (const item of rule) await this.dao.insert(item);
    });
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
    await this.updateAll(rules);
  }

  /** 上游 suspend fun addGroup(group)：把无分组规则挂到该组 */
  async addGroup(group: string): Promise<void> {
    const rules: ReplaceRule[] = await this.dao.getAll();
    for (const rule of rules) {
      const g: string | null = rule.group;
      if (g === null || g.trim().length === 0) rule.group = group;
    }
    await this.updateAll(rules);
  }

  /** 上游 suspend fun upGroup(oldGroup, newGroup)：组改名（新旧都在则合并） */
  async upGroup(oldGroup: string, newGroup: string | null): Promise<void> {
    const rules: ReplaceRule[] = await this.dao.getAll();
    for (const rule of rules) {
      if (!ReplaceRuleRepositoryImpl.hasGroup(rule.group, oldGroup)) continue;
      const names: Set<string> = ReplaceRuleRepositoryImpl.splitGroups(rule.group);
      names.delete(oldGroup);
      if (newGroup !== null && newGroup.length > 0) names.add(newGroup);
      rule.group = ReplaceRuleRepositoryImpl.joinGroups(names);
    }
    await this.updateAll(rules);
  }

  /** 上游 suspend fun delGroup(group)：从每条规则的组列表里摘掉该组 */
  async delGroup(group: string): Promise<void> {
    const rules: ReplaceRule[] = await this.dao.getAll();
    for (const rule of rules) {
      if (!ReplaceRuleRepositoryImpl.hasGroup(rule.group, group)) continue;
      const names: Set<string> = ReplaceRuleRepositoryImpl.splitGroups(rule.group);
      names.delete(group);
      rule.group = ReplaceRuleRepositoryImpl.joinGroups(names);
    }
    await this.updateAll(rules);
  }

  /** 上游 suspend fun clearGroups(groups) */
  async clearGroups(groups: string[]): Promise<void> {
    await this.dao.clearGroups(groups);
  }

  /** 上游 suspend fun enableByIds(ids) */
  async enableByIds(ids: Set<number>): Promise<void> {
    if (ids.size === 0) return;
    await this.dao.updateEnabled(Array.from(ids), true);
  }

  /** 上游 suspend fun disableByIds(ids) */
  async disableByIds(ids: Set<number>): Promise<void> {
    if (ids.size === 0) return;
    await this.dao.updateEnabled(Array.from(ids), false);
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
      }
    } else {
      let minOrder: number = await this.minOrder();
      for (const rule of rules) {
        minOrder--;
        rule.order = minOrder;
      }
    }
    // 序号先算完再一次性写（一个事务）：边算边写会让中途失败留下断号
    await this.updateAll(rules);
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
      }
    } else {
      let maxOrder: number = await this.maxOrder();
      for (const rule of rules) {
        maxOrder++;
        rule.order = maxOrder;
      }
    }
    await this.updateAll(rules);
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
    await this.updateAll(remaining);
  }

  /** 上游 suspend fun moveOrder(currentRules, isDesc = false)：按当前顺序重写 order */
  async moveOrder(currentRules: ReplaceRule[], isDesc: boolean = false): Promise<void> {
    const size: number = currentRules.length;
    for (let index = 0; index < size; index++) {
      currentRules[index].order = isDesc ? size - index : index + 1;
    }
    await this.updateAll(currentRules);
  }

  /** 上游 dao.getByIds(ids) */
  private async byIds(ids: Set<number>): Promise<ReplaceRule[]> {
    return await this.dao.getByIds(ids);
  }

  /** 批量写：一个事务里逐行 update（DAO 只有单条语句，事务保证整批生效或整批不生效） */
  private async updateAll(rules: ReplaceRule[]): Promise<void> {
    if (rules.length === 0) return;
    await AppDatabase.withTransaction(async (): Promise<void> => {
      for (const rule of rules) await this.dao.update(rule);
    });
  }

  /** 上游 dao.maxOrder */
  private async maxOrder(): Promise<number> {
    return await this.dao.maxOrder();
  }

  /** 上游 dao.minOrder */
  private async minOrder(): Promise<number> {
    return await this.dao.minOrder();
  }

  /** 上游 String?.splitNotBlank(",")：调用 utils/StringExtensions.ets#splitNotBlank（canonical），再收成 Set */
  private static splitGroups(group: string | null): Set<string> {
    const result: Set<string> = new Set<string>();
    if (group === null) return result;
    const parts: string[] = splitNotBlank(group, ',');
    for (let i: number = 0; i < parts.length; i++) {
      result.add(parts[i]);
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
    return ReplaceRuleRepositoryImpl.splitGroups(group).has(target);
  }
}
