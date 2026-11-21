import { relationalStore } from '@kit.ArkData';
import { CloudTtsEngineEntity } from './entities/CloudTtsEngineEntity';
import { CloudTtsEngineDao } from './dao/CloudTtsEngineDao';

/**
 * CloudTtsEngineDao 的 RDB 实现 —— 上游 data/dao/CloudTtsEngineDao.kt 的 5 个方法逐个对应。
 * 查询 SQL 由上游 @Query 逐字转换（:param → ? 占位符，字符串字面量不参与替换）。
 * 上游 Room 的同步 / Flow 形态在本端统一成 Promise。
 */
export class CloudTtsEngineDaoImpl implements CloudTtsEngineDao {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  async observeAll(): Promise<CloudTtsEngineEntity[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("select * from cloud_tts_engines order by enabled desc, name collate nocase", []);
    try {
      const list: CloudTtsEngineEntity[] = [];
      while (rs.goToNextRow()) {
        list.push(CloudTtsEngineDaoImpl.read("CloudTtsEngineEntity", rs) as CloudTtsEngineEntity);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async getAll(): Promise<CloudTtsEngineEntity[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("select * from cloud_tts_engines order by enabled desc, name collate nocase", []);
    try {
      const list: CloudTtsEngineEntity[] = [];
      while (rs.goToNextRow()) {
        list.push(CloudTtsEngineDaoImpl.read("CloudTtsEngineEntity", rs) as CloudTtsEngineEntity);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async get(id: string): Promise<CloudTtsEngineEntity | null> {
    const rs: relationalStore.ResultSet = await this.store.querySql("select * from cloud_tts_engines where id = ? limit 1", [id]);
    try {
      if (!rs.goToNextRow()) {
        return null;
      }
      return CloudTtsEngineDaoImpl.read("CloudTtsEngineEntity", rs) as CloudTtsEngineEntity;
    } finally {
      rs.close();
    }
  }

  async upsert(engine: CloudTtsEngineEntity): Promise<void> {
    await this.store.executeSql("INSERT OR REPLACE INTO cloud_tts_engines(id, name, provider, baseUrl, apiKey, secretKey, region, appId, model, optionsJson, enabled, createdAt, updatedAt) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?)", CloudTtsEngineDaoImpl.values(engine));
  }

  async delete(engine: CloudTtsEngineEntity): Promise<void> {
    await this.store.executeSql("DELETE FROM cloud_tts_engines WHERE id = ?", CloudTtsEngineDaoImpl.pkValues(engine));
  }

  /** 行 → 实体：只读结果集里真实存在的列（显式列表查询也可能缺列，缺列保留实体默认值） */
  private static read(entity: string, rs: relationalStore.ResultSet): CloudTtsEngineEntity {
  const m: CloudTtsEngineEntity = new CloudTtsEngineEntity();
  const i0: number = CloudTtsEngineDaoImpl.idx(rs, "id");
  if (i0 >= 0 && !rs.isColumnNull(i0)) {
    m.id = rs.getString(i0);
  }
  const i1: number = CloudTtsEngineDaoImpl.idx(rs, "name");
  if (i1 >= 0 && !rs.isColumnNull(i1)) {
    m.name = rs.getString(i1);
  }
  const i2: number = CloudTtsEngineDaoImpl.idx(rs, "provider");
  if (i2 >= 0 && !rs.isColumnNull(i2)) {
    m.provider = rs.getString(i2);
  }
  const i3: number = CloudTtsEngineDaoImpl.idx(rs, "baseUrl");
  if (i3 >= 0 && !rs.isColumnNull(i3)) {
    m.baseUrl = rs.getString(i3);
  }
  const i4: number = CloudTtsEngineDaoImpl.idx(rs, "apiKey");
  if (i4 >= 0 && !rs.isColumnNull(i4)) {
    m.apiKey = rs.getString(i4);
  }
  const i5: number = CloudTtsEngineDaoImpl.idx(rs, "secretKey");
  if (i5 >= 0 && !rs.isColumnNull(i5)) {
    m.secretKey = rs.getString(i5);
  }
  const i6: number = CloudTtsEngineDaoImpl.idx(rs, "region");
  if (i6 >= 0 && !rs.isColumnNull(i6)) {
    m.region = rs.getString(i6);
  }
  const i7: number = CloudTtsEngineDaoImpl.idx(rs, "appId");
  if (i7 >= 0 && !rs.isColumnNull(i7)) {
    m.appId = rs.getString(i7);
  }
  const i8: number = CloudTtsEngineDaoImpl.idx(rs, "model");
  if (i8 >= 0 && !rs.isColumnNull(i8)) {
    m.model = rs.getString(i8);
  }
  const i9: number = CloudTtsEngineDaoImpl.idx(rs, "optionsJson");
  if (i9 >= 0 && !rs.isColumnNull(i9)) {
    m.optionsJson = rs.getString(i9);
  }
  const i10: number = CloudTtsEngineDaoImpl.idx(rs, "enabled");
  if (i10 >= 0 && !rs.isColumnNull(i10)) {
    m.enabled = rs.getLong(i10) !== 0;
  }
  const i11: number = CloudTtsEngineDaoImpl.idx(rs, "createdAt");
  if (i11 >= 0 && !rs.isColumnNull(i11)) {
    m.createdAt = rs.getLong(i11);
  }
  const i12: number = CloudTtsEngineDaoImpl.idx(rs, "updatedAt");
  if (i12 >= 0 && !rs.isColumnNull(i12)) {
    m.updatedAt = rs.getLong(i12);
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

  /** CloudTtsEngineEntity → 全列绑定值（boolean 落 1/0） */
  private static values(m: CloudTtsEngineEntity): relationalStore.ValueType[] {
    return [m.id, m.name, m.provider, m.baseUrl, m.apiKey, m.secretKey, m.region, m.appId, m.model, m.optionsJson, m.enabled ? 1 : 0, m.createdAt, m.updatedAt];
  }

  /** CloudTtsEngineEntity → UPDATE 的 SET 列（主键之外）+ WHERE 主键 */
  private static setValues(m: CloudTtsEngineEntity): relationalStore.ValueType[] {
    return [m.name, m.provider, m.baseUrl, m.apiKey, m.secretKey, m.region, m.appId, m.model, m.optionsJson, m.enabled ? 1 : 0, m.createdAt, m.updatedAt, m.id];
  }

  /** CloudTtsEngineEntity → DELETE 的主键绑定值 */
  private static pkValues(m: CloudTtsEngineEntity): relationalStore.ValueType[] {
    return [m.id];
  }
}
