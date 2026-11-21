import { relationalStore } from '@kit.ArkData';
import { SearchKeyword } from './entities/SearchKeyword';
import { SearchKeywordDao } from './dao/SearchKeywordDao';

/**
 * SearchKeywordDao 的 RDB 实现 —— 上游 data/dao/SearchKeywordDao.kt 的 8 个方法逐个对应。
 * 查询 SQL 由上游 @Query 逐字转换（:param → ? 占位符，字符串字面量不参与替换）。
 * 上游 Room 的同步 / Flow 形态在本端统一成 Promise。
 */
export class SearchKeywordDaoImpl implements SearchKeywordDao {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  async flowByUsage(): Promise<SearchKeyword[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("SELECT * FROM search_keywords ORDER BY usage DESC", []);
    try {
      const list: SearchKeyword[] = [];
      while (rs.goToNextRow()) {
        list.push(SearchKeywordDaoImpl.read("SearchKeyword", rs) as SearchKeyword);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowByTime(): Promise<SearchKeyword[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("SELECT * FROM search_keywords ORDER BY lastUseTime DESC", []);
    try {
      const list: SearchKeyword[] = [];
      while (rs.goToNextRow()) {
        list.push(SearchKeywordDaoImpl.read("SearchKeyword", rs) as SearchKeyword);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowSearch(key: string): Promise<SearchKeyword[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("SELECT * FROM search_keywords where word like '%'||?||'%' ORDER BY usage DESC", [key]);
    try {
      const list: SearchKeyword[] = [];
      while (rs.goToNextRow()) {
        list.push(SearchKeywordDaoImpl.read("SearchKeyword", rs) as SearchKeyword);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async get(key: string): Promise<SearchKeyword | null> {
    const rs: relationalStore.ResultSet = await this.store.querySql("select * from search_keywords where word = ?", [key]);
    try {
      if (!rs.goToNextRow()) {
        return null;
      }
      return SearchKeywordDaoImpl.read("SearchKeyword", rs) as SearchKeyword;
    } finally {
      rs.close();
    }
  }

  async insert(keywords: SearchKeyword): Promise<void> {
    await this.store.executeSql("INSERT OR REPLACE INTO search_keywords(word, usage, lastUseTime) VALUES(?,?,?)", SearchKeywordDaoImpl.values(keywords));
  }

  async update(keywords: SearchKeyword): Promise<void> {
    await this.store.executeSql("UPDATE search_keywords SET usage = ?, lastUseTime = ? WHERE word = ?", SearchKeywordDaoImpl.setValues(keywords));
  }

  async delete(keywords: SearchKeyword): Promise<void> {
    await this.store.executeSql("DELETE FROM search_keywords WHERE word = ?", SearchKeywordDaoImpl.pkValues(keywords));
  }

  async deleteAll(): Promise<void> {
    await this.store.executeSql("DELETE FROM search_keywords", []);
  }

  /** 行 → 实体：只读结果集里真实存在的列（显式列表查询也可能缺列，缺列保留实体默认值） */
  private static read(entity: string, rs: relationalStore.ResultSet): SearchKeyword {
  const m: SearchKeyword = new SearchKeyword();
  const i0: number = SearchKeywordDaoImpl.idx(rs, "word");
  if (i0 >= 0 && !rs.isColumnNull(i0)) {
    m.word = rs.getString(i0);
  }
  const i1: number = SearchKeywordDaoImpl.idx(rs, "usage");
  if (i1 >= 0 && !rs.isColumnNull(i1)) {
    m.usage = rs.getLong(i1);
  }
  const i2: number = SearchKeywordDaoImpl.idx(rs, "lastUseTime");
  if (i2 >= 0 && !rs.isColumnNull(i2)) {
    m.lastUseTime = rs.getLong(i2);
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

  /** SearchKeyword → 全列绑定值（boolean 落 1/0） */
  private static values(m: SearchKeyword): relationalStore.ValueType[] {
    return [m.word, m.usage, m.lastUseTime];
  }

  /** SearchKeyword → UPDATE 的 SET 列（主键之外）+ WHERE 主键 */
  private static setValues(m: SearchKeyword): relationalStore.ValueType[] {
    return [m.usage, m.lastUseTime, m.word];
  }

  /** SearchKeyword → DELETE 的主键绑定值 */
  private static pkValues(m: SearchKeyword): relationalStore.ValueType[] {
    return [m.word];
  }
}
