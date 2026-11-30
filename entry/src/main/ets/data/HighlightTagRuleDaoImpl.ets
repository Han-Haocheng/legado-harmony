import { relationalStore } from '@kit.ArkData';
import { HighlightTagRule } from './entities/HighlightTagRule';
import { HighlightTagRuleDao } from './dao/HighlightTagRuleDao';

const COLUMNS: string = 'id, title, pattern, enabled, "order"';

/** highlight_tag_rules 表的 RDB 实现 —— 上游 data/dao/HighlightTagRuleDao.kt（49 行，10 个成员）逐项对位。
 *
 * 形态差异：Flow / sync List -> Promise；vararg -> 数组；@Transaction 的 replaceAll 无跨语句事务入口，串行执行。
 * order 是 SQL 关键字，排序与列名都加反引号（与上游 `order` 一致）。
 */
export class HighlightTagRuleDaoImpl implements HighlightTagRuleDao {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  /** 上游 Flow 版本：SELECT * FROM highlight_tag_rules ORDER BY `order` ASC */
  async flowAll(): Promise<HighlightTagRule[]> {
    return this.queryList('SELECT ' + COLUMNS + ' FROM highlight_tag_rules ORDER BY "order" ASC');
  }

  /** 上游同步版本（同 SQL） */
  async getAll(): Promise<HighlightTagRule[]> {
    return this.queryList('SELECT ' + COLUMNS + ' FROM highlight_tag_rules ORDER BY "order" ASC');
  }

  /** 上游 WHERE id = :id；无行返回 null */
  async getById(id: number): Promise<HighlightTagRule | null> {
    const list: HighlightTagRule[] = await this.queryList('SELECT ' + COLUMNS
      + ' FROM highlight_tag_rules WHERE id = ?', [id]);
    return list.length > 0 ? list[0] : null;
  }

  /** 上游 WHERE id IN (:ids)；空集合直接返回空表（IN () 是语法错误） */
  async getByIds(ids: Set<number>): Promise<HighlightTagRule[]> {
    const list: number[] = [];
    ids.forEach((id: number) => {
      list.push(id);
    });
    if (list.length === 0) {
      return [];
    }
    const marks: string = list.map((): string => '?').join(', ');
    return this.queryList('SELECT ' + COLUMNS + ' FROM highlight_tag_rules WHERE id IN (' + marks + ')', list);
  }

  /** 上游 WHERE enabled = 1 ORDER BY `order` ASC */
  async getEnabled(): Promise<HighlightTagRule[]> {
    return this.queryList('SELECT ' + COLUMNS
      + ' FROM highlight_tag_rules WHERE enabled = 1 ORDER BY "order" ASC');
  }

  /** 上游 @Insert(onConflict = REPLACE) */
  async insert(rules: HighlightTagRule[]): Promise<void> {
    for (let i: number = 0; i < rules.length; i++) {
      await this.store.executeSql(
        'INSERT OR REPLACE INTO highlight_tag_rules(' + COLUMNS + ') VALUES(?,?,?,?,?)',
        HighlightTagRuleDaoImpl.toValues(rules[i]));
    }
  }

  /** 上游 @Update */
  async update(rules: HighlightTagRule[]): Promise<void> {
    for (let i: number = 0; i < rules.length; i++) {
      await this.store.executeSql(
        'UPDATE highlight_tag_rules SET title=?, pattern=?, enabled=?, "order"=? WHERE id=?',
        [rules[i].title, rules[i].pattern, rules[i].enabled ? 1 : 0, rules[i].order, rules[i].id]);
    }
  }

  /** 上游 @Delete */
  async delete(rules: HighlightTagRule[]): Promise<void> {
    for (let i: number = 0; i < rules.length; i++) {
      await this.store.executeSql('DELETE FROM highlight_tag_rules WHERE id=?', [rules[i].id]);
    }
  }

  /** 上游 DELETE FROM highlight_tag_rules */
  async deleteAll(): Promise<void> {
    await this.store.executeSql('DELETE FROM highlight_tag_rules');
  }

  /** 上游 @Transaction replaceAll：deleteAll()；rules 非空时 insert(*rules)（空集合不写，与上游 if 判断一致） */
  async replaceAll(rules: HighlightTagRule[]): Promise<void> {
    await this.deleteAll();
    if (rules.length > 0) {
      await this.insert(rules);
    }
  }

  private async queryList(sql: string, args?: Array<relationalStore.ValueType>): Promise<HighlightTagRule[]> {
    const rs: relationalStore.ResultSet = args === undefined
      ? await this.store.querySql(sql) : await this.store.querySql(sql, args);
    const list: HighlightTagRule[] = [];
    try {
      while (rs.goToNextRow()) {
        list.push(HighlightTagRuleDaoImpl.readRow(rs));
      }
    } finally {
      rs.close();
    }
    return list;
  }

  private static readRow(rs: relationalStore.ResultSet): HighlightTagRule {
    const rule: HighlightTagRule = new HighlightTagRule();
    rule.id = rs.getLong(rs.getColumnIndex('id'));
    rule.title = rs.getString(rs.getColumnIndex('title'));
    rule.pattern = rs.getString(rs.getColumnIndex('pattern'));
    rule.enabled = rs.getLong(rs.getColumnIndex('enabled')) === 1;
    rule.order = rs.getLong(rs.getColumnIndex('order'));
    return rule;
  }

  private static toValues(rule: HighlightTagRule): Array<relationalStore.ValueType> {
    return [rule.id, rule.title, rule.pattern, rule.enabled ? 1 : 0, rule.order];
  }
}