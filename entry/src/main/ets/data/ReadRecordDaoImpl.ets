import { relationalStore } from '@kit.ArkData';
import { ReadRecord } from './entities/ReadRecord';
import { ReadRecordDetail } from './entities/ReadRecordDetail';
import { ReadRecordSession } from './entities/ReadRecordSession';
import { HomeRecentBookRow } from './entities/readRecord/HomeRecentBookRow';
import { ReadRecordDao } from './dao/ReadRecordDao';

/**
 * ReadRecordDao 的 RDB 实现（上游 `data/dao/ReadRecordDao.kt`）。
 *
 * SQL 逐条照抄上游 @Query；表与列名沿用 1.0 历史表（readRecord / readRecordDetail / readRecordSession，
 * 列名 camelCase，建表语句见 data/AppDatabaseSchema.ets）。
 * 上游 `@Insert(onConflict = REPLACE)` → INSERT OR REPLACE；`@Update`/`@Delete` 按主键落语句。
 */

const SQL_ALL_RECORD: string = 'SELECT deviceId, bookName, bookAuthor, readTime, lastRead FROM readRecord';

const SQL_TOTAL_READ_TIME: string = 'SELECT sum(readTime) FROM readRecord';

const SQL_TOTAL_READ_BOOK_COUNT: string = 'SELECT COUNT(*) FROM (SELECT 1 FROM readRecord '
  + 'GROUP BY bookName, bookAuthor)';

const SQL_READ_TIME_BY_DATE: string = 'SELECT SUM(readTime) FROM readRecordDetail WHERE date = ?';

/** 上游 observeRecentHomeBooks：readRecord × books 联查，按 lastRead 倒序取前 limit 条。 */
const SQL_RECENT_HOME_BOOKS: string = 'SELECT r.bookName, r.bookAuthor, b.book_url, b.origin, b.cover_url, '
  + 'b.custom_cover_url, b.dur_chapter_title, b.total_chapter_num, b.dur_chapter_index '
  + 'FROM readRecord r LEFT JOIN books b ON b.name = r.bookName AND b.author = r.bookAuthor '
  + 'ORDER BY r.lastRead DESC LIMIT ?';

const SQL_ALL_DETAIL: string = 'SELECT deviceId, bookName, bookAuthor, date, readTime, readWords, '
  + 'firstReadTime, lastReadTime FROM readRecordDetail';

const SQL_ALL_SESSION: string = 'SELECT id, deviceId, bookName, bookAuthor, bookUrl, startTime, endTime, words '
  + 'FROM readRecordSession';

const SQL_RECORD_BY_KEY: string = 'SELECT deviceId, bookName, bookAuthor, readTime, lastRead FROM readRecord '
  + 'WHERE deviceId = ? AND bookName = ? AND bookAuthor = ?';

const SQL_RECORDS_BY_BOOK: string = 'SELECT deviceId, bookName, bookAuthor, readTime, lastRead FROM readRecord '
  + 'WHERE bookName = ? AND bookAuthor = ?';

const SQL_INSERT_RECORD: string = 'INSERT OR REPLACE INTO readRecord '
  + '(deviceId, bookName, bookAuthor, readTime, lastRead) VALUES (?, ?, ?, ?, ?)';

const SQL_UPDATE_RECORD: string = 'UPDATE readRecord SET readTime = ?, lastRead = ? '
  + 'WHERE deviceId = ? AND bookName = ? AND bookAuthor = ?';

const SQL_DELETE_RECORD: string = 'DELETE FROM readRecord WHERE deviceId = ? AND bookName = ? AND bookAuthor = ?';

const SQL_DELETE_RECORD_BY_NAME: string = 'DELETE FROM readRecord WHERE bookName = ? AND bookAuthor = ?';

const SQL_CLEAR_RECORD: string = 'DELETE FROM readRecord';

const SQL_RECORDS_SORTED: string = 'SELECT deviceId, bookName, bookAuthor, readTime, lastRead FROM readRecord '
  + 'ORDER BY lastRead DESC';

const SQL_SEARCH_RECORDS: string = 'SELECT deviceId, bookName, bookAuthor, readTime, lastRead FROM readRecord '
  + "WHERE bookName LIKE '%' || ? || '%' OR bookAuthor LIKE '%' || ? || '%' ORDER BY lastRead DESC";

const SQL_READ_TIME_FLOW: string = 'SELECT SUM(readTime) FROM readRecord WHERE bookName = ? AND bookAuthor = ?';

const SQL_INSERT_DETAIL: string = 'INSERT OR REPLACE INTO readRecordDetail '
  + '(deviceId, bookName, bookAuthor, date, readTime, readWords, firstReadTime, lastReadTime) '
  + 'VALUES (?, ?, ?, ?, ?, ?, ?, ?)';

const SQL_DETAIL_BY_KEY: string = 'SELECT deviceId, bookName, bookAuthor, date, readTime, readWords, '
  + 'firstReadTime, lastReadTime FROM readRecordDetail '
  + 'WHERE deviceId = ? AND bookName = ? AND bookAuthor = ? AND date = ?';

const SQL_DETAILS_BY_BOOK: string = 'SELECT deviceId, bookName, bookAuthor, date, readTime, readWords, '
  + 'firstReadTime, lastReadTime FROM readRecordDetail WHERE deviceId = ? AND bookName = ? AND bookAuthor = ?';

const SQL_DELETE_DETAIL: string = 'DELETE FROM readRecordDetail '
  + 'WHERE deviceId = ? AND bookName = ? AND bookAuthor = ? AND date = ?';

const SQL_DELETE_DETAILS_BY_NAME: string = 'DELETE FROM readRecordDetail WHERE bookName = ? AND bookAuthor = ?';

const SQL_DELETE_DETAIL_BY_DATE: string = 'DELETE FROM readRecordDetail '
  + 'WHERE bookName = ? AND bookAuthor = ? AND date = ?';

const SQL_DELETE_DETAILS_BY_BOOK: string = 'DELETE FROM readRecordDetail '
  + 'WHERE deviceId = ? AND bookName = ? AND bookAuthor = ?';

const SQL_CLEAR_DETAILS: string = 'DELETE FROM readRecordDetail';

const SQL_ALL_DETAILS_ORDERED: string = 'SELECT deviceId, bookName, bookAuthor, date, readTime, readWords, '
  + 'firstReadTime, lastReadTime FROM readRecordDetail ORDER BY date DESC, lastReadTime DESC';

const SQL_SEARCH_DETAILS: string = 'SELECT deviceId, bookName, bookAuthor, date, readTime, readWords, '
  + 'firstReadTime, lastReadTime FROM readRecordDetail '
  + "WHERE bookName LIKE '%' || ? || '%' OR bookAuthor LIKE '%' || ? || '%' "
  + 'ORDER BY date DESC, lastReadTime DESC';

const SQL_INSERT_SESSION: string = 'INSERT OR REPLACE INTO readRecordSession '
  + '(deviceId, bookName, bookAuthor, bookUrl, startTime, endTime, words) VALUES (?, ?, ?, ?, ?, ?, ?)';

const SQL_UPDATE_SESSION: string = 'UPDATE readRecordSession SET deviceId = ?, bookName = ?, bookAuthor = ?, '
  + 'bookUrl = ?, startTime = ?, endTime = ?, words = ? WHERE id = ?';

/** 上游 `@Query("SELECT * FROM readRecordSession WHERE bookUrl = :bookUrl ORDER BY startTime ASC")` */
const SQL_SESSIONS_BY_URL: string = 'SELECT id, deviceId, bookName, bookAuthor, bookUrl, startTime, endTime, words '
  + 'FROM readRecordSession WHERE bookUrl = ? ORDER BY startTime ASC';

/** 上游 reassignSessionOwnership：旧副本的时段整体改挂到新副本，书名作者同步改写 */
const SQL_REASSIGN_SESSION_OWNERSHIP: string = 'UPDATE readRecordSession SET bookUrl = ?, bookName = ?, '
  + 'bookAuthor = ? WHERE bookUrl = ?';

const SQL_DELETE_SESSION: string = 'DELETE FROM readRecordSession WHERE id = ?';

const SQL_DELETE_SESSIONS_BY_NAME: string = 'DELETE FROM readRecordSession WHERE bookName = ? AND bookAuthor = ?';

const SQL_DELETE_SESSIONS_BY_BOOK: string = 'DELETE FROM readRecordSession '
  + 'WHERE deviceId = ? AND bookName = ? AND bookAuthor = ?';

const SQL_DELETE_SESSIONS_BY_DATE: string = 'DELETE FROM readRecordSession WHERE deviceId = ? AND bookName = ? '
  + "AND bookAuthor = ? AND STRFTIME('%Y-%m-%d', datetime(startTime/1000, 'unixepoch', 'localtime')) = ?";

const SQL_CLEAR_SESSIONS: string = 'DELETE FROM readRecordSession';

const SQL_DELETE_DUP_SESSIONS: string = 'DELETE FROM readRecordSession WHERE id NOT IN ('
  + 'SELECT MIN(id) FROM readRecordSession '
  + 'GROUP BY bookName, bookAuthor, bookUrl, startTime, endTime, words)';

const SQL_DELETE_DUP_SESSIONS_BY_BOOK: string = 'DELETE FROM readRecordSession WHERE id NOT IN ('
  + 'SELECT MIN(id) FROM readRecordSession WHERE deviceId = ? AND bookName = ? AND bookAuthor = ? '
  + 'GROUP BY bookName, bookAuthor, bookUrl, startTime, endTime, words) '
  + 'AND deviceId = ? AND bookName = ? AND bookAuthor = ?';

const SQL_SESSION_BY_KEY: string = 'SELECT id, deviceId, bookName, bookAuthor, bookUrl, startTime, endTime, words '
  + 'FROM readRecordSession WHERE deviceId = ? AND bookName = ? AND bookAuthor = ? AND bookUrl = ? '
  + 'AND startTime = ? AND endTime = ? AND words = ? LIMIT 1';

const SQL_SESSIONS_BY_BOOK: string = 'SELECT id, deviceId, bookName, bookAuthor, bookUrl, startTime, endTime, '
  + 'words FROM readRecordSession WHERE deviceId = ? AND bookName = ? AND bookAuthor = ?';

const SQL_ALL_SESSIONS: string = 'SELECT id, deviceId, bookName, bookAuthor, bookUrl, startTime, endTime, words '
  + 'FROM readRecordSession ORDER BY startTime ASC';

function columnIndex(rs: relationalStore.ResultSet, name: string): number {
  return rs.getColumnIndex(name);
}

function readRecordRow(rs: relationalStore.ResultSet): ReadRecord {
  const record = new ReadRecord();
  record.deviceId = rs.getString(columnIndex(rs, 'deviceId'));
  record.bookName = rs.getString(columnIndex(rs, 'bookName'));
  record.bookAuthor = rs.getString(columnIndex(rs, 'bookAuthor'));
  record.readTime = rs.getLong(columnIndex(rs, 'readTime'));
  record.lastRead = rs.getLong(columnIndex(rs, 'lastRead'));
  return record;
}

function readDetailRow(rs: relationalStore.ResultSet): ReadRecordDetail {
  const detail = new ReadRecordDetail();
  detail.deviceId = rs.getString(columnIndex(rs, 'deviceId'));
  detail.bookName = rs.getString(columnIndex(rs, 'bookName'));
  detail.bookAuthor = rs.getString(columnIndex(rs, 'bookAuthor'));
  detail.date = rs.getString(columnIndex(rs, 'date'));
  detail.readTime = rs.getLong(columnIndex(rs, 'readTime'));
  detail.readWords = rs.getLong(columnIndex(rs, 'readWords'));
  detail.firstReadTime = rs.getLong(columnIndex(rs, 'firstReadTime'));
  detail.lastReadTime = rs.getLong(columnIndex(rs, 'lastReadTime'));
  return detail;
}

function readSessionRow(rs: relationalStore.ResultSet): ReadRecordSession {
  const session = new ReadRecordSession();
  session.id = rs.getLong(columnIndex(rs, 'id'));
  session.deviceId = rs.getString(columnIndex(rs, 'deviceId'));
  session.bookName = rs.getString(columnIndex(rs, 'bookName'));
  session.bookAuthor = rs.getString(columnIndex(rs, 'bookAuthor'));
  session.bookUrl = rs.getString(columnIndex(rs, 'bookUrl'));
  session.startTime = rs.getLong(columnIndex(rs, 'startTime'));
  session.endTime = rs.getLong(columnIndex(rs, 'endTime'));
  session.words = rs.getLong(columnIndex(rs, 'words'));
  return session;
}

/** readRecord 表（设备 + 书名 + 作者 主键）的 RDB 实现。 */
export class ReadRecordDaoImpl implements ReadRecordDao {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  async all(): Promise<ReadRecord[]> {
    return await this.queryRecords(SQL_ALL_RECORD, []);
  }

  async allDetail(): Promise<ReadRecordDetail[]> {
    return await this.queryDetails(SQL_ALL_DETAIL, []);
  }

  async allSession(): Promise<ReadRecordSession[]> {
    return await this.querySessions(SQL_ALL_SESSION, []);
  }

  async getReadRecord(deviceId: string, bookName: string, bookAuthor: string): Promise<ReadRecord | null> {
    const rows: ReadRecord[] = await this.queryRecords(SQL_RECORD_BY_KEY, [deviceId, bookName, bookAuthor]);
    return rows.length > 0 ? rows[0] : null;
  }

  async getReadRecordsByName(bookName: string, bookAuthor: string): Promise<ReadRecord[]> {
    return await this.queryRecords(SQL_RECORDS_BY_BOOK, [bookName, bookAuthor]);
  }

  async insert(record: ReadRecord): Promise<void> {
    await this.store.executeSql(SQL_INSERT_RECORD,
      [record.deviceId, record.bookName, record.bookAuthor, record.readTime, record.lastRead]);
  }

  async update(record: ReadRecord): Promise<void> {
    await this.store.executeSql(SQL_UPDATE_RECORD,
      [record.readTime, record.lastRead, record.deviceId, record.bookName, record.bookAuthor]);
  }

  async deleteReadRecord(record: ReadRecord): Promise<void> {
    await this.store.executeSql(SQL_DELETE_RECORD, [record.deviceId, record.bookName, record.bookAuthor]);
  }

  async deleteByName(bookName: string, bookAuthor: string): Promise<void> {
    await this.store.executeSql(SQL_DELETE_RECORD_BY_NAME, [bookName, bookAuthor]);
  }

  async clear(): Promise<void> {
    await this.store.executeSql(SQL_CLEAR_RECORD);
  }

  async getAllReadRecordsSortedByLastRead(): Promise<ReadRecord[]> {
    return await this.queryRecords(SQL_RECORDS_SORTED, []);
  }

  async searchReadRecordsByLastRead(query: string): Promise<ReadRecord[]> {
    return await this.queryRecords(SQL_SEARCH_RECORDS, [query, query]);
  }

  async getReadTimeFlow(bookName: string, bookAuthor: string): Promise<number | null> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_READ_TIME_FLOW, [bookName, bookAuthor]);
    try {
      if (!rs.goToFirstRow()) return null;
      if (rs.isColumnNull(0)) return null;
      return rs.getLong(0);
    } finally {
      rs.close();
    }
  }

  async getTotalReadTime(): Promise<number | null> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_TOTAL_READ_TIME, []);
    try {
      if (!rs.goToFirstRow()) return null;
      if (rs.isColumnNull(0)) return null;
      return rs.getLong(0);
    } finally {
      rs.close();
    }
  }

  async observeTotalReadBookCount(): Promise<number> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_TOTAL_READ_BOOK_COUNT, []);
    try {
      if (!rs.goToFirstRow()) return 0;
      return rs.getLong(0);
    } finally {
      rs.close();
    }
  }

  async observeReadTimeByDate(date: string): Promise<number | null> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_READ_TIME_BY_DATE, [date]);
    try {
      if (!rs.goToFirstRow()) return null;
      if (rs.isColumnNull(0)) return null;
      return rs.getLong(0);
    } finally {
      rs.close();
    }
  }

  async observeRecentHomeBooks(limit: number): Promise<HomeRecentBookRow[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_RECENT_HOME_BOOKS, [limit]);
    const rows: HomeRecentBookRow[] = [];
    try {
      while (rs.goToNextRow()) {
        rows.push(new HomeRecentBookRow(
          rs.getString(0),
          rs.getString(1),
          rs.isColumnNull(2) ? null : rs.getString(2),
          rs.isColumnNull(3) ? null : rs.getString(3),
          rs.isColumnNull(4) ? null : rs.getString(4),
          rs.isColumnNull(5) ? null : rs.getString(5),
          rs.isColumnNull(6) ? null : rs.getString(6),
          rs.isColumnNull(7) ? null : rs.getLong(7),
          rs.isColumnNull(8) ? null : rs.getLong(8)));
      }
    } finally {
      rs.close();
    }
    return rows;
  }

  async insertDetail(detail: ReadRecordDetail): Promise<void> {
    await this.store.executeSql(SQL_INSERT_DETAIL, [detail.deviceId, detail.bookName, detail.bookAuthor,
      detail.date, detail.readTime, detail.readWords, detail.firstReadTime, detail.lastReadTime]);
  }

  async getDetail(deviceId: string, bookName: string, bookAuthor: string,
                  date: string): Promise<ReadRecordDetail | null> {
    const rows: ReadRecordDetail[] = await this.queryDetails(SQL_DETAIL_BY_KEY, [deviceId, bookName, bookAuthor, date]);
    return rows.length > 0 ? rows[0] : null;
  }

  async getDetailsByBook(deviceId: string, bookName: string, bookAuthor: string): Promise<ReadRecordDetail[]> {
    return await this.queryDetails(SQL_DETAILS_BY_BOOK, [deviceId, bookName, bookAuthor]);
  }

  async deleteDetail(detail: ReadRecordDetail): Promise<void> {
    await this.store.executeSql(SQL_DELETE_DETAIL,
      [detail.deviceId, detail.bookName, detail.bookAuthor, detail.date]);
  }

  async deleteDetailByName(bookName: string, bookAuthor: string): Promise<void> {
    await this.store.executeSql(SQL_DELETE_DETAILS_BY_NAME, [bookName, bookAuthor]);
  }

  async deleteDetailByNameAndDate(bookName: string, bookAuthor: string, date: string): Promise<void> {
    await this.store.executeSql(SQL_DELETE_DETAIL_BY_DATE, [bookName, bookAuthor, date]);
  }

  async deleteDetailsByBook(deviceId: string, bookName: string, bookAuthor: string): Promise<void> {
    await this.store.executeSql(SQL_DELETE_DETAILS_BY_BOOK, [deviceId, bookName, bookAuthor]);
  }

  async clearDetails(): Promise<void> {
    await this.store.executeSql(SQL_CLEAR_DETAILS);
  }

  async getAllDetails(): Promise<ReadRecordDetail[]> {
    return await this.queryDetails(SQL_ALL_DETAILS_ORDERED, []);
  }

  async searchDetails(query: string): Promise<ReadRecordDetail[]> {
    return await this.queryDetails(SQL_SEARCH_DETAILS, [query, query]);
  }

  async insertSession(session: ReadRecordSession): Promise<void> {
    await this.store.executeSql(SQL_INSERT_SESSION, [session.deviceId, session.bookName, session.bookAuthor,
      session.bookUrl, session.startTime, session.endTime, session.words]);
  }

  async updateSession(session: ReadRecordSession): Promise<void> {
    await this.store.executeSql(SQL_UPDATE_SESSION, [session.deviceId, session.bookName, session.bookAuthor,
      session.bookUrl, session.startTime, session.endTime, session.words, session.id]);
  }

  async deleteSession(session: ReadRecordSession): Promise<void> {
    await this.store.executeSql(SQL_DELETE_SESSION, [session.id]);
  }

  async deleteSessionByName(bookName: string, bookAuthor: string): Promise<void> {
    await this.store.executeSql(SQL_DELETE_SESSIONS_BY_NAME, [bookName, bookAuthor]);
  }

  async deleteSessionsByBook(deviceId: string, bookName: string, bookAuthor: string): Promise<void> {
    await this.store.executeSql(SQL_DELETE_SESSIONS_BY_BOOK, [deviceId, bookName, bookAuthor]);
  }

  async deleteSessionsByBookAndDate(deviceId: string, bookName: string, bookAuthor: string,
                                    date: string): Promise<void> {
    await this.store.executeSql(SQL_DELETE_SESSIONS_BY_DATE, [deviceId, bookName, bookAuthor, date]);
  }

  async clearSessions(): Promise<void> {
    await this.store.executeSql(SQL_CLEAR_SESSIONS);
  }

  async deleteDuplicateSessions(): Promise<void> {
    await this.store.executeSql(SQL_DELETE_DUP_SESSIONS);
  }

  async deleteDuplicateSessionsByBook(deviceId: string, bookName: string, bookAuthor: string): Promise<void> {
    await this.store.executeSql(SQL_DELETE_DUP_SESSIONS_BY_BOOK,
      [deviceId, bookName, bookAuthor, deviceId, bookName, bookAuthor]);
  }

  async getSession(deviceId: string, bookName: string, bookAuthor: string, bookUrl: string,
                   startTime: number, endTime: number, words: number): Promise<ReadRecordSession | null> {
    const rows: ReadRecordSession[] = await this.querySessions(SQL_SESSION_BY_KEY,
      [deviceId, bookName, bookAuthor, bookUrl, startTime, endTime, words]);
    return rows.length > 0 ? rows[0] : null;
  }

  async getSessionsByBook(deviceId: string, bookName: string, bookAuthor: string): Promise<ReadRecordSession[]> {
    return await this.querySessions(SQL_SESSIONS_BY_BOOK, [deviceId, bookName, bookAuthor]);
  }

  async getAllSessions(): Promise<ReadRecordSession[]> {
    return await this.querySessions(SQL_ALL_SESSIONS, []);
  }

  async getSessionsByBookUrl(bookUrl: string): Promise<ReadRecordSession[]> {
    return await this.querySessions(SQL_SESSIONS_BY_URL, [bookUrl]);
  }

  async reassignSessionOwnership(oldBookUrl: string, newBookUrl: string, newBookName: string,
                                 newBookAuthor: string): Promise<void> {
    await this.store.executeSql(SQL_REASSIGN_SESSION_OWNERSHIP,
      [newBookUrl, newBookName, newBookAuthor, oldBookUrl]);
  }

  private async queryRecords(sql: string, args: relationalStore.ValueType[]): Promise<ReadRecord[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(sql, args);
    const list: ReadRecord[] = [];
    try {
      while (rs.goToNextRow()) {
        list.push(readRecordRow(rs));
      }
    } finally {
      rs.close();
    }
    return list;
  }

  private async queryDetails(sql: string, args: relationalStore.ValueType[]): Promise<ReadRecordDetail[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(sql, args);
    const list: ReadRecordDetail[] = [];
    try {
      while (rs.goToNextRow()) {
        list.push(readDetailRow(rs));
      }
    } finally {
      rs.close();
    }
    return list;
  }

  private async querySessions(sql: string, args: relationalStore.ValueType[]): Promise<ReadRecordSession[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(sql, args);
    const list: ReadRecordSession[] = [];
    try {
      while (rs.goToNextRow()) {
        list.push(readSessionRow(rs));
      }
    } finally {
      rs.close();
    }
    return list;
  }
}
