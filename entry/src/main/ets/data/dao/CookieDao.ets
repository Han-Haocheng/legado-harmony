import { Cookie } from '../entities/Cookie';

/**
 * CookieDao 存储契约 —— 上游 data/dao/CookieDao.kt（6 个方法）逐方法复刻。
 * 上游是 Room 的同步 / Flow 形态，本端统一 Promise；方法注释保留上游 @Query 原文。
 */
export interface CookieDao {
  /** 上游 Query：SELECT * FROM cookies Where url = :url；返回 Cookie? */
  get(url: string): Promise<Cookie | null>;
  /** 上游 Query：select * from cookies where url like '%|%'；返回 List<Cookie> */
  getOkHttpCookies(): Promise<Cookie[]>;
  /** 上游 Insert；返回 Unit */
  insert(cookie: Cookie): Promise<void>;
  /** 上游 vararg 的批量等价 */
  insertAll(cookies: Cookie[]): Promise<void>;
  /** 上游 Update；返回 Unit */
  update(cookie: Cookie): Promise<void>;
  /** 上游 Query：delete from cookies where url = :url；返回 Unit */
  delete(url: string): Promise<void>;
  /** 上游 Query：delete from cookies where url like '%|%'；返回 Unit */
  deleteOkHttp(): Promise<void>;
}
