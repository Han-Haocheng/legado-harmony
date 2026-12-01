import { relationalStore } from '@kit.ArkData';
import { ReplaceRule, ReplaceRuleInit } from './entities/ReplaceRule';
import { ReplaceRuleDao } from './dao/ReplaceRuleDao';
import { Logger } from '../utils/AppLog';

const COLUMNS: string =
  'id, name, rule_group, pattern, replacement, scope, scope_title, scope_content, ' +
  'exclude_scope, is_enabled, is_regex, timeout_millisecond, sort_order';

/**
 * replace_rules 表的 RDB 实现。字段命名与 AppDatabase 的建表语句一一对应：
 * group 是 SQL 保留字，落库列名用 rule_group。
 */
export class ReplaceRuleDaoImpl implements ReplaceRuleDao {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  async getAll(): Promise<ReplaceRule[]> {
    const rs: relationalStore.ResultSet =
      await this.store.querySql('SELECT ' + COLUMNS + ' FROM replace_rules ORDER BY sort_order ASC, id ASC');
    const list: ReplaceRule[] = [];
    try {
      while (rs.goToNextRow()) {
        list.push(this.readRow(rs));
      }
    } finally {
      rs.close();
    }
    return list;
  }

  async deleteAll(): Promise<void> {
    await this.store.executeSql('DELETE FROM replace_rules');
  }

  async insert(rule: ReplaceRule): Promise<number> {
    const args: relationalStore.ValueType[] = [
      rule.name, rule.group === null ? '' : rule.group, rule.pattern, rule.replacement,
      rule.scope === null ? '' : rule.scope, rule.scopeTitle ? 1 : 0, rule.scopeContent ? 1 : 0,
      rule.excludeScope === null ? '' : rule.excludeScope, rule.isEnabled ? 1 : 0,
      rule.isRegex ? 1 : 0, rule.timeoutMillisecond, rule.order
    ];
    await this.store.executeSql(
      'INSERT INTO replace_rules(name, rule_group, pattern, replacement, scope, scope_title, ' +
      'scope_content, exclude_scope, is_enabled, is_regex, timeout_millisecond, sort_order) ' +
      'VALUES(?,?,?,?,?,?,?,?,?,?,?,?)', args);
    const rs: relationalStore.ResultSet =
      await this.store.querySql('SELECT id FROM replace_rules ORDER BY id DESC LIMIT 1');
    try {
      if (rs.goToNextRow()) {
        return rs.getLong(rs.getColumnIndex('id'));
      }
      return 0;
    } finally {
      rs.close();
    }
  }

  async update(rule: ReplaceRule): Promise<void> {
    const args: relationalStore.ValueType[] = [
      rule.name, rule.group === null ? '' : rule.group, rule.pattern, rule.replacement,
      rule.scope === null ? '' : rule.scope, rule.scopeTitle ? 1 : 0, rule.scopeContent ? 1 : 0,
      rule.excludeScope === null ? '' : rule.excludeScope, rule.isEnabled ? 1 : 0,
      rule.isRegex ? 1 : 0, rule.timeoutMillisecond, rule.order, rule.id
    ];
    await this.store.executeSql(
      'UPDATE replace_rules SET name=?, rule_group=?, pattern=?, replacement=?, scope=?, ' +
      'scope_title=?, scope_content=?, exclude_scope=?, is_enabled=?, is_regex=?, ' +
      'timeout_millisecond=?, sort_order=? WHERE id=?', args);
  }

  async delete(id: number): Promise<void> {
    await this.store.executeSql('DELETE FROM replace_rules WHERE id=?', [id]);
  }

  async setEnabled(id: number, enabled: boolean): Promise<void> {
    await this.store.executeSql('UPDATE replace_rules SET is_enabled=? WHERE id=?', [enabled ? 1 : 0, id]);
  }

  private readRow(rs: relationalStore.ResultSet): ReplaceRule {
    const group: string = rs.getString(rs.getColumnIndex('rule_group'));
    const scope: string = rs.getString(rs.getColumnIndex('scope'));
    const exclude: string = rs.getString(rs.getColumnIndex('exclude_scope'));
    const init: ReplaceRuleInit = {
      id: rs.getLong(rs.getColumnIndex('id')),
      name: rs.getString(rs.getColumnIndex('name')),
      group: group.length > 0 ? group : null,
      pattern: rs.getString(rs.getColumnIndex('pattern')),
      replacement: rs.getString(rs.getColumnIndex('replacement')),
      scope: scope.length > 0 ? scope : null,
      scopeTitle: rs.getLong(rs.getColumnIndex('scope_title')) !== 0,
      scopeContent: rs.getLong(rs.getColumnIndex('scope_content')) !== 0,
      excludeScope: exclude.length > 0 ? exclude : null,
      isEnabled: rs.getLong(rs.getColumnIndex('is_enabled')) !== 0,
      isRegex: rs.getLong(rs.getColumnIndex('is_regex')) !== 0,
      timeoutMillisecond: rs.getLong(rs.getColumnIndex('timeout_millisecond')),
      order: rs.getLong(rs.getColumnIndex('sort_order'))
    };
    return new ReplaceRule(init);
  }

  // === 批 4：上游 ReplaceRuleDao 的方法面（pin 的 ReplaceRuleRepository 对齐用） ===
  // 上游 SQL 里的 group / sortOrder 在产品表里是 rule_group / sort_order（1.0 历史列名，见建表语句）。

  /** 上游 splitGroupRegex = "[\\s,;，；]+" */
  private static readonly SPLIT_GROUP_REGEX: string = '[\\s,;，；]+';

  /** 上游 flowSearchAsc：五个 LIKE，key 由调用方带 % */
  async flowSearch(key: string): Promise<ReplaceRule[]> {
    return this.queryList('SELECT ' + COLUMNS + ' FROM replace_rules WHERE rule_group LIKE ? OR name LIKE ?'
      + ' OR pattern LIKE ? OR replacement LIKE ? OR scope LIKE ? ORDER BY sort_order ASC',
      [key, key, key, key, key]);
  }

  /** 上游 flowGroupSearchAsc */
  async flowGroupSearch(key: string): Promise<ReplaceRule[]> {
    return this.queryList("SELECT " + COLUMNS + " FROM replace_rules WHERE rule_group LIKE '%' || ? || '%'"
      + ' ORDER BY sort_order ASC', [key]);
  }

  /** 上游 flowNoGroup */
  async flowNoGroup(): Promise<ReplaceRule[]> {
    return this.queryList("SELECT " + COLUMNS + ' FROM replace_rules WHERE rule_group IS NULL'
      + " OR trim(rule_group) = '' OR trim(rule_group) LIKE '%未分组%'" + ' ORDER BY sort_order ASC');
  }

  /**
   * 上游 fun flowGroups() = flowGroupsUnProcessed().map { dealGroups(it) }：
   * 取回所有非空 group 列 → 按 splitGroupRegex 拆 → 去空去重 → 中文序排序。
   * 中文排序沿用产品口径 localeCompare('zh-Hans-CN')（同 data/RssRepositoryImpl.ets:334 与
   * data/BookSourceRepositoryImpl.ets:236；上游是 Collator SIMPLIFIED_CHINESE）。
   */
  async flowGroups(): Promise<string[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(
      "SELECT rule_group FROM replace_rules WHERE rule_group IS NOT NULL AND rule_group <> ''");
    const raw: string[] = [];
    try {
      while (rs.goToNextRow()) {
        raw.push(rs.getString(rs.getColumnIndex('rule_group')));
      }
    } finally {
      rs.close();
    }
    const groups: Set<string> = new Set<string>();
    for (let i: number = 0; i < raw.length; i++) {
      const parts: string[] = raw[i].split(ReplaceRuleDaoImpl.SPLIT_GROUP_REGEX);
      for (let j: number = 0; j < parts.length; j++) {
        const group: string = parts[j].trim();
        if (group.length > 0) {
          groups.add(group);
        }
      }
    }
    const out: string[] = Array.from(groups);
    out.sort((a: string, b: string): number => a.localeCompare(b, 'zh-Hans-CN'));
    return out;
  }

  /** 上游 findById */
  async findById(id: number): Promise<ReplaceRule | null> {
    const list: ReplaceRule[] = await this.queryList('SELECT ' + COLUMNS + ' FROM replace_rules WHERE id = ?', [id]);
    return list.length > 0 ? list[0] : null;
  }

  /** 上游 getByIds：空集合直接返回空表（IN () 是语法错误） */
  async getByIds(ids: Set<number>): Promise<ReplaceRule[]> {
    const list: number[] = [];
    ids.forEach((id: number) => {
      list.push(id);
    });
    if (list.length === 0) {
      return [];
    }
    const marks: string = list.map((): string => '?').join(', ');
    return this.queryList('SELECT ' + COLUMNS + ' FROM replace_rules WHERE id IN (' + marks + ')', list);
  }

  /** 上游 clearGroups：把它们置回未分组（NULL，不是空串） */
  async clearGroups(groups: string[]): Promise<void> {
    if (groups.length === 0) {
      return;
    }
    const marks: string = groups.map((): string => '?').join(', ');
    await this.store.executeSql('UPDATE replace_rules SET rule_group = NULL WHERE rule_group IN (' + marks + ')',
      groups);
  }

  /** 上游 suspend fun updateEnabled(ids, enabled)：批量启停 */
  async updateEnabled(ids: number[], enabled: boolean): Promise<void> {
    if (ids.length === 0) {
      return;
    }
    const marks: string = ids.map((): string => '?').join(', ');
    const args: Array<relationalStore.ValueType> = [enabled ? 1 : 0];
    for (let i: number = 0; i < ids.length; i++) {
      args.push(ids[i]);
    }
    await this.store.executeSql('UPDATE replace_rules SET is_enabled = ? WHERE id IN (' + marks + ')', args);
  }

  /** 上游 val maxOrder: Int = MAX(sortOrder)；空表聚合为 NULL，Room 的 Int 取 0，本端同口径 */
  async maxOrder(): Promise<number> {
    return this.aggregateOrder('MAX');
  }

  /** 上游 val minOrder: Int = MIN(sortOrder)；空表同 maxOrder 口径 */
  async minOrder(): Promise<number> {
    return this.aggregateOrder('MIN');
  }

  /**
   * 上游 ReplaceRuleDao.findEnabledByTitleScope（ReplaceRuleDao.kt:116-122）逐字照抄：
   *   SELECT * FROM replace_rules WHERE isEnabled = 1 and scopeTitle = 1
   *     AND (scope LIKE '%' || :name || '%' or scope LIKE '%' || :origin || '%' or scope is null or scope = '')
   *     and (excludeScope is null or (excludeScope not LIKE '%' || :name || '%' and excludeScope not LIKE '%' || :origin || '%'))
   *     order by sortOrder
   * 谓词留在 SQL 里（与上游一致），不在调用方重写一份过滤；列名按本端建表口径映射
   * （isEnabled→is_enabled、scopeTitle→scope_title、excludeScope→exclude_scope、sortOrder→sort_order）。
   */
  async findEnabledByTitleScope(name: string, origin: string): Promise<ReplaceRule[]> {
    return this.queryList(
      'SELECT ' + COLUMNS + ' FROM replace_rules WHERE is_enabled = 1 AND scope_title = 1 ' +
        "AND (scope LIKE '%' || ? || '%' OR scope LIKE '%' || ? || '%' OR scope IS NULL OR scope = '') " +
        "AND (exclude_scope IS NULL OR (exclude_scope NOT LIKE '%' || ? || '%' " +
        "AND exclude_scope NOT LIKE '%' || ? || '%')) ORDER BY sort_order",
      [name, origin, name, origin]);
  }

  private async aggregateOrder(fn: string): Promise<number> {
    const rs: relationalStore.ResultSet = await this.store.querySql(
      'SELECT ' + fn + '(sort_order) AS v FROM replace_rules');
    let value: number = 0;
    try {
      if (rs.goToFirstRow()) {
        const index: number = rs.getColumnIndex('v');
        value = rs.isColumnNull(index) ? 0 : rs.getLong(index);
      }
    } finally {
      rs.close();
    }
    return value;
  }

  private async queryList(sql: string, args?: Array<relationalStore.ValueType>): Promise<ReplaceRule[]> {
    const rs: relationalStore.ResultSet = args === undefined
      ? await this.store.querySql(sql) : await this.store.querySql(sql, args);
    const list: ReplaceRule[] = [];
    try {
      while (rs.goToNextRow()) {
        list.push(this.readRow(rs));
      }
    } finally {
      rs.close();
    }
    return list;
  }
}
