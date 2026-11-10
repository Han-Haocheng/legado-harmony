import { BookSource } from '../model/BookSource';

/**
 * 书源存储契约。实现见 data/BookSourceRepositoryImpl.ets。
 *
 * 与上游 data/repository/BookSourceRepository.kt 的差异：上游有 30+ 个按分组 / 类型 / 登录 /
 * 发现筛选的查询，本端先落数据层需要的最小集（列表 / 启用列表 / 按 URL / 写 / 删 / 启停）；
 * 其余查询等书源管理界面上线时按真实调用方补，不预造没有调用方的接口。
 */
export interface BookSourceRepository {
  /** 全部书源，按 custom_order 升序（同序按 URL 升序，保证分页 / 展示稳定） */
  queryAll(): Promise<BookSource[]>;

  /** 已启用书源（queryAll 的 enabled 过滤版） */
  queryEnabled(): Promise<BookSource[]>;

  /** 按主键取一个书源；不存在返回 null */
  getByUrl(bookSourceUrl: string): Promise<BookSource | null>;

  /**
   * 写入一个书源（主键 book_source_url）。
   * 返回 true 表示新增，false 表示覆盖了已有行 —— 备份 / 书源包导入的「新增 / 更新」统计靠它。
   */
  upsert(source: BookSource): Promise<boolean>;

  /** 按主键删除 */
  delete(bookSourceUrl: string): Promise<void>;

  /** 只改启用位（列表里的开关，不整行覆盖） */
  setEnabled(bookSourceUrl: string, enabled: boolean): Promise<void>;
}
