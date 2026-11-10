import { relationalStore } from '@kit.ArkData';
import { TxtTocRule } from '../model/TxtTocRule';
import { TxtTocRuleRepository } from './TxtTocRuleRepository';

const COLUMNS: string = 'id, name, rule, enable, serial_number';

/** txt_toc_rules 表的 RDB 实现。 */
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
      'INSERT INTO txt_toc_rules(name, rule, enable, serial_number) VALUES(?,?,?,?)',
      [rule.name, rule.rule, rule.enable ? 1 : 0, rule.serialNumber]);
  }

  async deleteAll(): Promise<void> {
    await this.store.executeSql('DELETE FROM txt_toc_rules');
  }

  private readRow(rs: relationalStore.ResultSet): TxtTocRule {
    const r = new TxtTocRule();
    r.id = rs.getLong(rs.getColumnIndex('id'));
    r.name = rs.getString(rs.getColumnIndex('name'));
    r.rule = rs.getString(rs.getColumnIndex('rule'));
    r.enable = rs.getLong(rs.getColumnIndex('enable')) !== 0;
    r.serialNumber = rs.getLong(rs.getColumnIndex('serial_number'));
    return r;
  }
}
