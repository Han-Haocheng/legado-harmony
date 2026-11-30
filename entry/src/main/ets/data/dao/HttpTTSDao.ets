import { HttpTTS } from '../entities/HttpTTS';

/**
 * HttpTTSDao 存储契约 —— 上游 data/dao/HttpTTSDao.kt（43 行，11 个成员）逐项复刻。
 *
 * 形态差异（沿用本端数据层约定，语义不动）：
 *  - Room 的同步 List 返回 -> Promise；Flow<List<T>> -> Promise<T[]>（一次性快照）；
 *  - vararg 参数 -> 数组（insert/delete/update 三个批量方法）；
 *  - 上游属性（val all / @get:Query val count）在本端是方法，名字与上游属性同名；
 *    其中 all 只是 getAllSources() 的别名，转发语义写在注释里。
 */
export interface HttpTTSDao {
  /** 上游 val all: List<HttpTTS> get() = getAllSources()（属性别名，本端由实现类转发到 getAllSources） */
  all(): Promise<HttpTTS[]>;

  /** 上游 @Transaction @Query("select * from httpTTS order by name") */
  getAllSources(): Promise<HttpTTS[]>;

  /** 上游 @Transaction @Query("select * from httpTTS order by name")；Flow 版本 */
  flowAll(): Promise<HttpTTS[]>;

  /** 上游 @Transaction @Query("select id from httpTTS") */
  getIds(): Promise<number[]>;

  /** 上游 @get:Query("select count(*) from httpTTS") val count: Int（属性） */
  count(): Promise<number>;

  /** 上游 @Query("select * from httpTTS where id = :id")；返回 HttpTTS? */
  get(id: number): Promise<HttpTTS | null>;

  /** 上游 @Query("select name from httpTTS where id = :id")；返回 String? */
  getName(id: number): Promise<string | null>;

  /** 上游 @Insert(onConflict = OnConflictStrategy.REPLACE) fun insert(vararg httpTTS: HttpTTS) */
  insert(httpTTS: HttpTTS[]): Promise<void>;

  /** 上游 @Delete fun delete(vararg httpTTS: HttpTTS) */
  delete(httpTTS: HttpTTS[]): Promise<void>;

  /** 上游 @Update fun update(vararg httpTTS: HttpTTS) */
  update(httpTTS: HttpTTS[]): Promise<void>;

  /** 上游 @Query("delete from httpTTS where id < 0") */
  deleteDefault(): Promise<void>;
}
