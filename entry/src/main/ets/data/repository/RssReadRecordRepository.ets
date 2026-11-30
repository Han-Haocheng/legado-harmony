import { RssReadRecordDao } from '../dao/RssReadRecordDao';
import { RssReadRecord } from '../entities/RssReadRecord';

/**
 * 上游 data/repository/RssReadRecordRepository.kt（23 行）—— RSS 阅读记录仓储，逐方法对应。
 * withContext(Dispatchers.IO) → 直接 await；上游两个同步读（List / Int）在本端 DAO 是异步的，故也返回 Promise。
 *
 * TODO(缺 dao.countRecords)：上游 fun count(): Int = dao.countRecords，本端 RssReadRecordDao 没有计数查询
 *   （只有 insertRecord / getRecords / deleteAllRecord），补 DAO 方法后再落地 count()，不在这里伪造（getRecords().length
 *   会把整表拉进内存，语义与上游 COUNT(*) 不同）。
 */
export class RssReadRecordRepository {
  private readonly dao: RssReadRecordDao;

  constructor(dao: RssReadRecordDao) {
    this.dao = dao;
  }

  /** 上游 suspend fun insert(record) */
  async insert(record: RssReadRecord): Promise<void> {
    await this.dao.insertRecord(record);
  }

  /** 上游 fun getAll(): List<RssReadRecord>（同步；本端 DAO 异步 → Promise） */
  async getAll(): Promise<RssReadRecord[]> {
    return this.dao.getRecords();
  }

  /** 上游 suspend fun deleteAll() */
  async deleteAll(): Promise<void> {
    await this.dao.deleteAllRecord();
  }
}
