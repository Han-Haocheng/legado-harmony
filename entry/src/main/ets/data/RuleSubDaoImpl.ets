import { relationalStore } from '@kit.ArkData';
import { RuleSub } from './entities/RuleSub';
import { RuleSubDao } from './dao/RuleSubDao';

/**
 * RuleSubDao 的 RDB 实现 —— 上游 data/dao/RuleSubDao.kt 的 5 个方法逐个对应。
 * 查询 SQL 由上游 @Query 逐字转换（:param → ? 占位符，字符串字面量不参与替换）。
 * 上游 Room 的同步 / Flow 形态在本端统一成 Promise。
 */
export class RuleSubDaoImpl implements RuleSubDao {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  async flowAll(): Promise<RuleSub[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("select * from ruleSubs order by customOrder", []);
    try {
      const list: RuleSub[] = [];
      while (rs.goToNextRow()) {
        list.push(RuleSubDaoImpl.read("RuleSub", rs) as RuleSub);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async findByUrl(url: string): Promise<RuleSub | null> {
    const rs: relationalStore.ResultSet = await this.store.querySql("select * from ruleSubs where url = ?", [url]);
    try {
      if (!rs.goToNextRow()) {
        return null;
      }
      return RuleSubDaoImpl.read("RuleSub", rs) as RuleSub;
    } finally {
      rs.close();
    }
  }

  async insert(ruleSub: RuleSub): Promise<void> {
    await this.store.executeSql("INSERT OR REPLACE INTO ruleSubs(id, name, url, type, customOrder, autoUpdate, `update`) VALUES(?,?,?,?,?,?,?)", RuleSubDaoImpl.values(ruleSub));
  }

  async delete(ruleSub: RuleSub): Promise<void> {
    await this.store.executeSql("DELETE FROM ruleSubs WHERE id = ?", RuleSubDaoImpl.pkValues(ruleSub));
  }

  async update(ruleSub: RuleSub): Promise<void> {
    await this.store.executeSql("UPDATE ruleSubs SET name = ?, url = ?, type = ?, customOrder = ?, autoUpdate = ?, `update` = ? WHERE id = ?", RuleSubDaoImpl.setValues(ruleSub));
  }

  /** 行 → 实体：只读结果集里真实存在的列（显式列表查询也可能缺列，缺列保留实体默认值） */
  private static read(entity: string, rs: relationalStore.ResultSet): RuleSub {
  const m: RuleSub = new RuleSub();
  const i0: number = RuleSubDaoImpl.idx(rs, "id");
  if (i0 >= 0 && !rs.isColumnNull(i0)) {
    m.id = rs.getLong(i0);
  }
  const i1: number = RuleSubDaoImpl.idx(rs, "name");
  if (i1 >= 0 && !rs.isColumnNull(i1)) {
    m.name = rs.getString(i1);
  }
  const i2: number = RuleSubDaoImpl.idx(rs, "url");
  if (i2 >= 0 && !rs.isColumnNull(i2)) {
    m.url = rs.getString(i2);
  }
  const i3: number = RuleSubDaoImpl.idx(rs, "type");
  if (i3 >= 0 && !rs.isColumnNull(i3)) {
    m.type = rs.getLong(i3);
  }
  const i4: number = RuleSubDaoImpl.idx(rs, "customOrder");
  if (i4 >= 0 && !rs.isColumnNull(i4)) {
    m.customOrder = rs.getLong(i4);
  }
  const i5: number = RuleSubDaoImpl.idx(rs, "autoUpdate");
  if (i5 >= 0 && !rs.isColumnNull(i5)) {
    m.autoUpdate = rs.getLong(i5) !== 0;
  }
  const i6: number = RuleSubDaoImpl.idx(rs, "update");
  if (i6 >= 0 && !rs.isColumnNull(i6)) {
    m.update = rs.getLong(i6);
  }
  return m;
  }

  private static idx(rs: relationalStore.ResultSet, column: string): number {
    try {
      return rs.getColumnIndex(column);
    } catch (err) {
      return -1;
    }
  }

  /** RuleSub → 全列绑定值（boolean 落 1/0） */
  private static values(m: RuleSub): relationalStore.ValueType[] {
    return [m.id, m.name, m.url, m.type, m.customOrder, m.autoUpdate ? 1 : 0, m.update];
  }

  /** RuleSub → UPDATE 的 SET 列（主键之外）+ WHERE 主键 */
  private static setValues(m: RuleSub): relationalStore.ValueType[] {
    return [m.name, m.url, m.type, m.customOrder, m.autoUpdate ? 1 : 0, m.update, m.id];
  }

  /** RuleSub → DELETE 的主键绑定值 */
  private static pkValues(m: RuleSub): relationalStore.ValueType[] {
    return [m.id];
  }
}
