import { relationalStore } from '@kit.ArkData';
import { RssStar } from './entities/RssStar';
import { RssStarDao } from './dao/RssStarDao';

const COLUMNS: string = 'origin, sort, title, starTime, link, pubDate, description, content, image, ' +
  '`group`, variable, type, durPos';

const SQL_ALL: string = 'select * from rssStars order by starTime desc';

const SQL_GROUPS: string = 'select `group` from rssStars group by `group` order by `group`';

const SQL_BY_GROUP: string = 'select * from rssStars where `group` = ? order by starTime desc';

const SQL_GET: string = 'select * from rssStars where origin = ? and link = ?';

const SQL_INSERT: string = 'INSERT OR REPLACE INTO rssStars(' + COLUMNS + ') VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?)';

const SQL_UPDATE: string = 'UPDATE rssStars SET sort = ?, title = ?, starTime = ?, pubDate = ?, ' +
  'description = ?, content = ?, image = ?, `group` = ?, variable = ?, type = ?, durPos = ? ' +
  'WHERE origin = ? AND link = ?';

const SQL_UPDATE_ORIGIN: string = 'update rssStars set origin = ? where origin = ?';

const SQL_DELETE_BY_ORIGIN: string = 'delete from rssStars where origin = ?';

const SQL_DELETE: string = 'delete from rssStars where origin = ? and link = ?';

const SQL_DELETE_BY_GROUP: string = 'delete from rssStars where `group` = ?';

const SQL_DELETE_ALL: string = 'delete from rssStars';

/**
 * RssStarDao 的 RDB 实现 —— 上游 data/dao/RssStarDao.kt 的 12 个成员逐个对应。
 * 查询 SQL 由上游 @Query 逐字转换（:param → ? 占位符，字符串字面量不参与替换）；
 * 表 `group` 是 SQL 关键字，与上游一致用反引号包住。
 *
 * 与上游一致的两处语义：
 *  1. insert 用 REPLACE（主键 origin+link，收藏同一篇直接覆盖）；
 *  2. update 按复合主键 (origin, link) 更新主键之外的全部列。
 * 上游 insert/update 的 vararg 在本端收敛成单条（与 RssSourceDao 同口径）。
 */
export class RssStarDaoImpl implements RssStarDao {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  async all(): Promise<RssStar[]> {
    return this.queryList(SQL_ALL, []);
  }

  async flowGroups(): Promise<string[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_GROUPS, []);
    const list: string[] = [];
    try {
      while (rs.goToNextRow()) {
        list.push(RssStarDaoImpl.str(rs, 'group'));
      }
    } finally {
      rs.close();
    }
    return list;
  }

  async flowByGroup(group: string): Promise<RssStar[]> {
    return this.queryList(SQL_BY_GROUP, [group]);
  }

  async get(origin: string, link: string): Promise<RssStar | null> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_GET, [origin, link]);
    try {
      if (!rs.goToNextRow()) {
        return null;
      }
      return RssStarDaoImpl.read(rs);
    } finally {
      rs.close();
    }
  }

  async liveAll(): Promise<RssStar[]> {
    return this.queryList(SQL_ALL, []);
  }

  async insert(star: RssStar): Promise<void> {
    await this.store.executeSql(SQL_INSERT, RssStarDaoImpl.insertValues(star));
  }

  async update(star: RssStar): Promise<void> {
    await this.store.executeSql(SQL_UPDATE, RssStarDaoImpl.updateValues(star));
  }

  async updateOrigin(origin: string, oldOrigin: string): Promise<void> {
    await this.store.executeSql(SQL_UPDATE_ORIGIN, [origin, oldOrigin]);
  }

  async deleteByOrigin(origin: string): Promise<void> {
    await this.store.executeSql(SQL_DELETE_BY_ORIGIN, [origin]);
  }

  async delete(origin: string, link: string): Promise<void> {
    await this.store.executeSql(SQL_DELETE, [origin, link]);
  }

  async deleteByGroup(group: string): Promise<void> {
    await this.store.executeSql(SQL_DELETE_BY_GROUP, [group]);
  }

  async deleteAll(): Promise<void> {
    await this.store.executeSql(SQL_DELETE_ALL, []);
  }

  private async queryList(sql: string, args: relationalStore.ValueType[]): Promise<RssStar[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(sql, args);
    const list: RssStar[] = [];
    try {
      while (rs.goToNextRow()) {
        list.push(RssStarDaoImpl.read(rs));
      }
    } finally {
      rs.close();
    }
    return list;
  }

  /** 列序与 COLUMNS 一致 */
  private static insertValues(star: RssStar): relationalStore.ValueType[] {
    return [
      star.origin, star.sort, star.title, star.starTime, star.link, star.pubDate,
      star.description, star.content, star.image, star.group, star.variable, star.type, star.durPos
    ];
  }

  /** UPDATE 的 SET 列（主键 origin/link 之外）+ WHERE 主键 */
  private static updateValues(star: RssStar): relationalStore.ValueType[] {
    return [
      star.sort, star.title, star.starTime, star.pubDate, star.description, star.content,
      star.image, star.group, star.variable, star.type, star.durPos, star.origin, star.link
    ];
  }

  /** 行 → RssStar；缺列保留实体默认值（显式列表查询可能不带全部列） */
  private static read(rs: relationalStore.ResultSet): RssStar {
    const star: RssStar = new RssStar();
    star.origin = RssStarDaoImpl.str(rs, 'origin');
    star.sort = RssStarDaoImpl.str(rs, 'sort');
    star.title = RssStarDaoImpl.str(rs, 'title');
    star.starTime = RssStarDaoImpl.num(rs, 'starTime');
    star.link = RssStarDaoImpl.str(rs, 'link');
    star.pubDate = RssStarDaoImpl.nullableStr(rs, 'pubDate');
    star.description = RssStarDaoImpl.nullableStr(rs, 'description');
    star.content = RssStarDaoImpl.nullableStr(rs, 'content');
    star.image = RssStarDaoImpl.nullableStr(rs, 'image');
    star.group = RssStarDaoImpl.str(rs, 'group');
    star.variable = RssStarDaoImpl.nullableStr(rs, 'variable');
    star.type = RssStarDaoImpl.num(rs, 'type');
    star.durPos = RssStarDaoImpl.num(rs, 'durPos');
    return star;
  }

  private static str(rs: relationalStore.ResultSet, column: string): string {
    const index: number = RssStarDaoImpl.idx(rs, column);
    if (index < 0 || rs.isColumnNull(index)) {
      return '';
    }
    return rs.getString(index);
  }

  private static nullableStr(rs: relationalStore.ResultSet, column: string): string | null {
    const index: number = RssStarDaoImpl.idx(rs, column);
    if (index < 0 || rs.isColumnNull(index)) {
      return null;
    }
    return rs.getString(index);
  }

  private static num(rs: relationalStore.ResultSet, column: string): number {
    const index: number = RssStarDaoImpl.idx(rs, column);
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
