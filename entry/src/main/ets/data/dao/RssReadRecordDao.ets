import { RssReadRecord } from '../entities/RssReadRecord';

/**
 * RssReadRecordDao 存储契约 —— 上游 data/dao/RssReadRecordDao.kt（3 个方法）逐方法复刻。
 * 上游是 Room 的同步 / Flow 形态，本端统一 Promise；方法注释保留上游 @Query 原文。
 */
export interface RssReadRecordDao {
  /** 上游 Insert；返回 Unit */
  insertRecord(rssReadRecord: RssReadRecord): Promise<void>;
  /** 上游 Query：select * from rssReadRecords order by readTime desc；返回 List<RssReadRecord> */
  getRecords(): Promise<RssReadRecord[]>;
  /** 上游 Query：delete from rssReadRecords；返回 Unit */
  deleteAllRecord(): Promise<void>;
  /** 上游 @get:Query("select count(1) from rssReadRecords") val countRecords: Int（本波补面） */
  count(): Promise<number>;
}
