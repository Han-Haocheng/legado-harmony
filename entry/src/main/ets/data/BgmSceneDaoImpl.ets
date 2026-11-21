import { relationalStore } from '@kit.ArkData';
import { BgmSceneMark } from './entities/BgmSceneMark';
import { BgmSceneDao } from './dao/BgmSceneDao';

/**
 * BgmSceneDao 的 RDB 实现 —— 上游 data/dao/BgmSceneDao.kt 的 7 个方法逐个对应。
 * 查询 SQL 由上游 @Query 逐字转换（:param → ? 占位符，字符串字面量不参与替换）。
 * 上游 Room 的同步 / Flow 形态在本端统一成 Promise。
 */
export class BgmSceneDaoImpl implements BgmSceneDao {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  async getChapter(bookUrl: string, chapterIndex: number): Promise<BgmSceneMark[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("SELECT * FROM bgm_scene_marks WHERE bookUrl = ? AND chapterIndex = ? ORDER BY paragraphOrdinal", [bookUrl, chapterIndex]);
    try {
      const list: BgmSceneMark[] = [];
      while (rs.goToNextRow()) {
        list.push(BgmSceneDaoImpl.read("BgmSceneMark", rs) as BgmSceneMark);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async countForBook(bookUrl: string): Promise<number> {
    const rs: relationalStore.ResultSet = await this.store.querySql("SELECT COUNT(*) FROM bgm_scene_marks WHERE bookUrl = ?", [bookUrl]);
    try {
      if (!rs.goToNextRow()) {
        return 0;
      }
      return rs.getLong(0);
    } finally {
      rs.close();
    }
  }

  async put(mark: BgmSceneMark): Promise<void> {
    await this.store.executeSql("INSERT OR REPLACE INTO bgm_scene_marks(bookUrl, chapterIndex, paragraphOrdinal, poolName, trackName, enabled, volume, createdAt, updatedAt) VALUES(?,?,?,?,?,?,?,?,?)", BgmSceneDaoImpl.values(mark));
  }

  async delete(bookUrl: string, chapterIndex: number, ordinal: number): Promise<void> {
    await this.store.executeSql("DELETE FROM bgm_scene_marks WHERE bookUrl = ? AND chapterIndex = ? AND paragraphOrdinal = ?", [bookUrl, chapterIndex, ordinal]);
  }

  async deleteChapter(bookUrl: string, chapterIndex: number): Promise<void> {
    await this.store.executeSql("DELETE FROM bgm_scene_marks WHERE bookUrl = ? AND chapterIndex = ?", [bookUrl, chapterIndex]);
  }

  async deleteForBook(bookUrl: string): Promise<void> {
    await this.store.executeSql("DELETE FROM bgm_scene_marks WHERE bookUrl = ?", [bookUrl]);
  }

  async renameTrackInPools(oldName: string, newName: string, poolNames: string[], now: number): Promise<void> {
    await this.store.executeSql("UPDATE bgm_scene_marks SET trackName = ?, updatedAt = ?", [newName, now]);
  }

  /** 行 → 实体：只读结果集里真实存在的列（显式列表查询也可能缺列，缺列保留实体默认值） */
  private static read(entity: string, rs: relationalStore.ResultSet): BgmSceneMark {
  const m: BgmSceneMark = new BgmSceneMark();
  const i0: number = BgmSceneDaoImpl.idx(rs, "bookUrl");
  if (i0 >= 0 && !rs.isColumnNull(i0)) {
    m.bookUrl = rs.getString(i0);
  }
  const i1: number = BgmSceneDaoImpl.idx(rs, "chapterIndex");
  if (i1 >= 0 && !rs.isColumnNull(i1)) {
    m.chapterIndex = rs.getLong(i1);
  }
  const i2: number = BgmSceneDaoImpl.idx(rs, "paragraphOrdinal");
  if (i2 >= 0 && !rs.isColumnNull(i2)) {
    m.paragraphOrdinal = rs.getLong(i2);
  }
  const i3: number = BgmSceneDaoImpl.idx(rs, "poolName");
  if (i3 >= 0 && !rs.isColumnNull(i3)) {
    m.poolName = rs.getString(i3);
  }
  const i4: number = BgmSceneDaoImpl.idx(rs, "trackName");
  if (i4 >= 0 && !rs.isColumnNull(i4)) {
    m.trackName = rs.getString(i4);
  }
  const i5: number = BgmSceneDaoImpl.idx(rs, "enabled");
  if (i5 >= 0 && !rs.isColumnNull(i5)) {
    m.enabled = rs.getLong(i5) !== 0;
  }
  const i6: number = BgmSceneDaoImpl.idx(rs, "volume");
  if (i6 >= 0 && !rs.isColumnNull(i6)) {
    m.volume = rs.getDouble(i6);
  }
  const i7: number = BgmSceneDaoImpl.idx(rs, "createdAt");
  if (i7 >= 0 && !rs.isColumnNull(i7)) {
    m.createdAt = rs.getLong(i7);
  }
  const i8: number = BgmSceneDaoImpl.idx(rs, "updatedAt");
  if (i8 >= 0 && !rs.isColumnNull(i8)) {
    m.updatedAt = rs.getLong(i8);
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

  /** BgmSceneMark → 全列绑定值（boolean 落 1/0） */
  private static values(m: BgmSceneMark): relationalStore.ValueType[] {
    return [m.bookUrl, m.chapterIndex, m.paragraphOrdinal, m.poolName, m.trackName, m.enabled ? 1 : 0, m.volume, m.createdAt, m.updatedAt];
  }

  /** BgmSceneMark → UPDATE 的 SET 列（主键之外）+ WHERE 主键 */
  private static setValues(m: BgmSceneMark): relationalStore.ValueType[] {
    return [m.poolName, m.trackName, m.enabled ? 1 : 0, m.volume, m.createdAt, m.updatedAt, m.bookUrl, m.chapterIndex, m.paragraphOrdinal];
  }

  /** BgmSceneMark → DELETE 的主键绑定值 */
  private static pkValues(m: BgmSceneMark): relationalStore.ValueType[] {
    return [m.bookUrl, m.chapterIndex, m.paragraphOrdinal];
  }
}
