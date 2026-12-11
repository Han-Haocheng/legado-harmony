import { relationalStore } from '@kit.ArkData';
import { RssReadRecord } from './entities/RssReadRecord';
import { RssReadRecordDao } from './dao/RssReadRecordDao';

/**
 * RssReadRecordDao 的 RDB 实现 —— 上游 data/dao/RssReadRecordDao.kt 的 3 个方法逐个对应。
 * 查询 SQL 由上游 @Query 逐字转换（:param → ? 占位符，字符串字面量不参与替换）。
 * 上游 Room 的同步 / Flow 形态在本端统一成 Promise。
 */
export class RssReadRecordDaoImpl implements RssReadRecordDao {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  async insertRecord(rssReadRecord: RssReadRecord): Promise<void> {
    await this.store.executeSql("INSERT OR IGNORE INTO rssReadRecords(record, title, readTime, read, origin, sort, image, type, durPos, pubDate) VALUES(?,?,?,?,?,?,?,?,?,?)", RssReadRecordDaoImpl.values(rssReadRecord));
  }

  async getRecords(): Promise<RssReadRecord[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("select * from rssReadRecords order by readTime desc", []);
    try {
      const list: RssReadRecord[] = [];
      while (rs.goToNextRow()) {
        list.push(RssReadRecordDaoImpl.read("RssReadRecord", rs) as RssReadRecord);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  /** 上游 @get:Query("select count(1) from rssReadRecords") val countRecords: Int */
  async count(): Promise<number> {
    const rs: relationalStore.ResultSet = await this.store.querySql('SELECT count(1) AS c FROM rssReadRecords');
    try {
      if (!rs.goToNextRow()) return 0;
      return rs.getLong(rs.getColumnIndex('c'));
    } finally {
      rs.close();
    }
  }

  async deleteAllRecord(): Promise<void> {
    await this.store.executeSql("delete from rssReadRecords", []);
  }

  /** 行 → 实体：只读结果集里真实存在的列（显式列表查询也可能缺列，缺列保留实体默认值） */
  private static read(entity: string, rs: relationalStore.ResultSet): RssReadRecord {
  const m: RssReadRecord = new RssReadRecord();
  const i0: number = RssReadRecordDaoImpl.idx(rs, "record");
  if (i0 >= 0 && !rs.isColumnNull(i0)) {
    m.record = rs.getString(i0);
  }
  const i1: number = RssReadRecordDaoImpl.idx(rs, "title");
  if (i1 >= 0 && !rs.isColumnNull(i1)) {
    m.title = rs.getString(i1);
  }
  const i2: number = RssReadRecordDaoImpl.idx(rs, "readTime");
  if (i2 >= 0 && !rs.isColumnNull(i2)) {
    m.readTime = rs.getLong(i2);
  }
  const i3: number = RssReadRecordDaoImpl.idx(rs, "read");
  if (i3 >= 0 && !rs.isColumnNull(i3)) {
    m.read = rs.getLong(i3) !== 0;
  }
  const i4: number = RssReadRecordDaoImpl.idx(rs, "origin");
  if (i4 >= 0 && !rs.isColumnNull(i4)) {
    m.origin = rs.getString(i4);
  }
  const i5: number = RssReadRecordDaoImpl.idx(rs, "sort");
  if (i5 >= 0 && !rs.isColumnNull(i5)) {
    m.sort = rs.getString(i5);
  }
  const i6: number = RssReadRecordDaoImpl.idx(rs, "image");
  if (i6 >= 0 && !rs.isColumnNull(i6)) {
    m.image = rs.getString(i6);
  }
  const i7: number = RssReadRecordDaoImpl.idx(rs, "type");
  if (i7 >= 0 && !rs.isColumnNull(i7)) {
    m.type = rs.getLong(i7);
  }
  const i8: number = RssReadRecordDaoImpl.idx(rs, "durPos");
  if (i8 >= 0 && !rs.isColumnNull(i8)) {
    m.durPos = rs.getLong(i8);
  }
  const i9: number = RssReadRecordDaoImpl.idx(rs, "pubDate");
  if (i9 >= 0 && !rs.isColumnNull(i9)) {
    m.pubDate = rs.getString(i9);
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

  /** RssReadRecord → 全列绑定值（boolean 落 1/0） */
  private static values(m: RssReadRecord): relationalStore.ValueType[] {
    return [m.record, m.title, m.readTime, m.read ? 1 : 0, m.origin, m.sort, m.image, m.type, m.durPos, m.pubDate];
  }

  /** RssReadRecord → UPDATE 的 SET 列（主键之外）+ WHERE 主键 */
  private static setValues(m: RssReadRecord): relationalStore.ValueType[] {
    return [m.title, m.readTime, m.read ? 1 : 0, m.origin, m.sort, m.image, m.type, m.durPos, m.pubDate, m.record];
  }

  /** RssReadRecord → DELETE 的主键绑定值 */
  private static pkValues(m: RssReadRecord): relationalStore.ValueType[] {
    return [m.record];
  }
}
