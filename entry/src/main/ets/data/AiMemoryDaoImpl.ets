import { relationalStore } from '@kit.ArkData';
import { AiMemory } from './entities/AiMemory';
import { AiMemoryDao } from './dao/AiMemoryDao';

/**
 * AiMemoryDao 的 RDB 实现 —— 上游 data/dao/AiMemoryDao.kt 的 7 个方法逐个对应。
 * 查询 SQL 由上游 @Query 逐字转换（:param → ? 占位符，字符串字面量不参与替换）。
 * 上游 Room 的同步 / Flow 形态在本端统一成 Promise。
 */
export class AiMemoryDaoImpl implements AiMemoryDao {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  async observeByConversation(conversationId: string): Promise<AiMemory[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("SELECT * FROM ai_memory WHERE conversationId = ? ORDER BY updatedAt DESC", [conversationId]);
    try {
      const list: AiMemory[] = [];
      while (rs.goToNextRow()) {
        list.push(AiMemoryDaoImpl.read("AiMemory", rs) as AiMemory);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async observeGlobal(): Promise<AiMemory[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("SELECT * FROM ai_memory WHERE conversationId = '' ORDER BY updatedAt DESC", []);
    try {
      const list: AiMemory[] = [];
      while (rs.goToNextRow()) {
        list.push(AiMemoryDaoImpl.read("AiMemory", rs) as AiMemory);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async getByConversation(conversationId: string): Promise<AiMemory[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("SELECT * FROM ai_memory WHERE conversationId = ?", [conversationId]);
    try {
      const list: AiMemory[] = [];
      while (rs.goToNextRow()) {
        list.push(AiMemoryDaoImpl.read("AiMemory", rs) as AiMemory);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async getGlobal(): Promise<AiMemory[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("SELECT * FROM ai_memory WHERE conversationId = ''", []);
    try {
      const list: AiMemory[] = [];
      while (rs.goToNextRow()) {
        list.push(AiMemoryDaoImpl.read("AiMemory", rs) as AiMemory);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async upsert(memory: AiMemory): Promise<void> {
    await this.store.executeSql("INSERT OR REPLACE INTO ai_memory(conversationId, key, value, updatedAt) VALUES(?,?,?,?)", AiMemoryDaoImpl.values(memory));
  }

  async delete(conversationId: string, key: string): Promise<void> {
    await this.store.executeSql("DELETE FROM ai_memory WHERE conversationId = ? AND `key` = ?", [conversationId, key]);
  }

  async deleteAllForConversation(conversationId: string): Promise<void> {
    await this.store.executeSql("DELETE FROM ai_memory WHERE conversationId = ?", [conversationId]);
  }

  /** 行 → 实体：只读结果集里真实存在的列（显式列表查询也可能缺列，缺列保留实体默认值） */
  private static read(entity: string, rs: relationalStore.ResultSet): AiMemory {
  const m: AiMemory = new AiMemory();
  const i0: number = AiMemoryDaoImpl.idx(rs, "conversationId");
  if (i0 >= 0 && !rs.isColumnNull(i0)) {
    m.conversationId = rs.getString(i0);
  }
  const i1: number = AiMemoryDaoImpl.idx(rs, "key");
  if (i1 >= 0 && !rs.isColumnNull(i1)) {
    m.key = rs.getString(i1);
  }
  const i2: number = AiMemoryDaoImpl.idx(rs, "value");
  if (i2 >= 0 && !rs.isColumnNull(i2)) {
    m.value = rs.getString(i2);
  }
  const i3: number = AiMemoryDaoImpl.idx(rs, "updatedAt");
  if (i3 >= 0 && !rs.isColumnNull(i3)) {
    m.updatedAt = rs.getLong(i3);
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

  /** AiMemory → 全列绑定值（boolean 落 1/0） */
  private static values(m: AiMemory): relationalStore.ValueType[] {
    return [m.conversationId, m.key, m.value, m.updatedAt];
  }

  /** AiMemory → UPDATE 的 SET 列（主键之外）+ WHERE 主键 */
  private static setValues(m: AiMemory): relationalStore.ValueType[] {
    return [m.value, m.updatedAt, m.conversationId, m.key];
  }

  /** AiMemory → DELETE 的主键绑定值 */
  private static pkValues(m: AiMemory): relationalStore.ValueType[] {
    return [m.conversationId, m.key];
  }
}
