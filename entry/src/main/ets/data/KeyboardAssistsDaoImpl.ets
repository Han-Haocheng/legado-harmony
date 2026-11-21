import { relationalStore } from '@kit.ArkData';
import { KeyboardAssist } from './entities/KeyboardAssist';
import { KeyboardAssistsDao } from './dao/KeyboardAssistsDao';

/**
 * KeyboardAssistsDao 的 RDB 实现 —— 上游 data/dao/KeyboardAssistsDao.kt 的 5 个方法逐个对应。
 * 查询 SQL 由上游 @Query 逐字转换（:param → ? 占位符，字符串字面量不参与替换）。
 * 上游 Room 的同步 / Flow 形态在本端统一成 Promise。
 */
export class KeyboardAssistsDaoImpl implements KeyboardAssistsDao {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  async getByType(type: number): Promise<KeyboardAssist[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("select * from keyboardAssists where type = ? order by serialNo", [type]);
    try {
      const list: KeyboardAssist[] = [];
      while (rs.goToNextRow()) {
        list.push(KeyboardAssistsDaoImpl.read("KeyboardAssist", rs) as KeyboardAssist);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowByType(type: number): Promise<KeyboardAssist[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("select * from keyboardAssists where type = ? order by serialNo", [type]);
    try {
      const list: KeyboardAssist[] = [];
      while (rs.goToNextRow()) {
        list.push(KeyboardAssistsDaoImpl.read("KeyboardAssist", rs) as KeyboardAssist);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async insert(keyboardAssist: KeyboardAssist): Promise<void> {
    await this.store.executeSql("INSERT OR REPLACE INTO keyboardAssists(type, key, value, serialNo) VALUES(?,?,?,?)", KeyboardAssistsDaoImpl.values(keyboardAssist));
  }

  async update(keyboardAssist: KeyboardAssist): Promise<void> {
    await this.store.executeSql("UPDATE keyboardAssists SET value = ?, serialNo = ? WHERE type = ? AND key = ?", KeyboardAssistsDaoImpl.setValues(keyboardAssist));
  }

  async delete(keyboardAssist: KeyboardAssist): Promise<void> {
    await this.store.executeSql("DELETE FROM keyboardAssists WHERE type = ? AND key = ?", KeyboardAssistsDaoImpl.pkValues(keyboardAssist));
  }

  /** 行 → 实体：只读结果集里真实存在的列（显式列表查询也可能缺列，缺列保留实体默认值） */
  private static read(entity: string, rs: relationalStore.ResultSet): KeyboardAssist {
  const m: KeyboardAssist = new KeyboardAssist();
  const i0: number = KeyboardAssistsDaoImpl.idx(rs, "type");
  if (i0 >= 0 && !rs.isColumnNull(i0)) {
    m.type = rs.getLong(i0);
  }
  const i1: number = KeyboardAssistsDaoImpl.idx(rs, "key");
  if (i1 >= 0 && !rs.isColumnNull(i1)) {
    m.key = rs.getString(i1);
  }
  const i2: number = KeyboardAssistsDaoImpl.idx(rs, "value");
  if (i2 >= 0 && !rs.isColumnNull(i2)) {
    m.value = rs.getString(i2);
  }
  const i3: number = KeyboardAssistsDaoImpl.idx(rs, "serialNo");
  if (i3 >= 0 && !rs.isColumnNull(i3)) {
    m.serialNo = rs.getLong(i3);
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

  /** KeyboardAssist → 全列绑定值（boolean 落 1/0） */
  private static values(m: KeyboardAssist): relationalStore.ValueType[] {
    return [m.type, m.key, m.value, m.serialNo];
  }

  /** KeyboardAssist → UPDATE 的 SET 列（主键之外）+ WHERE 主键 */
  private static setValues(m: KeyboardAssist): relationalStore.ValueType[] {
    return [m.value, m.serialNo, m.type, m.key];
  }

  /** KeyboardAssist → DELETE 的主键绑定值 */
  private static pkValues(m: KeyboardAssist): relationalStore.ValueType[] {
    return [m.type, m.key];
  }
}
