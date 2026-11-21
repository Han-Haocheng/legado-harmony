import { relationalStore } from '@kit.ArkData';
import { Cache } from './entities/Cache';
import { CacheDao } from './dao/CacheDao';

/**
 * CacheDao 的 RDB 实现 —— 上游 data/dao/CacheDao.kt 的 6 个方法逐个对应。
 * 查询 SQL 由上游 @Query 逐字转换（:param → ? 占位符，字符串字面量不参与替换）。
 * 上游 Room 的同步 / Flow 形态在本端统一成 Promise。
 *
 * 上游重载 → 本端改名（ArkTS 不支持同名重载）：
 *   get(key: String): Cache?            → get(key)
 *   get(key: String, now: Long): String? → getValue(key, now)
 */
export class CacheDaoImpl implements CacheDao {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  async get(key: string): Promise<Cache | null> {
    const rs: relationalStore.ResultSet = await this.store.querySql("select * from caches where `key` = ?", [key]);
    try {
      if (!rs.goToNextRow()) {
        return null;
      }
      return CacheDaoImpl.read("Cache", rs) as Cache;
    } finally {
      rs.close();
    }
  }

  async getValue(key: string, now: number): Promise<string | null> {
    const rs: relationalStore.ResultSet = await this.store.querySql("select value from caches where `key` = ? and (deadline = 0 or deadline > ?)", [key, now]);
    try {
      if (!rs.goToNextRow()) {
        return null;
      }
      return rs.isColumnNull(0) ? null : rs.getString(0);
    } finally {
      rs.close();
    }
  }

  async insert(cache: Cache): Promise<void> {
    await this.store.executeSql("INSERT OR REPLACE INTO caches(key, value, deadline) VALUES(?,?,?)", CacheDaoImpl.values(cache));
  }

  async delete(key: string): Promise<void> {
    await this.store.executeSql("delete from caches where `key` = ?", [key]);
  }

  async deleteSourceVariables(key: string): Promise<void> {
    await this.store.executeSql("delete from caches where `key` like 'v_' || ? || '_%' or `key` = 'userInfo_' || ? or `key` = 'loginHeader_' || ? or `key` = 'sourceVariable_' || ?", [key]);
  }

  async clearDeadline(now: number): Promise<void> {
    await this.store.executeSql("delete from caches where deadline > 0 and deadline < ?", [now]);
  }

  /** 行 → 实体：只读结果集里真实存在的列（显式列表查询也可能缺列，缺列保留实体默认值） */
  private static read(entity: string, rs: relationalStore.ResultSet): Cache {
  const m: Cache = new Cache();
  const i0: number = CacheDaoImpl.idx(rs, "key");
  if (i0 >= 0 && !rs.isColumnNull(i0)) {
    m.key = rs.getString(i0);
  }
  const i1: number = CacheDaoImpl.idx(rs, "value");
  if (i1 >= 0 && !rs.isColumnNull(i1)) {
    m.value = rs.getString(i1);
  }
  const i2: number = CacheDaoImpl.idx(rs, "deadline");
  if (i2 >= 0 && !rs.isColumnNull(i2)) {
    m.deadline = rs.getLong(i2);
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

  /** Cache → 全列绑定值（boolean 落 1/0） */
  private static values(m: Cache): relationalStore.ValueType[] {
    return [m.key, m.value, m.deadline];
  }

  /** Cache → UPDATE 的 SET 列（主键之外）+ WHERE 主键 */
  private static setValues(m: Cache): relationalStore.ValueType[] {
    return [m.value, m.deadline, m.key];
  }

  /** Cache → DELETE 的主键绑定值 */
  private static pkValues(m: Cache): relationalStore.ValueType[] {
    return [m.key];
  }
}
