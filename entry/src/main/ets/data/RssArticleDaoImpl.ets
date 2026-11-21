import { relationalStore } from '@kit.ArkData';
import { RssArticle } from './entities/RssArticle';
import { RssArticleDao } from './dao/RssArticleDao';

const COLUMNS: string = 'origin, sort, title, `order`, link, pubDate, description, content, image, `group`, ' +
  'variable, type, durPos';

const SQL_GET: string = 'select * from rssArticles where origin = ? and link = ? and sort = ?';

const SQL_GET_BY_LINK: string = 'select * from rssArticles where origin = ? and link = ?';

/** 上游 flowByOriginSort：left join rssReadRecords 拿已读标记，ifNull(t2.read, 0) as read */
const SQL_FLOW_BY_ORIGIN_SORT: string = 'select t1.link, t1.sort, t1.origin, t1.`order`, t1.title, t1.content, ' +
  't1.description, t1.image, t1.`group`, t1.pubDate, t1.variable, t1.type, t1.durPos, ' +
  'ifNull(t2.read, 0) as read from rssArticles as t1 left join rssReadRecords as t2 ' +
  'on t1.link = t2.record where t1.origin = ? and t1.sort = ? order by `order` desc';

const SQL_INSERT: string = 'INSERT OR REPLACE INTO rssArticles(' + COLUMNS + ') VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?)';

const SQL_APPEND: string = 'INSERT OR IGNORE INTO rssArticles(' + COLUMNS + ') VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?)';

const SQL_UPDATE: string = 'UPDATE rssArticles SET sort = ?, title = ?, `order` = ?, pubDate = ?, ' +
  'description = ?, content = ?, image = ?, `group` = ?, variable = ?, type = ?, durPos = ? ' +
  'WHERE origin = ? AND link = ?';

const SQL_CLEAR_OLD: string = 'delete from rssArticles where origin = ? and sort = ? and `order` < ?';

const SQL_UPDATE_ORIGIN: string = 'update rssArticles set origin = ? where origin = ?';

const SQL_DELETE: string = 'delete from rssArticles where origin = ?';

/**
 * RssArticleDao 的 RDB 实现 —— 上游 data/dao/RssArticleDao.kt 的 9 个方法逐个对应。
 *
 * 与上游一致的两处语义：
 *  1. insert 用 REPLACE、append 用 IGNORE（订阅刷新时「已存在就别覆盖已读状态」靠这个）；
 *  2. flowByOriginSort 的 read 列来自 left join rssReadRecords 的 ifNull(t2.read, 0)，
 *     所以没读过的新条目 read = false。
 * 上游 @Update 按主键 (origin, link) 更新（Room 复合主键），本实现照此写 WHERE。
 */
export class RssArticleDaoImpl implements RssArticleDao {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  async get(origin: string, link: string, sort: string): Promise<RssArticle | null> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_GET, [origin, link, sort]);
    try {
      if (!rs.goToNextRow()) {
        return null;
      }
      return RssArticleDaoImpl.read(rs);
    } finally {
      rs.close();
    }
  }

  async getByLink(origin: string, link: string): Promise<RssArticle | null> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_GET_BY_LINK, [origin, link]);
    try {
      if (!rs.goToNextRow()) {
        return null;
      }
      return RssArticleDaoImpl.read(rs);
    } finally {
      rs.close();
    }
  }

  async flowByOriginSort(origin: string, sort: string): Promise<RssArticle[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_BY_ORIGIN_SORT, [origin, sort]);
    const list: RssArticle[] = [];
    try {
      while (rs.goToNextRow()) {
        list.push(RssArticleDaoImpl.read(rs));
      }
    } finally {
      rs.close();
    }
    return list;
  }

  async insert(rssArticle: RssArticle): Promise<void> {
    await this.store.executeSql(SQL_INSERT, RssArticleDaoImpl.insertValues(rssArticle));
  }

  async append(rssArticle: RssArticle): Promise<void> {
    await this.store.executeSql(SQL_APPEND, RssArticleDaoImpl.insertValues(rssArticle));
  }

  async clearOld(origin: string, sort: string, order: number): Promise<void> {
    await this.store.executeSql(SQL_CLEAR_OLD, [origin, sort, order]);
  }

  async update(rssArticle: RssArticle): Promise<void> {
    await this.store.executeSql(SQL_UPDATE, RssArticleDaoImpl.updateValues(rssArticle));
  }

  async updateOrigin(origin: string, oldOrigin: string): Promise<void> {
    await this.store.executeSql(SQL_UPDATE_ORIGIN, [origin, oldOrigin]);
  }

  async delete(origin: string): Promise<void> {
    await this.store.executeSql(SQL_DELETE, [origin]);
  }

  /** 列序与 COLUMNS 一致（原值忽略 read：它是 join 出来的派生列，不落库） */
  private static insertValues(article: RssArticle): relationalStore.ValueType[] {
    return [
      article.origin, article.sort, article.title, article.order, article.link, article.pubDate,
      article.description, article.content, article.image, article.group, article.variable,
      article.type, article.durPos
    ];
  }

  /** UPDATE 的 SET 列（主键 origin/link 之外）+ WHERE 主键 */
  private static updateValues(article: RssArticle): relationalStore.ValueType[] {
    return [
      article.sort, article.title, article.order, article.pubDate, article.description,
      article.content, article.image, article.group, article.variable, article.type, article.durPos,
      article.origin, article.link
    ];
  }

  /** 行 → RssArticle。join 查询里 read 存在；单表查询里不存在时保留实体默认值。 */
  private static read(rs: relationalStore.ResultSet): RssArticle {
    const article: RssArticle = new RssArticle();
    article.origin = RssArticleDaoImpl.str(rs, 'origin');
    article.sort = RssArticleDaoImpl.str(rs, 'sort');
    article.title = RssArticleDaoImpl.str(rs, 'title');
    article.order = RssArticleDaoImpl.num(rs, 'order');
    article.link = RssArticleDaoImpl.str(rs, 'link');
    article.pubDate = RssArticleDaoImpl.nullableStr(rs, 'pubDate');
    article.description = RssArticleDaoImpl.nullableStr(rs, 'description');
    article.content = RssArticleDaoImpl.nullableStr(rs, 'content');
    article.image = RssArticleDaoImpl.nullableStr(rs, 'image');
    article.group = RssArticleDaoImpl.str(rs, 'group');
    article.read = RssArticleDaoImpl.num(rs, 'read') !== 0;
    article.variable = RssArticleDaoImpl.nullableStr(rs, 'variable');
    article.type = RssArticleDaoImpl.num(rs, 'type');
    article.durPos = RssArticleDaoImpl.num(rs, 'durPos');
    return article;
  }

  private static str(rs: relationalStore.ResultSet, column: string): string {
    const index: number = RssArticleDaoImpl.idx(rs, column);
    if (index < 0 || rs.isColumnNull(index)) {
      return '';
    }
    return rs.getString(index);
  }

  private static nullableStr(rs: relationalStore.ResultSet, column: string): string | null {
    const index: number = RssArticleDaoImpl.idx(rs, column);
    if (index < 0 || rs.isColumnNull(index)) {
      return null;
    }
    return rs.getString(index);
  }

  private static num(rs: relationalStore.ResultSet, column: string): number {
    const index: number = RssArticleDaoImpl.idx(rs, column);
    if (index < 0 || rs.isColumnNull(index)) {
      return 0;
    }
    return rs.getLong(index);
  }

  private static idx(rs: relationalStore.ResultSet, column: string): number {
    try {
      return rs.getColumnIndex(column);
    } catch (err) {
      return -1;
    }
  }
}
