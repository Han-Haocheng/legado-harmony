import { Cache } from '../entities/Cache';

/**
 * CacheDao 存储契约 —— 上游 data/dao/CacheDao.kt（6 个方法）逐方法复刻。
 * 上游是 Room 的同步 / Flow 形态，本端统一 Promise；方法注释保留上游 @Query 原文。
 */
export interface CacheDao {
  /** 上游 Query：select * from caches where `key` = :key；返回 Cache? */
  get(key: string): Promise<Cache | null>;
  /** 上游 Query：select value from caches where `key` = :key and (deadline = 0 or deadline > :now)；返回 String? */
  getValue(key: string, now: number): Promise<string | null>;
  /** 上游 Insert；返回 Unit */
  insert(cache: Cache): Promise<void>;
  /** 上游 Query：delete from caches where `key` = :key；返回 Unit */
  delete(key: string): Promise<void>;
  /** 上游 Query：delete from caches where `key` like 'v_' || :key || '_%' or `key` = 'userInfo_' || :key or `key` = 'loginHeader_' || :key or `key` = 'sourceVariable_' || :key；返回 Unit */
  deleteSourceVariables(key: string): Promise<void>;
  /** 上游 Query：delete from caches where deadline > 0 and deadline < :now；返回 Unit */
  clearDeadline(now: number): Promise<void>;
}
