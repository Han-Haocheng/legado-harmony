import { relationalStore } from '@kit.ArkData';
import { Cookie } from './entities/Cookie';
import { CookieDao } from './dao/CookieDao';

/**
 * CookieDao 的 RDB 实现 —— 上游 data/dao/CookieDao.kt 的 6 个方法逐个对应。
 * 查询 SQL 由上游 @Query 逐字转换（:param → ? 占位符，字符串字面量不参与替换）。
 * 上游 Room 的同步 / Flow 形态在本端统一成 Promise。
 */
export class CookieDaoImpl implements CookieDao {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  async get(url: string): Promise<Cookie | null> {
    const rs: relationalStore.ResultSet = await this.store.querySql("SELECT * FROM cookies Where url = ?", [url]);
    try {
      if (!rs.goToNextRow()) {
        return null;
      }
      return CookieDaoImpl.read("Cookie", rs) as Cookie;
    } finally {
      rs.close();
    }
  }

  async getOkHttpCookies(): Promise<Cookie[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("select * from cookies where url like '%|%'", []);
    try {
      const list: Cookie[] = [];
      while (rs.goToNextRow()) {
        list.push(CookieDaoImpl.read("Cookie", rs) as Cookie);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async insert(cookie: Cookie): Promise<void> {
    await this.store.executeSql("INSERT OR REPLACE INTO cookies(url, cookie) VALUES(?,?)", CookieDaoImpl.values(cookie));
  }

  /** 上游 vararg 的批量等价（同 url 覆盖） */
  async insertAll(cookies: Cookie[]): Promise<void> {
    for (const cookie of cookies) {
      await this.insert(cookie);
    }
  }

  async update(cookie: Cookie): Promise<void> {
    await this.store.executeSql("UPDATE cookies SET cookie = ? WHERE url = ?", CookieDaoImpl.setValues(cookie));
  }

  async delete(url: string): Promise<void> {
    await this.store.executeSql("delete from cookies where url = ?", [url]);
  }

  async deleteOkHttp(): Promise<void> {
    await this.store.executeSql("delete from cookies where url like '%|%'", []);
  }

  /** 行 → 实体：只读结果集里真实存在的列（显式列表查询也可能缺列，缺列保留实体默认值） */
  private static read(entity: string, rs: relationalStore.ResultSet): Cookie {
  const m: Cookie = new Cookie();
  const i0: number = CookieDaoImpl.idx(rs, "url");
  if (i0 >= 0 && !rs.isColumnNull(i0)) {
    m.url = rs.getString(i0);
  }
  const i1: number = CookieDaoImpl.idx(rs, "cookie");
  if (i1 >= 0 && !rs.isColumnNull(i1)) {
    m.cookie = rs.getString(i1);
  }
  return m;
  }

  private static idx(rs: relationalStore.ResultSet, column: string): number {
    try {
      return rs.getColumnIndex(column);
    } catch (err) {
      return -1;
    }
  }

  /** Cookie → 全列绑定值（boolean 落 1/0） */
  private static values(m: Cookie): relationalStore.ValueType[] {
    return [m.url, m.cookie];
  }

  /** Cookie → UPDATE 的 SET 列（主键之外）+ WHERE 主键 */
  private static setValues(m: Cookie): relationalStore.ValueType[] {
    return [m.cookie, m.url];
  }

  /** Cookie → DELETE 的主键绑定值 */
  private static pkValues(m: Cookie): relationalStore.ValueType[] {
    return [m.url];
  }
}
