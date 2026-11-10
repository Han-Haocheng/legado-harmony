import { BookSource } from '../entities/BookSource';

/**
 * 分组投影（分组筛选弹层 / 分组管理弹层用）。
 *
 * 上游核对结论（2026-11-10，基线 app/src/main/java/io/legado/app）：
 * 上游**没有** BookSourceGroup 实体类，也没有分组表。book_source_group 只是 BookSource 的
 * 一个 TEXT 列，分组是「列值按 [,;，；] 拆分 + 去重 + cnCompare 排序」的纯派生结果
 * （见 data/dao/BookSourceDao.kt:dealGroups/allGroups 与 ui/book/source/manage/BookSourceScreen.kt
 * 的 BookSourceGroupFilterSheet —— 那个名字是弹层 Composable，不是数据类）。
 * 因此本端不建表，只提供聚合（allGroups）与批量改名 / 增删（addGroup / removeGroup / updateGroup）。
 *
 * 与上游的差异：
 *  - 上游 allGroups() 只返回分组名列表；本端按规格要求带数量 count（同分组内的源数）与
 *    稳定序号 order（分组名按 zh-Hans-CN 排序后的 0 基下标），供弹层直接渲染。
 */
export interface BookSourceGroup {
  /** 分组名（已 trim，不含分隔符） */
  groupName: string;
  /** 分组排序序号（0 基，按 groupName 的 zh-Hans-CN 排序） */
  order: number;
  /** 该分组下的书源数量（同一源在分组串里重复出现只计一次） */
  count: number;
}

/**
 * 书源存储契约（上游 data/repository/BookSourceRepository.kt）。实现见 data/BookSourceRepositoryImpl.ets。
 *
 * 方法名对齐上游：getAll / getAllEnabled / getBookSource / getByGroup / allGroups / setEnabled / delete。
 *
 * 与上游 data/repository/BookSourceRepository.kt 的差异：上游有 30+ 个查询（按启用 / 登录 /
 * 发现 / 分组 / 搜索），本端按书源管理界面（列表页 + 分组弹层）的真实调用面收敛成下面这组；
 * 没有调用方的查询（login / byType / search 等）不预造。
 */
export interface BookSourceRepository {
  /** 全部书源，按 custom_order 升序（同序按 URL 升序，保证分页 / 展示稳定） */
  getAll(): Promise<BookSource[]>;

  /** 已启用书源（getAll 的 enabled 过滤版，对齐上游 getAllEnabled） */
  getAllEnabled(): Promise<BookSource[]>;

  /** 按主键取一个书源；不存在返回 null */
  getBookSource(key: string): Promise<BookSource | null>;

  /**
   * 写入一个书源（主键 book_source_url）。
   * 返回 true 表示新增，false 表示覆盖了已有行 —— 备份 / 书源包导入的「新增 / 更新」统计靠它。
   */
  upsert(source: BookSource): Promise<boolean>;

  /** 按主键删除 */
  delete(bookSourceUrl: string): Promise<void>;

  /** 只改启用位（列表里的开关，不整行覆盖） */
  setEnabled(bookSourceUrl: string, enabled: boolean): Promise<void>;

  /**
   * 全部分组（派生投影），按分组名 zh-Hans-CN 排序。
   * 语义对齐上游 BookSourceDao.allGroups()：book_source_group 为 null / 空白 / 只含分隔符的行不产生分组；
   * 同一个源里重复的分组名只计一次。
   */
  allGroups(): Promise<BookSourceGroup[]>;

  /**
   * 某个分组下的书源（按 custom_order 升序）。
   * 与上游 DAO 的 groupSearch（LIKE '%group%'，子串误命中）不同：本端按分组串拆分后的**精确**成员判定，
   * 与分组管理弹层「重命名 / 删除」的真实语义一致。
   */
  getByGroup(group: string): Promise<BookSource[]>;

  /**
   * 列表页筛选组合：enabled 未传 = 全部（三段筛选的「全部」）；true = 已启用；false = 未启用。
   * group 未传 = 不限分组；传空串等价于「未分组」筛选（分组串拆分后没有任何分组）。
   *
   * 命名对齐上游 BookSourceDao：getEnabledByGroup(group) / flowDisabled()。上游按 enabled 拆成
   * 两个方法，本端合成一个（enabled 参数），签名差异留到批 4 拆。
   */
  getEnabledByGroup(enabled?: boolean, group?: string): Promise<BookSource[]>;

  /** 批量启用 / 停用（多选工具栏与分组操作的公共写路径），一个事务内完成 */
  setEnabledBatch(urls: string[], enabled: boolean): Promise<void>;

  /** 批量启用 / 停用「发现」（列表行内开关与多选工具栏），一个事务内完成 */
  setExploreEnabledBatch(urls: string[], enabled: boolean): Promise<void>;

  /** 批量删除（多选删除 / 分组管理删除源），一个事务内完成 */
  deleteMany(urls: string[]): Promise<void>;

  /**
   * 拖拽排序落库：key 是 bookSourceUrl，value 是新的 custom_order。
   * 由调用方（BookSourceViewModel.reorderBookSources 的移植）算好全量新序号后一次提交，本方法只负责写。
   */
  updateCustomOrder(orders: Map<string, number>): Promise<void>;

  /**
   * 把 group 加入给指定源的现有分组（分组串按 [,;，；] 拆分、trim、去重后以逗号 join）。
   * 对齐上游 BookSource.addGroup：现有分组为空（含 null）时直接写入新分组。
   */
  addGroup(urls: string[], group: string): Promise<void>;

  /** 从指定源的现有分组里移除 group；移除后为空写空串（对齐上游 TextUtils.join(",", emptySet())） */
  removeGroup(urls: string[], group: string): Promise<void>;

  /**
   * 全局分组改名：所有**精确**含有 oldGroup 的源，把 oldGroup 换成 newGroup
   * （newGroup 为空白时等于「删除该分组」，只清分组不删源）。
   * 对齐上游 BookSourceViewModel.updateGroup 的有效语义；上游用 LIKE 子串取源，本端改成精确成员，
   * 避免 a 改 b 时把 a2 也加上 b。
   */
  updateGroup(oldGroup: string, newGroup: string): Promise<void>;
}
