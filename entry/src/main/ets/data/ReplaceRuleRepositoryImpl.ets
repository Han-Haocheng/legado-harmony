import { relationalStore } from '@kit.ArkData';
import { ReplaceRule, ReplaceRuleInit } from '../model/ReplaceRule';
import { ReplaceRuleRepository } from './ReplaceRuleRepository';
import { Logger } from '../common/Logger';

const COLUMNS: string =
  'id, name, rule_group, pattern, replacement, scope, scope_title, scope_content, ' +
  'exclude_scope, is_enabled, is_regex, timeout_millisecond, sort_order';

/**
 * replace_rules 表的 RDB 实现。字段命名与 DbHelper 的建表语句一一对应：
 * group 是 SQL 保留字，落库列名用 rule_group。
 */
export class ReplaceRuleRepositoryImpl implements ReplaceRuleRepository {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  async queryAll(): Promise<ReplaceRule[]> {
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
}
