import { relationalStore } from '@kit.ArkData';
import { BookMarking } from './entities/BookMarking';
import { BookMarkingDao } from './dao/BookMarkingDao';

const COLUMNS: string = 'id, bookUrl, bookName, bookAuthor, chapterIndex, anchorJson, styleJson, note, ' +
  'chapterName, enabled, createdAt, updatedAt';

/** 上游 BookMarkingDao 里两条排序口径：列表按 书名/作者/章序/创建时间，章节同步按创建时间 */
const ORDER_LIST: string = ' ORDER BY bookName COLLATE LOCALIZED, bookAuthor COLLATE LOCALIZED, chapterIndex, createdAt';

const SQL_ALL: string = 'SELECT ' + COLUMNS + ' FROM book_marks' + ORDER_LIST;

const SQL_FOR_CHAPTER: string = 'SELECT ' + COLUMNS + ' FROM book_marks WHERE bookUrl = ?' +
  ' AND (? IS NULL OR chapterIndex IS NULL OR chapterIndex = ?) ORDER BY createdAt';

const SQL_BY_BOOK: string = 'SELECT ' + COLUMNS + ' FROM book_marks WHERE bookName = ? AND bookAuthor = ?' +
  ' AND (? IS NULL OR chapterIndex IS NULL OR chapterIndex = ?) ORDER BY createdAt';

const SQL_FLOW_BY_BOOK: string = 'SELECT ' + COLUMNS + ' FROM book_marks WHERE bookName = ? AND bookAuthor = ?' +
  ' ORDER BY chapterIndex, createdAt';

const SQL_BY_ID: string = 'SELECT ' + COLUMNS + ' FROM book_marks WHERE id = ?';

const SQL_INSERT: string = 'INSERT OR REPLACE INTO book_marks(' + COLUMNS + ') VALUES(?,?,?,?,?,?,?,?,?,?,?,?)';

const SQL_SET_ENABLED: string = 'UPDATE book_marks SET enabled = ?, updatedAt = ? WHERE id = ?';

const SQL_DELETE: string = 'DELETE FROM book_marks WHERE id = ?';

/**
 * 划线笔记的 RDB 实现 —— 上游 data/dao/BookMarkingDao.kt 的 10 个方法，落在 book_marks 表。
 *
 * 与上游一致的三处语义，别改：
 *  1. 章节同步查询里 chapterIndex 传 null 表示不过滤（上游 (:chapterIndex is null or ...)）；
 *  2. 列表/流式按 书名、作者、章序、创建时间 排序，collate localized 照抄（SQLite 上是 no-op，
 *     上游也是靠 Room 原样下发）；
 *  3. 写入用 OnConflictStrategy.REPLACE → INSERT OR REPLACE（备份按 id 覆盖，重复导入幂等）。
 */
export class BookMarkingDaoImpl implements BookMarkingDao {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  async getAll(): Promise<BookMarking[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_ALL, []);
    return BookMarkingDaoImpl.readAll(rs);
  }

  async flowAll(): Promise<BookMarking[]> {
    return this.getAll();
  }

  async getForChapterSync(bookUrl: string, chapterIndex: number | null): Promise<BookMarking[]> {
    const rs: relationalStore.ResultSet =
      await this.store.querySql(SQL_FOR_CHAPTER, [bookUrl, chapterIndex, chapterIndex]);
    return BookMarkingDaoImpl.readAll(rs);
  }

  async getByBook(bookName: string, bookAuthor: string, chapterIndex: number | null): Promise<BookMarking[]> {
    const rs: relationalStore.ResultSet =
      await this.store.querySql(SQL_BY_BOOK, [bookName, bookAuthor, chapterIndex, chapterIndex]);
    return BookMarkingDaoImpl.readAll(rs);
  }

  async flowByBook(bookName: string, bookAuthor: string): Promise<BookMarking[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_BY_BOOK, [bookName, bookAuthor]);
    return BookMarkingDaoImpl.readAll(rs);
  }

  async getById(id: string): Promise<BookMarking | null> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_BY_ID, [id]);
    try {
      if (!rs.goToNextRow()) {
        return null;
      }
      return BookMarkingDaoImpl.read(rs);
    } finally {
      rs.close();
    }
  }

  async insert(marking: BookMarking): Promise<void> {
    await this.store.executeSql(SQL_INSERT, BookMarkingDaoImpl.values(marking));
  }

  async insertAll(markings: BookMarking[]): Promise<void> {
    for (const marking of markings) {
      await this.insert(marking);
    }
  }

  async upsert(marking: BookMarking): Promise<void> {
    await this.insert(marking);
  }

  async setEnabled(id: string, enabled: boolean, updatedAt: number): Promise<void> {
    await this.store.executeSql(SQL_SET_ENABLED, [enabled ? 1 : 0, updatedAt, id]);
  }

  async delete(id: string): Promise<void> {
    await this.store.executeSql(SQL_DELETE, [id]);
  }

  private static values(marking: BookMarking): relationalStore.ValueType[] {
    return [
      marking.id, marking.bookUrl, marking.bookName, marking.bookAuthor, marking.chapterIndex,
      marking.anchorJson, marking.styleJson, marking.note, marking.chapterName,
      marking.enabled ? 1 : 0, marking.createdAt, marking.updatedAt
    ];
  }

  private static readAll(rs: relationalStore.ResultSet): BookMarking[] {
    const list: BookMarking[] = [];
    try {
      while (rs.goToNextRow()) {
        list.push(BookMarkingDaoImpl.read(rs));
      }
    } finally {
      rs.close();
    }
    return list;
  }

  private static read(rs: relationalStore.ResultSet): BookMarking {
    const marking: BookMarking = new BookMarking();
    marking.id = rs.getString(rs.getColumnIndex('id'));
    marking.bookUrl = rs.getString(rs.getColumnIndex('bookUrl'));
    marking.bookName = rs.getString(rs.getColumnIndex('bookName'));
    marking.bookAuthor = rs.getString(rs.getColumnIndex('bookAuthor'));
    const ci: number = rs.getColumnIndex('chapterIndex');
    marking.chapterIndex = rs.isColumnNull(ci) ? null : rs.getLong(ci);
    marking.anchorJson = rs.getString(rs.getColumnIndex('anchorJson'));
    const sj: number = rs.getColumnIndex('styleJson');
    marking.styleJson = rs.isColumnNull(sj) ? null : rs.getString(sj);
    marking.note = rs.getString(rs.getColumnIndex('note'));
    marking.chapterName = rs.getString(rs.getColumnIndex('chapterName'));
    marking.enabled = rs.getLong(rs.getColumnIndex('enabled')) !== 0;
    marking.createdAt = rs.getLong(rs.getColumnIndex('createdAt'));
    marking.updatedAt = rs.getLong(rs.getColumnIndex('updatedAt'));
    return marking;
  }
}
