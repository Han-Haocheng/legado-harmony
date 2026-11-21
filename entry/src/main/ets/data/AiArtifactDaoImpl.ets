import { relationalStore } from '@kit.ArkData';
import { AiArtifact } from './entities/AiArtifact';
import { AiArtifactDao } from './dao/AiArtifactDao';

/**
 * AiArtifactDao 的 RDB 实现 —— 上游 data/dao/AiArtifactDao.kt 的 6 个方法逐个对应。
 * 查询 SQL 由上游 @Query 逐字转换（:param → ? 占位符，字符串字面量不参与替换）。
 * 上游 Room 的同步 / Flow 形态在本端统一成 Promise。
 */
export class AiArtifactDaoImpl implements AiArtifactDao {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  async observeBookArtifacts(bookUrl: string, taskType: string): Promise<AiArtifact[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("select * from ai_artifacts where bookUrl = ? and taskType = ? order by chapterIndex, updatedAt desc", [bookUrl, taskType]);
    try {
      const list: AiArtifact[] = [];
      while (rs.goToNextRow()) {
        list.push(AiArtifactDaoImpl.read("AiArtifact", rs) as AiArtifact);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async getCachedArtifact(bookUrl: string, chapterIndex: number, taskType: string, contentHash: string, promptHash: string, modelProfileId: string): Promise<AiArtifact | null> {
    const rs: relationalStore.ResultSet = await this.store.querySql("select * from ai_artifacts where bookUrl = ? and (? is null or chapterIndex = ?) and taskType = ? and contentHash = ? and promptHash = ? and modelProfileId = ? and status = ${AiArtifact.STATUS_SUCCESS} order by updatedAt desc limit 1", [bookUrl, chapterIndex, taskType, contentHash, promptHash, modelProfileId]);
    try {
      if (!rs.goToNextRow()) {
        return null;
      }
      return AiArtifactDaoImpl.read("AiArtifact", rs) as AiArtifact;
    } finally {
      rs.close();
    }
  }

  async queryArtifacts(bookUrl: string, taskType: string, chapterIndex: number, limit: number): Promise<AiArtifact[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("select * from ai_artifacts where (? is null or bookUrl = ?) and (? is null or taskType = ?) and (? is null or chapterIndex = ?) order by updatedAt desc limit ?", [bookUrl, taskType, chapterIndex, limit]);
    try {
      const list: AiArtifact[] = [];
      while (rs.goToNextRow()) {
        list.push(AiArtifactDaoImpl.read("AiArtifact", rs) as AiArtifact);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async queryArtifactsByContentHash(bookUrl: string, taskType: string, chapterIndex: number, contentHash: string, limit: number): Promise<AiArtifact[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("select * from ai_artifacts where bookUrl = ? and taskType = ? and chapterIndex = ? and contentHash = ? and status = ${AiArtifact.STATUS_SUCCESS} order by updatedAt desc limit ?", [bookUrl, taskType, chapterIndex, contentHash, limit]);
    try {
      const list: AiArtifact[] = [];
      while (rs.goToNextRow()) {
        list.push(AiArtifactDaoImpl.read("AiArtifact", rs) as AiArtifact);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async upsert(artifact: AiArtifact): Promise<void> {
    await this.store.executeSql("INSERT OR REPLACE INTO ai_artifacts(id, taskType, bookUrl, chapterIndex, contentHash, promptHash, modelProfileId, status, output, errorMessage, schemaVersion, createdAt, updatedAt) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?)", AiArtifactDaoImpl.values(artifact));
  }

  async deleteBookArtifacts(bookUrl: string, taskType: string): Promise<void> {
    await this.store.executeSql("delete from ai_artifacts where bookUrl = ? and taskType = ?", [bookUrl, taskType]);
  }

  /** 行 → 实体：只读结果集里真实存在的列（显式列表查询也可能缺列，缺列保留实体默认值） */
  private static read(entity: string, rs: relationalStore.ResultSet): AiArtifact {
  const m: AiArtifact = new AiArtifact();
  const i0: number = AiArtifactDaoImpl.idx(rs, "id");
  if (i0 >= 0 && !rs.isColumnNull(i0)) {
    m.id = rs.getString(i0);
  }
  const i1: number = AiArtifactDaoImpl.idx(rs, "taskType");
  if (i1 >= 0 && !rs.isColumnNull(i1)) {
    m.taskType = rs.getString(i1);
  }
  const i2: number = AiArtifactDaoImpl.idx(rs, "bookUrl");
  if (i2 >= 0 && !rs.isColumnNull(i2)) {
    m.bookUrl = rs.getString(i2);
  }
  const i3: number = AiArtifactDaoImpl.idx(rs, "chapterIndex");
  if (i3 >= 0 && !rs.isColumnNull(i3)) {
    m.chapterIndex = rs.getLong(i3);
  }
  const i4: number = AiArtifactDaoImpl.idx(rs, "contentHash");
  if (i4 >= 0 && !rs.isColumnNull(i4)) {
    m.contentHash = rs.getString(i4);
  }
  const i5: number = AiArtifactDaoImpl.idx(rs, "promptHash");
  if (i5 >= 0 && !rs.isColumnNull(i5)) {
    m.promptHash = rs.getString(i5);
  }
  const i6: number = AiArtifactDaoImpl.idx(rs, "modelProfileId");
  if (i6 >= 0 && !rs.isColumnNull(i6)) {
    m.modelProfileId = rs.getString(i6);
  }
  const i7: number = AiArtifactDaoImpl.idx(rs, "status");
  if (i7 >= 0 && !rs.isColumnNull(i7)) {
    m.status = rs.getLong(i7);
  }
  const i8: number = AiArtifactDaoImpl.idx(rs, "output");
  if (i8 >= 0 && !rs.isColumnNull(i8)) {
    m.output = rs.getString(i8);
  }
  const i9: number = AiArtifactDaoImpl.idx(rs, "errorMessage");
  if (i9 >= 0 && !rs.isColumnNull(i9)) {
    m.errorMessage = rs.getString(i9);
  }
  const i10: number = AiArtifactDaoImpl.idx(rs, "schemaVersion");
  if (i10 >= 0 && !rs.isColumnNull(i10)) {
    m.schemaVersion = rs.getLong(i10);
  }
  const i11: number = AiArtifactDaoImpl.idx(rs, "createdAt");
  if (i11 >= 0 && !rs.isColumnNull(i11)) {
    m.createdAt = rs.getLong(i11);
  }
  const i12: number = AiArtifactDaoImpl.idx(rs, "updatedAt");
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

  /** AiArtifact → 全列绑定值（boolean 落 1/0） */
  private static values(m: AiArtifact): relationalStore.ValueType[] {
    return [m.id, m.taskType, m.bookUrl, m.chapterIndex, m.contentHash, m.promptHash, m.modelProfileId, m.status, m.output, m.errorMessage, m.schemaVersion, m.createdAt, m.updatedAt];
  }

  /** AiArtifact → UPDATE 的 SET 列（主键之外）+ WHERE 主键 */
  private static setValues(m: AiArtifact): relationalStore.ValueType[] {
    return [m.taskType, m.bookUrl, m.chapterIndex, m.contentHash, m.promptHash, m.modelProfileId, m.status, m.output, m.errorMessage, m.schemaVersion, m.createdAt, m.updatedAt, m.id];
  }

  /** AiArtifact → DELETE 的主键绑定值 */
  private static pkValues(m: AiArtifact): relationalStore.ValueType[] {
    return [m.id];
  }
}
