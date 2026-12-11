import { RssReadRecord } from '../entities/RssReadRecord';

/**
 * RSS 阅读记录仓储契约 —— 上游 app/src/main/java/io/legado/app/data/repository/RssReadRecordRepository.kt（23 行）。
 * 唯一实现：RssReadRecordRepositoryImpl.ets（docs/facts/reuse-index.json 族 repositoryImplSplit）。
 * 形态差异（唯一允许）：上游两个同步读（getAll/count）在本端 DAO 是异步 → Promise（同数据层约定）。
 */
export interface RssReadRecordRepository {
  /** 上游 suspend fun insert(record)（@Insert IGNORE） */
  insert(record: RssReadRecord): Promise<void>;

  /** 上游 fun getAll(): List<RssReadRecord>（同步 → Promise） */
  getAll(): Promise<RssReadRecord[]>;

  /** 上游 fun count(): Int（dao.countRecords，SQL count(1) → Promise） */
  count(): Promise<number>;

  /** 上游 suspend fun deleteAll() */
  deleteAll(): Promise<void>;
}
