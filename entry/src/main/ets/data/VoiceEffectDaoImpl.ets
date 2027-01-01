import { relationalStore } from '@kit.ArkData';
import { VoiceEffectPreset } from './entities/VoiceEffectPreset';
import { VoiceEffectDao } from './dao/VoiceEffectDao';

/**
 * VoiceEffectDao 的 RDB 实现 —— 上游 data/dao/VoiceEffectDao.kt 的 7 个方法逐个对应。
 * 查询 SQL 由上游 @Query 逐字转换（:param → ? 占位符，字符串字面量不参与替换）。
 * 上游 Room 的同步 / Flow 形态在本端统一成 Promise。
 */
export class VoiceEffectDaoImpl implements VoiceEffectDao {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  async getAll(): Promise<VoiceEffectPreset[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("SELECT * FROM voice_effect_presets ORDER BY `order`, name COLLATE NOCASE", []);
    try {
      const list: VoiceEffectPreset[] = [];
      while (rs.goToNextRow()) {
        list.push(VoiceEffectDaoImpl.read("VoiceEffectPreset", rs) as VoiceEffectPreset);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async getOne(name: string): Promise<VoiceEffectPreset | null> {
    const rs: relationalStore.ResultSet = await this.store.querySql("SELECT * FROM voice_effect_presets WHERE name = ?", [name]);
    try {
      if (!rs.goToNextRow()) {
        return null;
      }
      return VoiceEffectDaoImpl.read("VoiceEffectPreset", rs) as VoiceEffectPreset;
    } finally {
      rs.close();
    }
  }

  async count(): Promise<number> {
    const rs: relationalStore.ResultSet = await this.store.querySql("SELECT COUNT(*) FROM voice_effect_presets", []);
    try {
      if (!rs.goToNextRow()) {
        return 0;
      }
      return rs.getLong(0);
    } finally {
      rs.close();
    }
  }

  async insertIgnore(preset: VoiceEffectPreset): Promise<number> {
    return VoiceEffectDaoImpl.execRowId(this.store, "INSERT OR IGNORE INTO voice_effect_presets(name, pitch, speed, reverbPreset, metal, enabled, `order`, builtin, createdAt, updatedAt) VALUES(?,?,?,?,?,?,?,?,?,?)", VoiceEffectDaoImpl.values(preset));
  }

  async insert(preset: VoiceEffectPreset): Promise<void> {
    await this.store.executeSql("INSERT OR REPLACE INTO voice_effect_presets(name, pitch, speed, reverbPreset, metal, enabled, `order`, builtin, createdAt, updatedAt) VALUES(?,?,?,?,?,?,?,?,?,?)", VoiceEffectDaoImpl.values(preset));
  }

  async update(preset: VoiceEffectPreset): Promise<void> {
    await this.store.executeSql("UPDATE voice_effect_presets SET pitch = ?, speed = ?, reverbPreset = ?, metal = ?, enabled = ?, `order` = ?, builtin = ?, createdAt = ?, updatedAt = ? WHERE name = ?", VoiceEffectDaoImpl.setValues(preset));
  }

  async deleteByName(name: string): Promise<void> {
    await this.store.executeSql("DELETE FROM voice_effect_presets WHERE name = ?", [name]);
  }

  /** 行 → 实体：只读结果集里真实存在的列（显式列表查询也可能缺列，缺列保留实体默认值） */
  private static read(entity: string, rs: relationalStore.ResultSet): VoiceEffectPreset {
  const m: VoiceEffectPreset = new VoiceEffectPreset();
  const i0: number = VoiceEffectDaoImpl.idx(rs, "name");
  if (i0 >= 0 && !rs.isColumnNull(i0)) {
    m.name = rs.getString(i0);
  }
  const i1: number = VoiceEffectDaoImpl.idx(rs, "pitch");
  if (i1 >= 0 && !rs.isColumnNull(i1)) {
    m.pitch = rs.getDouble(i1);
  }
  const i2: number = VoiceEffectDaoImpl.idx(rs, "speed");
  if (i2 >= 0 && !rs.isColumnNull(i2)) {
    m.speed = rs.getDouble(i2);
  }
  const i3: number = VoiceEffectDaoImpl.idx(rs, "reverbPreset");
  if (i3 >= 0 && !rs.isColumnNull(i3)) {
    m.reverbPreset = rs.getLong(i3);
  }
  const i4: number = VoiceEffectDaoImpl.idx(rs, "metal");
  if (i4 >= 0 && !rs.isColumnNull(i4)) {
    m.metal = rs.getLong(i4) !== 0;
  }
  const i5: number = VoiceEffectDaoImpl.idx(rs, "enabled");
  if (i5 >= 0 && !rs.isColumnNull(i5)) {
    m.enabled = rs.getLong(i5) !== 0;
  }
  const i6: number = VoiceEffectDaoImpl.idx(rs, "order");
  if (i6 >= 0 && !rs.isColumnNull(i6)) {
    m.order = rs.getLong(i6);
  }
  const i7: number = VoiceEffectDaoImpl.idx(rs, "builtin");
  if (i7 >= 0 && !rs.isColumnNull(i7)) {
    m.builtin = rs.getLong(i7) !== 0;
  }
  const i8: number = VoiceEffectDaoImpl.idx(rs, "createdAt");
  if (i8 >= 0 && !rs.isColumnNull(i8)) {
    m.createdAt = rs.getLong(i8);
  }
  const i9: number = VoiceEffectDaoImpl.idx(rs, "updatedAt");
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

  /** VoiceEffectPreset → 全列绑定值（boolean 落 1/0） */
  private static values(m: VoiceEffectPreset): relationalStore.ValueType[] {
    return [m.name, m.pitch, m.speed, m.reverbPreset, m.metal ? 1 : 0, m.enabled ? 1 : 0, m.order, m.builtin ? 1 : 0, m.createdAt, m.updatedAt];
  }

  /** VoiceEffectPreset → UPDATE 的 SET 列（主键之外）+ WHERE 主键 */
  private static setValues(m: VoiceEffectPreset): relationalStore.ValueType[] {
    return [m.pitch, m.speed, m.reverbPreset, m.metal ? 1 : 0, m.enabled ? 1 : 0, m.order, m.builtin ? 1 : 0, m.createdAt, m.updatedAt, m.name];
  }

  /** VoiceEffectPreset → DELETE 的主键绑定值 */
  private static pkValues(m: VoiceEffectPreset): relationalStore.ValueType[] {
    return [m.name];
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
