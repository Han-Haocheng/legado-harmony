import { relationalStore } from '@kit.ArkData';
import { Bookmark } from './entities/Bookmark';
import { BookmarkDao } from './dao/BookmarkDao';

const COLUMNS: string =
  'time, book_name, book_author, book_url, chapter_index, chapter_pos, chapter_name, book_text, content';

/** bookmarks 表的 RDB 实现。主键是 time。 */
export class BookmarkDaoImpl implements BookmarkDao {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  /** 上游 flowAll()：全量，按 bookName → bookAuthor → chapterIndex → chapterPos 排序（collate localized 本端用默认序） */
  async flowAll(): Promise<Bookmark[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(
      'SELECT ' + COLUMNS + ' FROM bookmarks ORDER BY book_name ASC, book_author ASC, chapter_index ASC, chapter_pos ASC');
    const list: Bookmark[] = [];
    try {
      while (rs.goToNextRow()) {
        list.push(this.readRow(rs));
      }
    } finally {
      rs.close();
    }
    return list;
  }

  /** 上游 getByBook(bookName, bookAuthor)：按「书名+作者」定位（换源后书签跟随，book_url 只是冗余列） */
  async getByBook(bookName: string, bookAuthor: string): Promise<Bookmark[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(
      'SELECT ' + COLUMNS + ' FROM bookmarks WHERE book_name=? AND book_author=? ORDER BY chapter_index ASC',
      [bookName, bookAuthor]);
    const list: Bookmark[] = [];
    try {
      while (rs.goToNextRow()) {
        list.push(this.readRow(rs));
      }
    } finally {
      rs.close();
    }
    return list;
  }

  async deleteAll(): Promise<void> {
    await this.store.executeSql('DELETE FROM bookmarks');
  }

  async exists(bookUrl: string, chapterIndex: number, chapterPos: number): Promise<boolean> {
    const rs: relationalStore.ResultSet = await this.store.querySql(
      'SELECT time FROM bookmarks WHERE book_url=? AND chapter_index=? AND chapter_pos=? LIMIT 1',
      [bookUrl, chapterIndex, chapterPos]);
    try {
      return rs.goToNextRow();
    } finally {
      rs.close();
    }
  }

  async insert(bookmark: Bookmark): Promise<void> {
    const args: relationalStore.ValueType[] = [
      bookmark.time, bookmark.bookName, bookmark.bookAuthor, bookmark.bookUrl,
      bookmark.chapterIndex, bookmark.chapterPos, bookmark.chapterName, bookmark.bookText, bookmark.content
    ];
    await this.store.executeSql(
      'INSERT OR REPLACE INTO bookmarks(' + COLUMNS + ') VALUES(?,?,?,?,?,?,?,?,?)', args);
  }

  async delete(time: number): Promise<void> {
    await this.store.executeSql('DELETE FROM bookmarks WHERE time=?', [time]);
  }

  async deleteByBook(bookUrl: string): Promise<void> {
    await this.store.executeSql('DELETE FROM bookmarks WHERE book_url=?', [bookUrl]);
  }

  /** 上游 getByChapterRange：区间 [startPos, endPos) 含头不含尾（上游 SQL 是 >= startPos and < endPos） */
  async getByChapterRange(bookName: string, bookAuthor: string, chapterIndex: number,
    startPos: number, endPos: number): Promise<Bookmark[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(
      'SELECT ' + COLUMNS + ' FROM bookmarks WHERE book_name=? AND book_author=? AND chapter_index=?' +
      ' AND chapter_pos>=? AND chapter_pos<?',
      [bookName, bookAuthor, chapterIndex, startPos, endPos]);
    const list: Bookmark[] = [];
    try {
      while (rs.goToNextRow()) {
        list.push(this.readRow(rs));
      }
    } finally {
      rs.close();
    }
    return list;
  }

  private readRow(rs: relationalStore.ResultSet): Bookmark {
    const bm = new Bookmark();
    bm.time = rs.getLong(rs.getColumnIndex('time'));
    bm.bookName = rs.getString(rs.getColumnIndex('book_name'));
    bm.bookAuthor = rs.getString(rs.getColumnIndex('book_author'));
    bm.bookUrl = rs.getString(rs.getColumnIndex('book_url'));
    bm.chapterIndex = rs.getLong(rs.getColumnIndex('chapter_index'));
    bm.chapterPos = rs.getLong(rs.getColumnIndex('chapter_pos'));
    bm.chapterName = rs.getString(rs.getColumnIndex('chapter_name'));
    bm.bookText = rs.getString(rs.getColumnIndex('book_text'));
    bm.content = rs.getString(rs.getColumnIndex('content'));
    return bm;
  }
}
