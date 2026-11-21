import { relationalStore } from '@kit.ArkData';
import { HomepageCustomSet } from './entities/HomepageCustomSet';
import { HomepageCustomSetDao } from './dao/HomepageCustomSetDao';

/**
 * HomepageCustomSetDao 的 RDB 实现 —— 上游 data/dao/HomepageCustomSetDao.kt 的 9 个方法逐个对应。
 * 查询 SQL 由上游 @Query 逐字转换（:param → ? 占位符，字符串字面量不参与替换）。
 * 上游 Room 的同步 / Flow 形态在本端统一成 Promise。
 */
export class HomepageCustomSetDaoImpl implements HomepageCustomSetDao {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  async flowAll(): Promise<HomepageCustomSet[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("SELECT * FROM homepage_custom_sets ORDER BY sortOrder ASC", []);
    try {
      const list: HomepageCustomSet[] = [];
      while (rs.goToNextRow()) {
        list.push(HomepageCustomSetDaoImpl.read("HomepageCustomSet", rs) as HomepageCustomSet);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async getById(id: string): Promise<HomepageCustomSet | null> {
    const rs: relationalStore.ResultSet = await this.store.querySql("SELECT * FROM homepage_custom_sets WHERE id = ?", [id]);
    try {
      if (!rs.goToNextRow()) {
        return null;
      }
      return HomepageCustomSetDaoImpl.read("HomepageCustomSet", rs) as HomepageCustomSet;
    } finally {
      rs.close();
    }
  }

  async upsert(customSet: HomepageCustomSet): Promise<void> {
    await this.store.executeSql("INSERT OR REPLACE INTO homepage_custom_sets(id, name, sortOrder) VALUES(?,?,?)", HomepageCustomSetDaoImpl.values(customSet));
  }

  async rename(id: string, name: string): Promise<void> {
    await this.store.executeSql("UPDATE homepage_custom_sets SET name = ? WHERE id = ?", [name, id]);
  }

  async setSortOrder(id: string, order: number): Promise<void> {
    await this.store.executeSql("UPDATE homepage_custom_sets SET sortOrder = ? WHERE id = ?", [order, id]);
  }

  async delete(id: string): Promise<void> {
    await this.store.executeSql("DELETE FROM homepage_custom_sets WHERE id = ?", [id]);
  }

  async getAll(): Promise<HomepageCustomSet[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("SELECT * FROM homepage_custom_sets ORDER BY sortOrder ASC", []);
    try {
      const list: HomepageCustomSet[] = [];
      while (rs.goToNextRow()) {
        list.push(HomepageCustomSetDaoImpl.read("HomepageCustomSet", rs) as HomepageCustomSet);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async deleteAll(): Promise<void> {
    await this.store.executeSql("DELETE FROM homepage_custom_sets", []);
  }

  async insertAll(sets: HomepageCustomSet[]): Promise<void> {
    if (sets.length === 0) {
      return;
    }
    // Room 对集合参数按元素展开成多行 VALUES(?,…),(?,…)：占位符与绑定值都跟着长度走。
    const rows: string[] = [];
    const args: relationalStore.ValueType[] = [];
    for (let i: number = 0; i < sets.length; i++) {
      rows.push('(?,?,?)');
      const rowValues: relationalStore.ValueType[] = HomepageCustomSetDaoImpl.values(sets[i]);
      for (let j: number = 0; j < rowValues.length; j++) {
        args.push(rowValues[j]);
      }
    }
    await this.store.executeSql("INSERT OR REPLACE INTO homepage_custom_sets(id, name, sortOrder) VALUES " + rows.join(', '), args);
  }

  /** 行 → 实体：只读结果集里真实存在的列（显式列表查询也可能缺列，缺列保留实体默认值） */
  private static read(entity: string, rs: relationalStore.ResultSet): HomepageCustomSet {
  const m: HomepageCustomSet = new HomepageCustomSet();
  const i0: number = HomepageCustomSetDaoImpl.idx(rs, "id");
  if (i0 >= 0 && !rs.isColumnNull(i0)) {
    m.id = rs.getString(i0);
  }
  const i1: number = HomepageCustomSetDaoImpl.idx(rs, "name");
  if (i1 >= 0 && !rs.isColumnNull(i1)) {
    m.name = rs.getString(i1);
  }
  const i2: number = HomepageCustomSetDaoImpl.idx(rs, "sortOrder");
  if (i2 >= 0 && !rs.isColumnNull(i2)) {
    m.sortOrder = rs.getLong(i2);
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

  /** HomepageCustomSet → 全列绑定值（boolean 落 1/0） */
  private static values(m: HomepageCustomSet): relationalStore.ValueType[] {
    return [m.id, m.name, m.sortOrder];
  }

  /** HomepageCustomSet → UPDATE 的 SET 列（主键之外）+ WHERE 主键 */
  private static setValues(m: HomepageCustomSet): relationalStore.ValueType[] {
    return [m.name, m.sortOrder, m.id];
  }

  /** HomepageCustomSet → DELETE 的主键绑定值 */
  private static pkValues(m: HomepageCustomSet): relationalStore.ValueType[] {
    return [m.id];
  }
}
