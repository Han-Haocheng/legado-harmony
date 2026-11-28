import { BookGroup } from '../entities/BookGroup';

/**
 * 分组存储契约。实现见 data/BookGroupDaoImpl.ets。
 *
 * 2026-11-28（M1 数据层第一批）：按上游 data/dao/BookGroupDao.kt 的方法面补齐，
 * 供 data/BookGroupRepository.ets 做 1:1 转发。差异（ArkTS 侧实现约束，不是语义改动）：
 *   - Flow<List<T>> → Promise<T[]>（RDB 读是异步的，本端没有 Flow 通道）；
 *   - 上游 val idsSum / maxOrder 的同步属性 → Promise（同上）。
 */
export interface BookGroupDao {
  /** 全部分组，按 order 升序（上游 flowAll） */
  queryAll(): Promise<BookGroup[]>;

  /** 仅显示在书架顶部的分组（上游 flowShow：show > 0） */
  queryShow(): Promise<BookGroup[]>;

  /** 可选分组（上游 flowSelect：groupId >= 0） */
  querySelect(): Promise<BookGroup[]>;

  /** 上游 getByID */
  getByID(groupId: number): Promise<BookGroup | null>;

  /** 上游 getByName */
  getByName(groupName: string): Promise<BookGroup | null>;

  insert(group: BookGroup): Promise<number>;

  /** 上游 insert(vararg)：批量 upsert（REPLACE） */
  insertAll(groups: BookGroup[]): Promise<void>;

  update(group: BookGroup): Promise<void>;

  /** 上游 update(vararg) */
  updateAll(groups: BookGroup[]): Promise<void>;

  delete(groupId: number): Promise<void>;

  /** 上游 delete(vararg)：按主键删（不迁移书，语义与上游一致） */
  deleteRange(groups: BookGroup[]): Promise<void>;

  /** 上游 deleteAll()：清空全表 */
  deleteEverything(): Promise<void>;

  /** 把某本书移到指定分组 */
  moveBook(bookUrl: string, groupId: number): Promise<void>;

  /** 各分组的书数（含「全部」），key 为 groupId */
  countByGroup(): Promise<Map<number, number>>;

  /** 上游 val idsSum：groupId >= 0 的分组 id 之和 */
  idsSum(): Promise<number>;

  /** 上游 val maxOrder */
  maxOrder(): Promise<number>;

  /** 上游 val canAddGroup：可选分组数 < 64 */
  canAddGroup(): Promise<boolean>;

  /** 上游 enableGroup：show = 1 */
  enableGroup(groupId: number): Promise<void>;

  /** 上游 getGroupNames：groupId > 0 且与入参位与非零的分组名 */
  getGroupNames(id: number): Promise<string[]>;

  /** 上游 clearCover：cover = NULL */
  clearCover(groupId: number): Promise<void>;

  /** 上游 getUnusedId：用 idsSum 找最小未占用位（Long 位的 JS 等价实现） */
  getUnusedId(): Promise<number>;

  /** 上游 isInRules：负 id 视为内置分组；否则必须是 2 的幂 */
  isInRules(id: number): boolean;
}
