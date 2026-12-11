import { RssReadRecordDao } from '../dao/RssReadRecordDao';
import { RssReadRecord } from '../entities/RssReadRecord';
import { RssReadRecordRepository } from './RssReadRecordRepository';

/**
 * RssReadRecordRepositoryImpl —— 上游 data/repository/RssReadRecordRepository.kt（23 行）的产品落地。
 * 契约：RssReadRecordRepository.ets；DAO 面：data/dao/RssReadRecordDao.ets（本波补 count() 对齐上游
 * countRecords `select count(1) from rssReadRecords`）。
 * 1:1：4 个方法逐条对齐。形态差异（唯一允许）：上游两个同步读在本端 DAO 是异步 → Promise。
 */
export class RssReadRecordRepositoryImpl implements RssReadRecordRepository {
  private readonly dao: RssReadRecordDao;

  constructor(dao: RssReadRecordDao) {
    this.dao = dao;
  }

  /** 上游 suspend fun insert(record)（@Insert IGNORE） */
  async insert(record: RssReadRecord): Promise<void> {
    await this.dao.insertRecord(record);
  }

  /** 上游 fun getAll(): List<RssReadRecord>（同步 → Promise） */
  async getAll(): Promise<RssReadRecord[]> {
    return this.dao.getRecords();
  }

  /** 上游 fun count(): Int（dao.countRecords；此前 TODO 随 DAO 补面收口） */
  async count(): Promise<number> {
    return this.dao.count();
  }

  /** 上游 suspend fun deleteAll() */
  async deleteAll(): Promise<void> {
    await this.dao.deleteAllRecord();
  }
}
