import { relationalStore } from '@kit.ArkData';
import { TxtTocRule } from '../model/TxtTocRule';
import { TxtTocRuleRepository } from './TxtTocRuleRepository';

const COLUMNS: string = 'id, name, chapter_rule, volume_rule, example, serial_number, enable';

/** txt_toc_rules 表的 RDB 实现。列名与上游实体字段一一对应。 */
export class TxtTocRuleRepositoryImpl implements TxtTocRuleRepository {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  async queryAll(): Promise<TxtTocRule[]> {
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

  async insert(rule: TxtTocRule): Promise<void> {
    await this.store.executeSql(
      'INSERT OR REPLACE INTO txt_toc_rules(' + COLUMNS + ') VALUES(?,?,?,?,?,?,?)',
      [rule.id > 0 ? rule.id : Date.now(), rule.name, rule.chapterRule, rule.volumeRule,
        rule.example === null ? '' : rule.example, rule.serialNumber, rule.enable ? 1 : 0]);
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
