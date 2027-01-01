import { relationalStore } from '@kit.ArkData';
import { SearchContentHistory } from './entities/SearchContentHistory';
import { SearchContentHistoryDao } from './dao/SearchContentHistoryDao';

/** 列与 entities/SearchContentHistory.ets 一致：id / bookName / bookAuthor / `query` / time */
const COLUMNS: string = 'id, bookName, bookAuthor, `query`, time';

const SQL_ALL: string = 'SELECT ' + COLUMNS + ' FROM search_content_history ORDER BY time DESC';

const SQL_BY_BOOK: string = 'SELECT ' + COLUMNS + ' FROM search_content_history' +
  ' WHERE bookName = ? AND bookAuthor = ? ORDER BY time DESC';

// 上游 @PrimaryKey(autoGenerate = true)：Room KSP 生成的插入语句把主键写成 nullif(?, 0)，
// id=0 落 NULL 由 SQLite 发号，非 0 原样落库；直接绑 0 会让所有新建行都占 id=0（前后两次写互相顶掉）。
const SQL_INSERT: string = 'INSERT OR REPLACE INTO search_content_history(' + COLUMNS + ') VALUES(nullif(?, 0),?,?,?,?)';

const SQL_DELETE: string = 'DELETE FROM search_content_history WHERE id = ?';

const SQL_DELETE_BY_BOOK: string = 'DELETE FROM search_content_history WHERE bookName = ? AND bookAuthor = ?';

const SQL_DELETE_ALL: string = 'DELETE FROM search_content_history';

const SQL_GET: string = 'SELECT ' + COLUMNS + ' FROM search_content_history' +
  ' WHERE bookName = ? AND bookAuthor = ? AND `query` = ?';

/**
 * SearchContentHistoryDao 的 RDB 实现 —— 上游 data/dao/SearchContentHistoryDao.kt 的 7 个方法。
 * SQL 由上游 @Query 逐字转换（:param → ? 占位符；字符串字面量不参与替换）。
 * 写库 SQL 的 autoGenerate 主键口径见 SQL_INSERT 注释（Room KSP 生成面）。
 */
export class SearchContentHistoryDaoImpl implements SearchContentHistoryDao {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  async getAll(): Promise<SearchContentHistory[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_ALL, []);
    return SearchContentHistoryDaoImpl.readAll(rs);
  }

  async getByBook(bookName: string, bookAuthor: string): Promise<SearchContentHistory[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_BY_BOOK, [bookName, bookAuthor]);
    return SearchContentHistoryDaoImpl.readAll(rs);
  }

  async insert(history: SearchContentHistory): Promise<void> {
    await this.store.executeSql(SQL_INSERT, [history.id, history.bookName, history.bookAuthor, history.query, history.time]);
  }

  async delete(id: number): Promise<void> {
    await this.store.executeSql(SQL_DELETE, [id]);
  }

  async deleteByBook(bookName: string, bookAuthor: string): Promise<void> {
    await this.store.executeSql(SQL_DELETE_BY_BOOK, [bookName, bookAuthor]);
  }

  async deleteAll(): Promise<void> {
    await this.store.executeSql(SQL_DELETE_ALL, []);
  }

  async get(bookName: string, bookAuthor: string, query: string): Promise<SearchContentHistory | null> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_GET, [bookName, bookAuthor, query]);
    try {
      if (!rs.goToNextRow()) {
        return null;
      }
      return SearchContentHistoryDaoImpl.read(rs);
    } finally {
      rs.close();
    }
  }

  private static readAll(rs: relationalStore.ResultSet): SearchContentHistory[] {
    const list: SearchContentHistory[] = [];
    try {
      while (rs.goToNextRow()) {
        list.push(SearchContentHistoryDaoImpl.read(rs));
      }
    } finally {
      rs.close();
    }
    return list;
  }

  private static read(rs: relationalStore.ResultSet): SearchContentHistory {
    const item: SearchContentHistory = new SearchContentHistory();
    item.id = rs.getLong(rs.getColumnIndex('id'));
    item.bookName = rs.getString(rs.getColumnIndex('bookName'));
    item.bookAuthor = rs.getString(rs.getColumnIndex('bookAuthor'));
    item.query = rs.getString(rs.getColumnIndex('query'));
    item.time = rs.getLong(rs.getColumnIndex('time'));
    return item;
  }
}
