import { Server } from '../entities/Server';

/**
 * ServerDao 存储契约 —— 上游 data/dao/ServerDao.kt（7 个方法）逐方法复刻。
 * 上游是 Room 的同步 / Flow 形态，本端统一 Promise；方法注释保留上游 @Query 原文。
 */
export interface ServerDao {
  /** 上游 Query：select * from servers order by sortNumber；返回 Flow<List<Server>> */
  observeAll(): Promise<Server[]>;
  /** 上游 Query：select * from servers where id = :id；返回 Server? */
  get(id: number): Promise<Server | null>;
  /** 上游 Insert；返回 Unit */
  insert(server: Server): Promise<void>;
  /** 上游 Update；返回 Unit */
  update(server: Server): Promise<void>;
  /** 上游 Delete；返回 Unit */
  delete(server: Server): Promise<void>;
  /** 上游 Query：delete from servers where id = :id；返回 Unit */
  deleteById(id: number): Promise<void>;
  /** 上游 Query：delete from servers where id < 0；返回 Unit */
  deleteDefault(): Promise<void>;
}
