import { relationalStore } from '@kit.ArkData';
import { TagGroupRule } from './entities/TagGroupRule';
import { TagGroupRuleDao } from './dao/TagGroupRuleDao';

const COLUMNS: string = 'id, pattern, groupName, "order"';

/** tag_group_rules 表的 RDB 实现 —— 上游 data/dao/TagGroupRuleDao.kt（52 行，11 个成员）逐项对位。
 *
 * 形态差异：Flow / sync List -> Promise；vararg -> 数组；属性 maxOrder -> 方法；
 * @Transaction 的 replaceAll 无跨语句事务入口，按上游语句顺序串行执行。order 是 SQL 关键字，加反引号。
 */
export class TagGroupRuleDaoImpl implements TagGroupRuleDao {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  /** 上游 Flow 版本：SELECT * FROM tag_group_rules ORDER BY `order` */
  async flowAll(): Promise<TagGroupRule[]> {
    return this.queryList('SELECT ' + COLUMNS + ' FROM tag_group_rules ORDER BY "order"');
  }

  /** 上游同步版本：ORDER BY `order` ASC */
  async getAll(): Promise<TagGroupRule[]> {
    return this.queryList('SELECT ' + COLUMNS + ' FROM tag_group_rules ORDER BY "order" ASC');
  }

  /** 上游 WHERE id = :id；无行返回 null */
  async getById(id: number): Promise<TagGroupRule | null> {
    const list: TagGroupRule[] = await this.queryList('SELECT ' + COLUMNS
      + ' FROM tag_group_rules WHERE id = ?', [id]);
    return list.length > 0 ? list[0] : null;
  }

  /** 上游 WHERE id IN (:ids)；空集合直接返回空表 */
  async getByIds(ids: Set<number>): Promise<TagGroupRule[]> {
    const list: number[] = [];
    ids.forEach((id: number) => {
      list.push(id);
    });
    if (list.length === 0) {
      return [];
    }
    const marks: string = list.map((): string => '?').join(', ');
    return this.queryList('SELECT ' + COLUMNS + ' FROM tag_group_rules WHERE id IN (' + marks + ')', list);
  }

  /** 上游 @Insert(onConflict = REPLACE) */
  async insert(rule: TagGroupRule[]): Promise<void> {
    for (let i: number = 0; i < rule.length; i++) {
      await this.store.executeSql(
        'INSERT OR REPLACE INTO tag_group_rules(' + COLUMNS + ') VALUES(?,?,?,?)',
        TagGroupRuleDaoImpl.toValues(rule[i]));
    }
  }

  /** 上游 @Update */
  async update(rule: TagGroupRule[]): Promise<void> {
    for (let i: number = 0; i < rule.length; i++) {
      await this.store.executeSql(
        'UPDATE tag_group_rules SET pattern=?, groupName=?, "order"=? WHERE id=?',
        [rule[i].pattern, rule[i].groupName, rule[i].order, rule[i].id]);
    }
  }

  /** 上游 @Delete */
  async delete(rule: TagGroupRule[]): Promise<void> {
    for (let i: number = 0; i < rule.length; i++) {
      await this.store.executeSql('DELETE FROM tag_group_rules WHERE id=?', [rule[i].id]);
    }
  }

  /** 上游 WHERE groupName = :groupName LIMIT 1；无行返回 null */
  async getByGroupName(groupName: string): Promise<TagGroupRule | null> {
    const list: TagGroupRule[] = await this.queryList('SELECT ' + COLUMNS
      + ' FROM tag_group_rules WHERE groupName = ? LIMIT 1', [groupName]);
    return list.length > 0 ? list[0] : null;
  }

  /** 上游 @get:Query("SELECT COALESCE(MAX(`order`), -1)") val maxOrder: Int */
  async maxOrder(): Promise<number> {
    const rs: relationalStore.ResultSet = await this.store.querySql(
      'SELECT COALESCE(MAX("order"), -1) AS m FROM tag_group_rules');
    let value: number = -1;
    try {
      if (rs.goToFirstRow()) {
        value = rs.getLong(rs.getColumnIndex('m'));
      }
    } finally {
      rs.close();
    }
    return value;
  }

  /** 上游 DELETE FROM tag_group_rules */
  async deleteAll(): Promise<void> {
    await this.store.executeSql('DELETE FROM tag_group_rules');
  }

  /** 上游 @Transaction replaceAll：deleteAll()；rules 非空时 insert(*rules) */
  async replaceAll(rules: TagGroupRule[]): Promise<void> {
    await this.deleteAll();
    if (rules.length > 0) {
      await this.insert(rules);
    }
  }

  private async queryList(sql: string, args?: Array<relationalStore.ValueType>): Promise<TagGroupRule[]> {
    const rs: relationalStore.ResultSet = args === undefined
      ? await this.store.querySql(sql) : await this.store.querySql(sql, args);
    const list: TagGroupRule[] = [];
    try {
      while (rs.goToNextRow()) {
        list.push(TagGroupRuleDaoImpl.readRow(rs));
      }
    } finally {
      rs.close();
    }
    return list;
  }

  private static readRow(rs: relationalStore.ResultSet): TagGroupRule {
    const rule: TagGroupRule = new TagGroupRule();
    rule.id = rs.getLong(rs.getColumnIndex('id'));
    rule.pattern = rs.getString(rs.getColumnIndex('pattern'));
    rule.groupName = rs.getString(rs.getColumnIndex('groupName'));
    rule.order = rs.getLong(rs.getColumnIndex('order'));
    return rule;
  }

  private static toValues(rule: TagGroupRule): Array<relationalStore.ValueType> {
    return [rule.id, rule.pattern, rule.groupName, rule.order];
  }
}