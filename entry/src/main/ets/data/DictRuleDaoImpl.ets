import { relationalStore } from '@kit.ArkData';
import { DictRule } from './entities/DictRule';
import { DictRuleDao } from './dao/DictRuleDao';

const COLUMNS: string = 'name, urlRule, showRule, enabled, sortNumber';

/** dictRules 表的 RDB 实现 —— 上游 data/dao/DictRuleDao.kt（58 行，13 个成员）逐项对位。
 *
 * 注意主键是 name（TEXT），不是自增 id：upper 的 @Entity 用 name 作主键，
 * replacePrimaryKey 的语义就是「改主键」——删旧行 + 插新行（上游 @Transaction）。
 * 本端没有跨语句事务入口，两句串行；中间失败会留下「旧行已删、新行未插」的窗口。
 */
export class DictRuleDaoImpl implements DictRuleDao {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  /** 上游 @get:Query("select * from dictRules order by sortNumber") val all */
  async all(): Promise<DictRule[]> {
    return this.queryList('SELECT ' + COLUMNS + ' FROM dictRules ORDER BY sortNumber');
  }

  /** 上游 where enabled = 1 order by sortNumber */
  async enabled(): Promise<DictRule[]> {
    return this.queryList('SELECT ' + COLUMNS + ' FROM dictRules WHERE enabled = 1 ORDER BY sortNumber');
  }

  /** 上游 Flow 版本（同 SQL：order by sortNumber） */
  async flowAll(): Promise<DictRule[]> {
    return this.queryList('SELECT ' + COLUMNS + ' FROM dictRules ORDER BY sortNumber');
  }

  /** 上游 where name LIKE '%' || :key || '%' order by sortNumber（Flow 版本） */
  async flowSearch(key: string): Promise<DictRule[]> {
    return this.queryList("SELECT " + COLUMNS + " FROM dictRules WHERE name LIKE '%' || ? || '%' ORDER BY sortNumber", [key]);
  }

  /** 上游 where name = :name；无行返回 null */
  async getByName(name: string): Promise<DictRule | null> {
    const list: DictRule[] = await this.queryList('SELECT ' + COLUMNS + ' FROM dictRules WHERE name = ?', [name]);
    return list.length > 0 ? list[0] : null;
  }

  /** 上游 WHERE name IN (:names)；空集合直接返回空表 */
  async getByNames(names: Set<string>): Promise<DictRule[]> {
    const list: string[] = [];
    names.forEach((name: string) => {
      list.push(name);
    });
    if (list.length === 0) {
      return [];
    }
    const marks: string = list.map((): string => '?').join(', ');
    return this.queryList('SELECT ' + COLUMNS + ' FROM dictRules WHERE name IN (' + marks + ')', list);
  }

  /** 上游 @Insert(onConflict = REPLACE) */
  async insert(dictRule: DictRule[]): Promise<void> {
    for (let i: number = 0; i < dictRule.length; i++) {
      await this.store.executeSql(
        'INSERT OR REPLACE INTO dictRules(' + COLUMNS + ') VALUES(?,?,?,?,?)',
        DictRuleDaoImpl.toValues(dictRule[i]));
    }
  }

  /** 上游 @Update（主键 name 在 WHERE 里） */
  async update(dictRule: DictRule[]): Promise<void> {
    for (let i: number = 0; i < dictRule.length; i++) {
      await this.store.executeSql(
        'UPDATE dictRules SET urlRule=?, showRule=?, enabled=?, sortNumber=? WHERE name=?',
        [dictRule[i].urlRule, dictRule[i].showRule, dictRule[i].enabled ? 1 : 0,
          dictRule[i].sortNumber, dictRule[i].name]);
    }
  }

  /** 上游 @Delete（主键 name） */
  async delete(dictRule: DictRule[]): Promise<void> {
    for (let i: number = 0; i < dictRule.length; i++) {
      await this.store.executeSql('DELETE FROM dictRules WHERE name=?', [dictRule[i].name]);
    }
  }

  /** 上游 UPDATE dictRules SET enabled = :enabled WHERE name IN (:names) */
  async updateEnabled(names: Set<string>, enabled: boolean): Promise<void> {
    const list: string[] = [];
    names.forEach((name: string) => {
      list.push(name);
    });
    if (list.length === 0) {
      return;
    }
    const marks: string = list.map((): string => '?').join(', ');
    const args: Array<relationalStore.ValueType> = [enabled ? 1 : 0];
    for (let i: number = 0; i < list.length; i++) {
      args.push(list[i]);
    }
    await this.store.executeSql('UPDATE dictRules SET enabled=? WHERE name IN (' + marks + ')', args);
  }

  /** 上游 DELETE FROM dictRules WHERE name IN (:names) */
  async deleteByIds(names: Set<string>): Promise<void> {
    const list: string[] = [];
    names.forEach((name: string) => {
      list.push(name);
    });
    if (list.length === 0) {
      return;
    }
    const marks: string = list.map((): string => '?').join(', ');
    await this.store.executeSql('DELETE FROM dictRules WHERE name IN (' + marks + ')', list);
  }

  /** 上游 DELETE FROM dictRules WHERE name = :name */
  async deleteByName(name: string): Promise<void> {
    await this.store.executeSql('DELETE FROM dictRules WHERE name=?', [name]);
  }

  /** 上游 @Transaction replacePrimaryKey(oldName, rule)：deleteByName(oldName); insert(rule) */
  async replacePrimaryKey(oldName: string, rule: DictRule): Promise<void> {
    await this.deleteByName(oldName);
    await this.insert([rule]);
  }

  private async queryList(sql: string, args?: Array<relationalStore.ValueType>): Promise<DictRule[]> {
    const rs: relationalStore.ResultSet = args === undefined
      ? await this.store.querySql(sql) : await this.store.querySql(sql, args);
    const list: DictRule[] = [];
    try {
      while (rs.goToNextRow()) {
        list.push(DictRuleDaoImpl.readRow(rs));
      }
    } finally {
      rs.close();
    }
    return list;
  }

  private static readRow(rs: relationalStore.ResultSet): DictRule {
    const rule: DictRule = new DictRule();
    rule.name = rs.getString(rs.getColumnIndex('name'));
    rule.urlRule = rs.getString(rs.getColumnIndex('urlRule'));
    rule.showRule = rs.getString(rs.getColumnIndex('showRule'));
    rule.enabled = rs.getLong(rs.getColumnIndex('enabled')) === 1;
    rule.sortNumber = rs.getLong(rs.getColumnIndex('sortNumber'));
    return rule;
  }

  private static toValues(rule: DictRule): Array<relationalStore.ValueType> {
    return [rule.name, rule.urlRule, rule.showRule, rule.enabled ? 1 : 0, rule.sortNumber];
  }
}