import { RssStar } from '../entities/RssStar';

/**
 * RssStarDao 存储契约 —— 上游 data/dao/RssStarDao.kt（12 个成员）逐成员复刻。
 * 上游是 Room 的同步 / Flow 形态，本端统一 Promise；方法上方注释保留上游 @Query 原文。
 *
 * 上游重载 → 本端改名（ArkTS 不支持同名重载，与 RssSourceDao 同口径）：
 *   delete(origin: String)             → deleteByOrigin(origin)
 *   delete(origin: String, link: String) → delete(origin, link)
 *
 * 命名与 ui/rss/favorites/RssStarStore.ets 逐字一致（W4 与 W8 约定），
 * 落地后该临时接口直接换成 RssStarDao，方法一字不改。
 */
export interface RssStarDao {
  /** 上游 Query：select * from rssStars order by starTime desc；返回 List<RssStar>（upstream `val all`） */
  all(): Promise<RssStar[]>;
  /** 上游 Query：select `group` from rssStars group by `group` order by `group`；返回 Flow<List<String>> */
  flowGroups(): Promise<string[]>;
  /** 上游 Query：select * from rssStars where `group` = :group order by starTime desc；返回 Flow<List<RssStar>> */
  flowByGroup(group: string): Promise<RssStar[]>;
  /** 上游 Query：select * from rssStars where origin = :origin and link = :link；返回 RssStar? */
  get(origin: string, link: string): Promise<RssStar | null>;
  /** 上游 Query：select * from rssStars order by starTime desc；返回 Flow<List<RssStar>> */
  liveAll(): Promise<RssStar[]>;
  /** 上游 Insert（@Insert(onConflict = REPLACE)，vararg 收敛为单条）；返回 Unit */
  insert(star: RssStar): Promise<void>;
  /** 上游 Update（vararg 收敛为单条，按主键 origin/link 更新整行）；返回 Unit */
  update(star: RssStar): Promise<void>;
  /** 上游 Query：update rssStars set origin = :origin where origin = :oldOrigin；返回 Unit */
  updateOrigin(origin: string, oldOrigin: string): Promise<void>;
  /** 上游 Query：delete from rssStars where origin = :origin；返回 Unit */
  deleteByOrigin(origin: string): Promise<void>;
  /** 上游 Query：delete from rssStars where origin = :origin and link = :link；返回 Unit */
  delete(origin: string, link: string): Promise<void>;
  /** 上游 Query：delete from rssStars where `group` = :group；返回 Unit */
  deleteByGroup(group: string): Promise<void>;
  /** 上游 Query：delete from rssStars；返回 Unit */
  deleteAll(): Promise<void>;
}
