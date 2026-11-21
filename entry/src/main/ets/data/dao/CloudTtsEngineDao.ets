import { CloudTtsEngineEntity } from '../entities/CloudTtsEngineEntity';

/**
 * CloudTtsEngineDao 存储契约 —— 上游 data/dao/CloudTtsEngineDao.kt（5 个方法）逐方法复刻。
 * 上游是 Room 的同步 / Flow 形态，本端统一 Promise；方法注释保留上游 @Query 原文。
 */
export interface CloudTtsEngineDao {
  /** 上游 Query：select * from cloud_tts_engines order by enabled desc, name collate nocase；返回 Flow<List<CloudTtsEngineEntity>> */
  observeAll(): Promise<CloudTtsEngineEntity[]>;
  /** 上游 Query：select * from cloud_tts_engines order by enabled desc, name collate nocase；返回 List<CloudTtsEngineEntity> */
  getAll(): Promise<CloudTtsEngineEntity[]>;
  /** 上游 Query：select * from cloud_tts_engines where id = :id limit 1；返回 CloudTtsEngineEntity? */
  get(id: string): Promise<CloudTtsEngineEntity | null>;
  /** 上游 Insert；返回 Unit */
  upsert(engine: CloudTtsEngineEntity): Promise<void>;
  /** 上游 Delete；返回 Unit */
  delete(engine: CloudTtsEngineEntity): Promise<void>;
}
