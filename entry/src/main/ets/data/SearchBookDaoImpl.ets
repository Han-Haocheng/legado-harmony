import { relationalStore } from '@kit.ArkData';
import { SearchBook } from './entities/SearchBook';
import { SearchBookDao } from './dao/SearchBookDao';

/**
 * SearchBookDao 的 RDB 实现（上游 data/dao/SearchBookDao.kt）。
 *
 * SQL 常量都由上游 @Query 经「Kotlin 常量内联 → 1.0 历史表列名改写 → 命名参数换 ? 」生成，
 * 不要在方法体里另写 SQL：改了上游查询就重跑 .agents 里的生成器。
 * 历史表的结果集列名是 snake_case，read() 按 LegacyColumnMap 的上游列 → 本端列取列；
 * book_sources_part 视图是 camelCase，两者都可能是 BookSourcePart 的来源，所以按双名列解析。
 */

const SQL_GET_SEARCH_BOOK: string = "select * from searchBooks where bookUrl = ?";

const SQL_GET_FIRST_BY_NAME_AUTHOR: string = "select * from searchBooks where name = ? and author = ? and origin in (select book_source_url from book_sources) order by originOrder limit 1";

const SQL_CHANGE_SOURCE_BY_GROUP: string = "select t1.name, t1.author, t1.origin, t1.originName, t1.coverUrl, t1.bookUrl, t1.type, t1.time, t1.intro, t1.kind, t1.latestChapterTitle, t1.tocUrl, t1.variable, t1.wordCount, t2.custom_order as originOrder, t1.chapterWordCountText, t1.respondTime, t1.chapterWordCount from searchBooks as t1 inner join book_sources as t2 on t1.origin = t2.book_source_url where t1.name = ? and t1.author like '%'||?||'%' and t2.enabled = 1 and (? = \"\" or t2.book_source_group like '%'||?||'%') order by t2.custom_order";

const SQL_CHANGE_SOURCE_SEARCH: string = "select t1.name, t1.author, t1.origin, t1.originName, t1.coverUrl, t1.bookUrl, t1.type, t1.time, t1.intro, t1.kind, t1.latestChapterTitle, t1.tocUrl, t1.variable, t1.wordCount, t2.custom_order as originOrder, t1.chapterWordCountText, t1.respondTime, t1.chapterWordCount from searchBooks as t1 inner join book_sources as t2 on t1.origin = t2.book_source_url where t1.name = ? and t1.author like '%'||?||'%' and (? = \"\" or t2.book_source_group like '%'||?||'%') and (originName like '%'||?||'%' or t1.latestChapterTitle like '%'||?||'%') and t2.enabled = 1 order by t2.custom_order";

const SQL_GET_ENABLE_HAS_COVER: string = "select t1.name, t1.author, t1.origin, t1.originName, t1.coverUrl, t1.bookUrl, t1.type, t1.time, t1.intro, t1.kind, t1.latestChapterTitle, t1.tocUrl, t1.variable, t1.wordCount, t2.custom_order as originOrder, t1.chapterWordCountText, t1.respondTime, t1.chapterWordCount from searchBooks as t1 inner join book_sources as t2 on t1.origin = t2.book_source_url where t1.name = ? and t1.author = ? and t1.coverUrl is not null and t1.coverUrl <> '' and t2.enabled = 1 order by t2.custom_order";

const SQL_CLEAR: string = "delete from searchBooks where name = ? and author = ?";

const SQL_CLEAR_EXPIRED: string = "delete from searchBooks where time < ?";

export class SearchBookDaoImpl implements SearchBookDao {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  async getSearchBook(bookUrl: string): Promise<SearchBook | null> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_GET_SEARCH_BOOK, [bookUrl]);
    try {
      if (!rs.goToNextRow()) {
        return null;
      }
      return SearchBookDaoImpl.read("SearchBook", rs) as SearchBook;
    } finally {
      rs.close();
    }
  }

  async getFirstByNameAuthor(name: string, author: string): Promise<SearchBook | null> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_GET_FIRST_BY_NAME_AUTHOR, [name, author]);
    try {
      if (!rs.goToNextRow()) {
        return null;
      }
      return SearchBookDaoImpl.read("SearchBook", rs) as SearchBook;
    } finally {
      rs.close();
    }
  }

  async changeSourceByGroup(name: string, author: string, sourceGroup: string): Promise<SearchBook[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_CHANGE_SOURCE_BY_GROUP, [name, author, sourceGroup, sourceGroup]);
    try {
      const list: SearchBook[] = [];
      while (rs.goToNextRow()) {
        list.push(SearchBookDaoImpl.read("SearchBook", rs) as SearchBook);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async changeSourceSearch(name: string, author: string, key: string, sourceGroup: string): Promise<SearchBook[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_CHANGE_SOURCE_SEARCH, [name, author, sourceGroup, sourceGroup, key, key]);
    try {
      const list: SearchBook[] = [];
      while (rs.goToNextRow()) {
        list.push(SearchBookDaoImpl.read("SearchBook", rs) as SearchBook);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async getEnableHasCover(name: string, author: string): Promise<SearchBook[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_GET_ENABLE_HAS_COVER, [name, author]);
    try {
      const list: SearchBook[] = [];
      while (rs.goToNextRow()) {
        list.push(SearchBookDaoImpl.read("SearchBook", rs) as SearchBook);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async insert(searchBook: SearchBook[]): Promise<void> {
    if (searchBook.length === 0) {
      return;
    }
    const rows: string[] = [];
    const args: relationalStore.ValueType[] = [];
    for (let i: number = 0; i < searchBook.length; i++) {
      rows.push("(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)");
      const rowValues: relationalStore.ValueType[] = SearchBookDaoImpl.valuesSearchBook(searchBook[i]);
      for (let j: number = 0; j < rowValues.length; j++) {
        args.push(rowValues[j]);
      }
    }
    await this.store.executeSql("INSERT OR REPLACE INTO searchBooks(bookUrl, origin, originName, type, name, author, kind, coverUrl, intro, wordCount, latestChapterTitle, tocUrl, time, variable, originOrder, chapterWordCountText, chapterWordCount, respondTime) VALUES " + rows.join(', '), args);
  }

  async insertBySearchBooks(searchBooks: SearchBook[]): Promise<void> {
    if (searchBooks.length === 0) {
      return;
    }
    const rows: string[] = [];
    const args: relationalStore.ValueType[] = [];
    for (let i: number = 0; i < searchBooks.length; i++) {
      rows.push("(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)");
      const rowValues: relationalStore.ValueType[] = SearchBookDaoImpl.valuesSearchBook(searchBooks[i]);
      for (let j: number = 0; j < rowValues.length; j++) {
        args.push(rowValues[j]);
      }
    }
    await this.store.executeSql("INSERT OR REPLACE INTO searchBooks(bookUrl, origin, originName, type, name, author, kind, coverUrl, intro, wordCount, latestChapterTitle, tocUrl, time, variable, originOrder, chapterWordCountText, chapterWordCount, respondTime) VALUES " + rows.join(', '), args);
  }

  async clear(name: string, author: string): Promise<void> {
    await this.store.executeSql(SQL_CLEAR, [name, author]);
  }

  async clearExpired(time: number): Promise<void> {
    await this.store.executeSql(SQL_CLEAR_EXPIRED, [time]);
  }

  async update(searchBook: SearchBook[]): Promise<void> {
    for (let i: number = 0; i < searchBook.length; i++) {
      await this.store.executeSql("UPDATE searchBooks SET origin = ?, originName = ?, type = ?, name = ?, author = ?, kind = ?, coverUrl = ?, intro = ?, wordCount = ?, latestChapterTitle = ?, tocUrl = ?, time = ?, variable = ?, originOrder = ?, chapterWordCountText = ?, chapterWordCount = ?, respondTime = ? WHERE bookUrl = ?", SearchBookDaoImpl.setValuesSearchBook(searchBook[i]));
    }
  }

  async delete(searchBook: SearchBook[]): Promise<void> {
    for (let i: number = 0; i < searchBook.length; i++) {
      await this.store.executeSql("DELETE FROM searchBooks WHERE bookUrl = ?", SearchBookDaoImpl.pkValuesSearchBook(searchBook[i]));
    }
  }

  /** 行 → 实体 / 投影；只读结果集里真实存在的列（显式列表查询可能缺列，缺列保留默认值） */
  private static read(entity: string, rs: relationalStore.ResultSet): SearchBook {
    if (entity === "SearchBook") {
      const m: SearchBook = new SearchBook();
      const i0: number = SearchBookDaoImpl.idx(rs, "bookUrl");
      if (i0 >= 0 && !rs.isColumnNull(i0)) {
        m.bookUrl = rs.getString(i0);
      }
      const i1: number = SearchBookDaoImpl.idx(rs, "origin");
      if (i1 >= 0 && !rs.isColumnNull(i1)) {
        m.origin = rs.getString(i1);
      }
      const i2: number = SearchBookDaoImpl.idx(rs, "originName");
      if (i2 >= 0 && !rs.isColumnNull(i2)) {
        m.originName = rs.getString(i2);
      }
      const i3: number = SearchBookDaoImpl.idx(rs, "type");
      if (i3 >= 0 && !rs.isColumnNull(i3)) {
        m.type = rs.getLong(i3);
      }
      const i4: number = SearchBookDaoImpl.idx(rs, "name");
      if (i4 >= 0 && !rs.isColumnNull(i4)) {
        m.name = rs.getString(i4);
      }
      const i5: number = SearchBookDaoImpl.idx(rs, "author");
      if (i5 >= 0 && !rs.isColumnNull(i5)) {
        m.author = rs.getString(i5);
      }
      const i6: number = SearchBookDaoImpl.idx(rs, "kind");
      if (i6 >= 0 && !rs.isColumnNull(i6)) {
        m.kind = rs.getString(i6);
      }
      const i7: number = SearchBookDaoImpl.idx(rs, "coverUrl");
      if (i7 >= 0 && !rs.isColumnNull(i7)) {
        m.coverUrl = rs.getString(i7);
      }
      const i8: number = SearchBookDaoImpl.idx(rs, "intro");
      if (i8 >= 0 && !rs.isColumnNull(i8)) {
        m.intro = rs.getString(i8);
      }
      const i9: number = SearchBookDaoImpl.idx(rs, "wordCount");
      if (i9 >= 0 && !rs.isColumnNull(i9)) {
        m.wordCount = rs.getString(i9);
      }
      const i10: number = SearchBookDaoImpl.idx(rs, "latestChapterTitle");
      if (i10 >= 0 && !rs.isColumnNull(i10)) {
        m.latestChapterTitle = rs.getString(i10);
      }
      const i11: number = SearchBookDaoImpl.idx(rs, "tocUrl");
      if (i11 >= 0 && !rs.isColumnNull(i11)) {
        m.tocUrl = rs.getString(i11);
      }
      const i12: number = SearchBookDaoImpl.idx(rs, "time");
      if (i12 >= 0 && !rs.isColumnNull(i12)) {
        m.time = rs.getLong(i12);
      }
      const i13: number = SearchBookDaoImpl.idx(rs, "variable");
      if (i13 >= 0 && !rs.isColumnNull(i13)) {
        m.variable = rs.getString(i13);
      }
      const i14: number = SearchBookDaoImpl.idx(rs, "originOrder");
      if (i14 >= 0 && !rs.isColumnNull(i14)) {
        m.originOrder = rs.getLong(i14);
      }
      const i15: number = SearchBookDaoImpl.idx(rs, "chapterWordCountText");
      if (i15 >= 0 && !rs.isColumnNull(i15)) {
        m.chapterWordCountText = rs.getString(i15);
      }
      const i16: number = SearchBookDaoImpl.idx(rs, "chapterWordCount");
      if (i16 >= 0 && !rs.isColumnNull(i16)) {
        m.chapterWordCount = rs.getLong(i16);
      }
      const i17: number = SearchBookDaoImpl.idx(rs, "respondTime");
      if (i17 >= 0 && !rs.isColumnNull(i17)) {
        m.respondTime = rs.getLong(i17);
      }
      return m;
    }
    throw new Error("未知实体: " + entity);
  }

  private static idx(rs: relationalStore.ResultSet, column: string): number {
    try {
      return rs.getColumnIndex(column);
    } catch (err) {
      return -1;
    }
  }

  /** 先按历史表列名（snake_case）找，找不到再按上游列名（视图 / 别名）找 */
  private static idxAny(rs: relationalStore.ResultSet, primary: string, fallback: string): number {
    const primaryIndex: number = SearchBookDaoImpl.idx(rs, primary);
    return primaryIndex >= 0 ? primaryIndex : SearchBookDaoImpl.idx(rs, fallback);
  }

  /** SearchBook → 全列绑定值（boolean 落 1/0） */
  private static valuesSearchBook(m: SearchBook): relationalStore.ValueType[] {
    return [m.bookUrl, m.origin, m.originName, m.type, m.name, m.author, m.kind, m.coverUrl, m.intro, m.wordCount, m.latestChapterTitle, m.tocUrl, m.time, m.variable, m.originOrder, m.chapterWordCountText, m.chapterWordCount, m.respondTime];
  }

  /** SearchBook → UPDATE 的 SET 列（主键之外）+ WHERE 主键 */
  private static setValuesSearchBook(m: SearchBook): relationalStore.ValueType[] {
    return [m.origin, m.originName, m.type, m.name, m.author, m.kind, m.coverUrl, m.intro, m.wordCount, m.latestChapterTitle, m.tocUrl, m.time, m.variable, m.originOrder, m.chapterWordCountText, m.chapterWordCount, m.respondTime, m.bookUrl];
  }

  /** SearchBook → DELETE 的主键绑定值 */
  private static pkValuesSearchBook(m: SearchBook): relationalStore.ValueType[] {
    return [m.bookUrl];
  }
}
