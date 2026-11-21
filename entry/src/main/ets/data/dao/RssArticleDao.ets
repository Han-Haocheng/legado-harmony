import { RssArticle } from '../entities/RssArticle';

/**
 * RssArticleDao 存储契约 —— 上游 data/dao/RssArticleDao.kt（9 个方法）逐方法复刻。
 * 上游是 Room 的同步 / Flow 形态，本端统一 Promise；方法上方注释保留上游 @Query 原文。
 * @Transaction 组合方法在实现里用 beginTransaction 包住，接口形态不变。
 */
export interface RssArticleDao {
  /** 上游 Query：select * from rssArticles where origin = :origin and link = :link and sort = :sort；返回 RssArticle? */
  get(origin: string, link: string, sort: string): Promise<RssArticle | null>;
  /** 上游 Query：select * from rssArticles where origin = :origin and link = :link；返回 RssArticle? */
  getByLink(origin: string, link: string): Promise<RssArticle | null>;
  /** 上游 Query：select t1.link, t1.sort, t1.origin, t1.`order`, t1.title, t1.content, t1.description, t1.image, t1.`group`, t1.pubDate, t1.variable, t1.type, t1.durPos, ifNull(t2.read, 0) as read from rssArticles as t1 left join rssReadRecords as t2 on t1.link = t2.record where t1.origin = :origin and t1.sort = :sort order by `order` desc；返回 Flow<List<RssArticle>> */
  flowByOriginSort(origin: string, sort: string): Promise<RssArticle[]>;
  /** 上游 Insert；返回 Unit */
  insert(rssArticle: RssArticle): Promise<void>;
  /** 上游 Insert；返回 Unit */
  append(rssArticle: RssArticle): Promise<void>;
  /** 上游 Query：delete from rssArticles where origin = :origin and sort = :sort and `order` < :order；返回 Unit */
  clearOld(origin: string, sort: string, order: number): Promise<void>;
  /** 上游 Update；返回 Unit */
  update(rssArticle: RssArticle): Promise<void>;
  /** 上游 Query：update rssArticles set origin = :origin where origin = :oldOrigin；返回 Unit */
  updateOrigin(origin: string, oldOrigin: string): Promise<void>;
  /** 上游 Query：delete from rssArticles where origin = :origin；返回 Unit */
  delete(origin: string): Promise<void>;
}
