import { relationalStore } from '@kit.ArkData';
import { CastCharacter } from './entities/CastCharacter';
import { CastCharacterDao } from './dao/CastCharacterDao';

/**
 * CastCharacterDao 的 RDB 实现 —— 上游 data/dao/CastCharacterDao.kt 的 10 个方法逐个对应。
 * 查询 SQL 由上游 @Query 逐字转换（:param → ? 占位符，字符串字面量不参与替换）。
 * 上游 Room 的同步 / Flow 形态在本端统一成 Promise。
 */
export class CastCharacterDaoImpl implements CastCharacterDao {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  async getByBook(bookUrl: string): Promise<CastCharacter[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("SELECT * FROM cast_characters WHERE bookUrl = ? ORDER BY name COLLATE NOCASE, updatedAt", [bookUrl]);
    try {
      const list: CastCharacter[] = [];
      while (rs.goToNextRow()) {
        list.push(CastCharacterDaoImpl.read("CastCharacter", rs) as CastCharacter);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async getById(id: string): Promise<CastCharacter | null> {
    const rs: relationalStore.ResultSet = await this.store.querySql("SELECT * FROM cast_characters WHERE id = ?", [id]);
    try {
      if (!rs.goToNextRow()) {
        return null;
      }
      return CastCharacterDaoImpl.read("CastCharacter", rs) as CastCharacter;
    } finally {
      rs.close();
    }
  }

  async getByName(bookUrl: string, name: string): Promise<CastCharacter[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("SELECT * FROM cast_characters WHERE bookUrl = ? AND name = ?", [bookUrl, name]);
    try {
      const list: CastCharacter[] = [];
      while (rs.goToNextRow()) {
        list.push(CastCharacterDaoImpl.read("CastCharacter", rs) as CastCharacter);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async getAllGlobal(): Promise<CastCharacter[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("SELECT * FROM cast_characters ORDER BY name COLLATE NOCASE", []);
    try {
      const list: CastCharacter[] = [];
      while (rs.goToNextRow()) {
        list.push(CastCharacterDaoImpl.read("CastCharacter", rs) as CastCharacter);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async getBubbleRefs(): Promise<string[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("SELECT bubbleRuleJson FROM cast_characters WHERE bubbleRuleJson <> ''", []);
    try {
      if (!rs.goToNextRow()) {
        return [];
      }
      const list: string[] = [];
      do {
        list.push(rs.getString(0));
      } while (rs.goToNextRow());
      return list;
    } finally {
      rs.close();
    }
  }

  async getByNameAndPool(bookUrl: string, name: string, poolLabel: string): Promise<CastCharacter | null> {
    const rs: relationalStore.ResultSet = await this.store.querySql("SELECT * FROM cast_characters WHERE bookUrl = ? AND name = ? AND poolLabel = ?", [bookUrl, name, poolLabel]);
    try {
      if (!rs.goToNextRow()) {
        return null;
      }
      return CastCharacterDaoImpl.read("CastCharacter", rs) as CastCharacter;
    } finally {
      rs.close();
    }
  }

  async insertIgnore(character: CastCharacter): Promise<number> {
    return CastCharacterDaoImpl.execRowId(this.store, "INSERT OR IGNORE INTO cast_characters(id, bookUrl, name, poolLabel, voiceId, voiceEffect, sortOrder, bubbleRuleJson, createdAt, updatedAt) VALUES(?,?,?,?,?,?,?,?,?,?)", CastCharacterDaoImpl.values(character));
  }

  async update(character: CastCharacter): Promise<void> {
    await this.store.executeSql("UPDATE cast_characters SET bookUrl = ?, name = ?, poolLabel = ?, voiceId = ?, voiceEffect = ?, sortOrder = ?, bubbleRuleJson = ?, createdAt = ?, updatedAt = ? WHERE id = ?", CastCharacterDaoImpl.setValues(character));
  }

  async setSortOrder(id: string, sortOrder: number): Promise<void> {
    await this.store.executeSql("UPDATE cast_characters SET sortOrder = ? WHERE id = ?", [sortOrder, id]);
  }

  async delete(id: string): Promise<void> {
    await this.store.executeSql("DELETE FROM cast_characters WHERE id = ?", [id]);
  }

  /** 行 → 实体：只读结果集里真实存在的列（显式列表查询也可能缺列，缺列保留实体默认值） */
  private static read(entity: string, rs: relationalStore.ResultSet): CastCharacter {
  const m: CastCharacter = new CastCharacter();
  const i0: number = CastCharacterDaoImpl.idx(rs, "id");
  if (i0 >= 0 && !rs.isColumnNull(i0)) {
    m.id = rs.getString(i0);
  }
  const i1: number = CastCharacterDaoImpl.idx(rs, "bookUrl");
  if (i1 >= 0 && !rs.isColumnNull(i1)) {
    m.bookUrl = rs.getString(i1);
  }
  const i2: number = CastCharacterDaoImpl.idx(rs, "name");
  if (i2 >= 0 && !rs.isColumnNull(i2)) {
    m.name = rs.getString(i2);
  }
  const i3: number = CastCharacterDaoImpl.idx(rs, "poolLabel");
  if (i3 >= 0 && !rs.isColumnNull(i3)) {
    m.poolLabel = rs.getString(i3);
  }
  const i4: number = CastCharacterDaoImpl.idx(rs, "voiceId");
  if (i4 >= 0 && !rs.isColumnNull(i4)) {
    m.voiceId = rs.getString(i4);
  }
  const i5: number = CastCharacterDaoImpl.idx(rs, "voiceEffect");
  if (i5 >= 0 && !rs.isColumnNull(i5)) {
    m.voiceEffect = rs.getString(i5);
  }
  const i6: number = CastCharacterDaoImpl.idx(rs, "sortOrder");
  if (i6 >= 0 && !rs.isColumnNull(i6)) {
    m.sortOrder = rs.getLong(i6);
  }
  const i7: number = CastCharacterDaoImpl.idx(rs, "bubbleRuleJson");
  if (i7 >= 0 && !rs.isColumnNull(i7)) {
    m.bubbleRuleJson = rs.getString(i7);
  }
  const i8: number = CastCharacterDaoImpl.idx(rs, "createdAt");
  if (i8 >= 0 && !rs.isColumnNull(i8)) {
    m.createdAt = rs.getLong(i8);
  }
  const i9: number = CastCharacterDaoImpl.idx(rs, "updatedAt");
  if (i9 >= 0 && !rs.isColumnNull(i9)) {
    m.updatedAt = rs.getLong(i9);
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

  /** CastCharacter → 全列绑定值（boolean 落 1/0） */
  private static values(m: CastCharacter): relationalStore.ValueType[] {
    return [m.id, m.bookUrl, m.name, m.poolLabel, m.voiceId, m.voiceEffect, m.sortOrder, m.bubbleRuleJson, m.createdAt, m.updatedAt];
  }

  /** CastCharacter → UPDATE 的 SET 列（主键之外）+ WHERE 主键 */
  private static setValues(m: CastCharacter): relationalStore.ValueType[] {
    return [m.bookUrl, m.name, m.poolLabel, m.voiceId, m.voiceEffect, m.sortOrder, m.bubbleRuleJson, m.createdAt, m.updatedAt, m.id];
  }

  /** CastCharacter → DELETE 的主键绑定值 */
  private static pkValues(m: CastCharacter): relationalStore.ValueType[] {
    return [m.id];
  }

  /** 上游 @Insert 返回 Long 时是 rowid；被 IGNORE 时上游返回 -1。RDB 无返回 rowid 的 API，用 changes() 判定 */
  private static async execRowId(store: relationalStore.RdbStore, sql: string,
    args: relationalStore.ValueType[]): Promise<number> {
    await store.executeSql(sql, args);
    const changed: relationalStore.ResultSet = await store.querySql('SELECT changes()', []);
    let rows: number = 0;
    try {
      if (changed.goToNextRow()) {
        rows = changed.getLong(0);
      }
    } finally {
      changed.close();
    }
    if (rows === 0) {
      return -1;
    }
    const idrs: relationalStore.ResultSet = await store.querySql('SELECT last_insert_rowid()', []);
    try {
      if (!idrs.goToNextRow()) {
        return -1;
      }
      return idrs.getLong(0);
    } finally {
      idrs.close();
    }
  }
}
