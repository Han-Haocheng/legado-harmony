import { relationalStore } from '@kit.ArkData';
import { TxtTocRule } from './entities/TxtTocRule';
import { TxtTocRuleDao } from './dao/TxtTocRuleDao';

const COLUMNS: string = 'id, name, chapter_rule, volume_rule, example, serial_number, enable';

/** txt_toc_rules 表的 RDB 实现。列名与上游实体字段一一对应。 */
export class TxtTocRuleDaoImpl implements TxtTocRuleDao {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  /** 上游 observeAll()/all：全部规则按 serialNumber 升序（id 升序做稳定次序） */
  async flowAll(): Promise<TxtTocRule[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(
      'SELECT ' + COLUMNS + ' FROM txt_toc_rules ORDER BY serial_number ASC, id ASC');
    const list: TxtTocRule[] = [];
    try {
      while (rs.goToNextRow()) {
        list.push(this.readRow(rs));
      }
    } finally {
      rs.close();
    }
    return list;
  }

  /** 上游 flowSearch(key)：名称 like '%key%'（上游 SQL 是 name LIKE '%'||:key||'%'） */
  async flowSearch(key: string): Promise<TxtTocRule[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(
      'SELECT ' + COLUMNS + ' FROM txt_toc_rules WHERE name LIKE ? ORDER BY serial_number ASC, id ASC',
      ['%' + key + '%']);
    const list: TxtTocRule[] = [];
    try {
      while (rs.goToNextRow()) {
        list.push(this.readRow(rs));
      }
    } finally {
      rs.close();
    }
    return list;
  }

  /** 上游 get(id)：按主键取单行 */
  async get(id: number): Promise<TxtTocRule | null> {
    const rs: relationalStore.ResultSet = await this.store.querySql(
      'SELECT ' + COLUMNS + ' FROM txt_toc_rules WHERE id=? LIMIT 1', [id]);
    try {
      if (!rs.goToNextRow()) return null;
      return this.readRow(rs);
    } finally {
      rs.close();
    }
  }

  async insert(rule: TxtTocRule): Promise<void> {
    await this.store.executeSql(
      'INSERT OR REPLACE INTO txt_toc_rules(' + COLUMNS + ') VALUES(?,?,?,?,?,?,?)',
      // 内置规则的 id 是负数（上游 defaultData/txtTocRule.json 的 -1…-100），必须原样落库：
      // 若按 `id > 0` 判空，27 条内置规则会在同一毫秒里抢到同一个 Date.now() 主键，REPLACE 后只剩 1 行。
      // 只有 id 还是实体默认值 0（调用方没给）时才补时间戳，与上游 @PrimaryKey 默认值语义一致。
      [rule.id !== 0 ? rule.id : Date.now(), rule.name, rule.chapterRule, rule.volumeRule,
        rule.example === null ? '' : rule.example, rule.serialNumber, rule.enable ? 1 : 0]);
  }

  /** 上游 update(vararg rule)：整行 update（saveOrder 写 serialNumber 走这里） */
  async update(rule: TxtTocRule): Promise<void> {
    await this.store.executeSql(
      'UPDATE txt_toc_rules SET name=?, chapter_rule=?, volume_rule=?, example=?, serial_number=?, enable=? WHERE id=?',
      [rule.name, rule.chapterRule, rule.volumeRule, rule.example === null ? '' : rule.example,
        rule.serialNumber, rule.enable ? 1 : 0, rule.id]);
  }

  /** 上游 count：SQL COUNT(*) */
  async count(): Promise<number> {
    const rs: relationalStore.ResultSet = await this.store.querySql('SELECT COUNT(id) FROM txt_toc_rules');
    try {
      if (!rs.goToNextRow()) return 0;
      return rs.getLong(rs.getColumnIndex('COUNT(id)'));
    } finally {
      rs.close();
    }
  }

  async setEnabled(id: number, enable: boolean): Promise<void> {
    await this.store.executeSql('UPDATE txt_toc_rules SET enable=? WHERE id=?', [enable ? 1 : 0, id]);
  }

  async delete(id: number): Promise<void> {
    await this.store.executeSql('DELETE FROM txt_toc_rules WHERE id=?', [id]);
  }

  async deleteAll(): Promise<void> {
    await this.store.executeSql('DELETE FROM txt_toc_rules');
  }

  /** 上游 deleteDefault()：delete from txtTocRules where id < 0（内置规则 id 为负） */
  async deleteDefault(): Promise<void> {
    await this.store.executeSql('DELETE FROM txt_toc_rules WHERE id<0');
  }

  /** 上游 minOrder：select ifNull(min(serialNumber), 0) from txtTocRules */
  async minOrder(): Promise<number> {
    return await this.scalarOrder('SELECT ifNull(min(serial_number), 0) FROM txt_toc_rules');
  }

  /** 上游 maxOrder：select ifNull(max(serialNumber), 0) from txtTocRules */
  async maxOrder(): Promise<number> {
    return await this.scalarOrder('SELECT ifNull(max(serial_number), 0) FROM txt_toc_rules');
  }

  /** minOrder/maxOrder 共用的单值 SQL 读取（上游两条 @Query 同为 ifNull(...) 语义） */
  private async scalarOrder(sql: string): Promise<number> {
    const rs: relationalStore.ResultSet = await this.store.querySql(sql);
    try {
      if (!rs.goToNextRow()) return 0;
      return rs.getLong(0);
    } finally {
      rs.close();
    }
  }

  private readRow(rs: relationalStore.ResultSet): TxtTocRule {
    const r = new TxtTocRule();
    r.id = rs.getLong(rs.getColumnIndex('id'));
    r.name = rs.getString(rs.getColumnIndex('name'));
    r.chapterRule = rs.getString(rs.getColumnIndex('chapter_rule'));
    r.volumeRule = rs.getString(rs.getColumnIndex('volume_rule'));
    const example: string = rs.getString(rs.getColumnIndex('example'));
    r.example = example.length > 0 ? example : null;
    r.serialNumber = rs.getLong(rs.getColumnIndex('serial_number'));
    r.enable = rs.getLong(rs.getColumnIndex('enable')) !== 0;
    return r;
  }
}
