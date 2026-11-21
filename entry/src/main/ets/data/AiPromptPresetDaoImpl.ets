import { relationalStore } from '@kit.ArkData';
import { AiPromptPreset } from './entities/AiPromptPreset';
import { AiPromptPresetDao } from './dao/AiPromptPresetDao';

/**
 * AiPromptPresetDao 的 RDB 实现 —— 上游 data/dao/AiPromptPresetDao.kt 的 10 个方法逐个对应。
 * 查询 SQL 由上游 @Query 逐字转换（:param → ? 占位符，字符串字面量不参与替换）。
 * 上游 Room 的同步 / Flow 形态在本端统一成 Promise。
 */
export class AiPromptPresetDaoImpl implements AiPromptPresetDao {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  async getEnabledByTaskType(taskType: string): Promise<AiPromptPreset[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("select * from ai_prompt_presets where taskType = ? and enabled = 1 order by sortNumber, createdAt", [taskType]);
    try {
      const list: AiPromptPreset[] = [];
      while (rs.goToNextRow()) {
        list.push(AiPromptPresetDaoImpl.read("AiPromptPreset", rs) as AiPromptPreset);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async getSync(id: string): Promise<AiPromptPreset | null> {
    const rs: relationalStore.ResultSet = await this.store.querySql("select * from ai_prompt_presets where id = ? limit 1", [id]);
    try {
      if (!rs.goToNextRow()) {
        return null;
      }
      return AiPromptPresetDaoImpl.read("AiPromptPreset", rs) as AiPromptPreset;
    } finally {
      rs.close();
    }
  }

  async getAllByTaskType(taskType: string): Promise<AiPromptPreset[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("select * from ai_prompt_presets where taskType = ?", [taskType]);
    try {
      const list: AiPromptPreset[] = [];
      while (rs.goToNextRow()) {
        list.push(AiPromptPresetDaoImpl.read("AiPromptPreset", rs) as AiPromptPreset);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async countByTaskType(taskType: string): Promise<number> {
    const rs: relationalStore.ResultSet = await this.store.querySql("select count(*) from ai_prompt_presets where taskType = ?", [taskType]);
    try {
      if (!rs.goToNextRow()) {
        return 0;
      }
      return rs.getLong(0);
    } finally {
      rs.close();
    }
  }

  async countByTaskTypeSync(taskType: string): Promise<number> {
    const rs: relationalStore.ResultSet = await this.store.querySql("select count(*) from ai_prompt_presets where taskType = ?", [taskType]);
    try {
      if (!rs.goToNextRow()) {
        return 0;
      }
      return rs.getLong(0);
    } finally {
      rs.close();
    }
  }

  async upsert(preset: AiPromptPreset): Promise<void> {
    await this.store.executeSql("INSERT OR REPLACE INTO ai_prompt_presets(id, taskType, name, instruction, enabled, builtIn, sortNumber, createdAt, updatedAt) VALUES(?,?,?,?,?,?,?,?,?)", AiPromptPresetDaoImpl.values(preset));
  }

  async upsertAll(presets: AiPromptPreset[]): Promise<void> {
    if (presets.length === 0) {
      return;
    }
    // Room 对集合参数按元素展开成多行 VALUES(?,…),(?,…)：占位符与绑定值都跟着长度走。
    const rows: string[] = [];
    const args: relationalStore.ValueType[] = [];
    for (let i: number = 0; i < presets.length; i++) {
      rows.push('(?,?,?,?,?,?,?,?,?)');
      const rowValues: relationalStore.ValueType[] = AiPromptPresetDaoImpl.values(presets[i]);
      for (let j: number = 0; j < rowValues.length; j++) {
        args.push(rowValues[j]);
      }
    }
    await this.store.executeSql("INSERT OR REPLACE INTO ai_prompt_presets(id, taskType, name, instruction, enabled, builtIn, sortNumber, createdAt, updatedAt) VALUES " + rows.join(', '), args);
  }

  async upsertAllSync(presets: AiPromptPreset[]): Promise<void> {
    if (presets.length === 0) {
      return;
    }
    // Room 对集合参数按元素展开成多行 VALUES(?,…),(?,…)：占位符与绑定值都跟着长度走。
    const rows: string[] = [];
    const args: relationalStore.ValueType[] = [];
    for (let i: number = 0; i < presets.length; i++) {
      rows.push('(?,?,?,?,?,?,?,?,?)');
      const rowValues: relationalStore.ValueType[] = AiPromptPresetDaoImpl.values(presets[i]);
      for (let j: number = 0; j < rowValues.length; j++) {
        args.push(rowValues[j]);
      }
    }
    await this.store.executeSql("INSERT OR REPLACE INTO ai_prompt_presets(id, taskType, name, instruction, enabled, builtIn, sortNumber, createdAt, updatedAt) VALUES " + rows.join(', '), args);
  }

  async delete(id: string): Promise<void> {
    await this.store.executeSql("delete from ai_prompt_presets where id = ?", [id]);
  }

  async deleteSync(id: string): Promise<void> {
    await this.store.executeSql("delete from ai_prompt_presets where id = ?", [id]);
  }

  /** 行 → 实体：只读结果集里真实存在的列（显式列表查询也可能缺列，缺列保留实体默认值） */
  private static read(entity: string, rs: relationalStore.ResultSet): AiPromptPreset {
  const m: AiPromptPreset = new AiPromptPreset();
  const i0: number = AiPromptPresetDaoImpl.idx(rs, "id");
  if (i0 >= 0 && !rs.isColumnNull(i0)) {
    m.id = rs.getString(i0);
  }
  const i1: number = AiPromptPresetDaoImpl.idx(rs, "taskType");
  if (i1 >= 0 && !rs.isColumnNull(i1)) {
    m.taskType = rs.getString(i1);
  }
  const i2: number = AiPromptPresetDaoImpl.idx(rs, "name");
  if (i2 >= 0 && !rs.isColumnNull(i2)) {
    m.name = rs.getString(i2);
  }
  const i3: number = AiPromptPresetDaoImpl.idx(rs, "instruction");
  if (i3 >= 0 && !rs.isColumnNull(i3)) {
    m.instruction = rs.getString(i3);
  }
  const i4: number = AiPromptPresetDaoImpl.idx(rs, "enabled");
  if (i4 >= 0 && !rs.isColumnNull(i4)) {
    m.enabled = rs.getLong(i4) !== 0;
  }
  const i5: number = AiPromptPresetDaoImpl.idx(rs, "builtIn");
  if (i5 >= 0 && !rs.isColumnNull(i5)) {
    m.builtIn = rs.getLong(i5) !== 0;
  }
  const i6: number = AiPromptPresetDaoImpl.idx(rs, "sortNumber");
  if (i6 >= 0 && !rs.isColumnNull(i6)) {
    m.sortNumber = rs.getLong(i6);
  }
  const i7: number = AiPromptPresetDaoImpl.idx(rs, "createdAt");
  if (i7 >= 0 && !rs.isColumnNull(i7)) {
    m.createdAt = rs.getLong(i7);
  }
  const i8: number = AiPromptPresetDaoImpl.idx(rs, "updatedAt");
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

  /** AiPromptPreset → 全列绑定值（boolean 落 1/0） */
  private static values(m: AiPromptPreset): relationalStore.ValueType[] {
    return [m.id, m.taskType, m.name, m.instruction, m.enabled ? 1 : 0, m.builtIn ? 1 : 0, m.sortNumber, m.createdAt, m.updatedAt];
  }

  /** AiPromptPreset → UPDATE 的 SET 列（主键之外）+ WHERE 主键 */
  private static setValues(m: AiPromptPreset): relationalStore.ValueType[] {
    return [m.taskType, m.name, m.instruction, m.enabled ? 1 : 0, m.builtIn ? 1 : 0, m.sortNumber, m.createdAt, m.updatedAt, m.id];
  }

  /** AiPromptPreset → DELETE 的主键绑定值 */
  private static pkValues(m: AiPromptPreset): relationalStore.ValueType[] {
    return [m.id];
  }
}
