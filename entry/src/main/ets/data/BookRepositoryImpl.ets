import { relationalStore } from '@kit.ArkData';
import { Book } from '../model/Book';
import { BookRepository } from './BookRepository';
import { Logger } from '../common/Logger';

/** books 表全部业务列，读取时按列名取值 */
const COLUMNS: string = 'id, name, author, book_url, origin_type, cover_path, latest_chapter_title, ' +
  'total_chapter_num, dur_chapter_index, dur_chapter_pos, dur_chapter_time, add_time, group_id, order_num, read_time';

const SQL_QUERY_ALL: string = 'SELECT ' + COLUMNS + ' FROM books ORDER BY order_num ASC, add_time DESC';

const SQL_QUERY_BY_URL: string = 'SELECT ' + COLUMNS + ' FROM books WHERE book_url = ?';

const SQL_QUERY_ID_BY_URL: string = 'SELECT id FROM books WHERE book_url = ?';

/** book_url 唯一，重复导入时覆盖旧记录，与 Android 侧 OnConflictStrategy.REPLACE 一致 */
const SQL_INSERT: string = 'INSERT OR REPLACE INTO books(name, author, book_url, origin_type, cover_path, ' +
  'latest_chapter_title, total_chapter_num, dur_chapter_index, dur_chapter_pos, dur_chapter_time, add_time, ' +
  'group_id, order_num, read_time) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)';

const SQL_UPDATE: string = 'UPDATE books SET name = ?, author = ?, origin_type = ?, cover_path = ?, ' +
  'latest_chapter_title = ?, total_chapter_num = ?, dur_chapter_index = ?, dur_chapter_pos = ?, ' +
  'dur_chapter_time = ?, add_time = ?, group_id = ?, order_num = ?, read_time = ? WHERE book_url = ?';

const SQL_UPDATE_PROGRESS: string = 'UPDATE books SET dur_chapter_index = ?, dur_chapter_pos = ?, ' +
  'dur_chapter_time = ? WHERE book_url = ?';

const SQL_DELETE_BOOK: string = 'DELETE FROM books WHERE book_url = ?';

const SQL_DELETE_CHAPTERS: string = 'DELETE FROM chapters WHERE book_url = ?';

/**
 * BookRepository 的 RDB 实现。所有语句走 executeSql / querySql 的 Promise 版。
 */
export class BookRepositoryImpl implements BookRepository {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  async insert(book: Book): Promise<number> {
    try {
      await this.store.executeSql(SQL_INSERT, [
        book.name,
        book.author,
        book.bookUrl,
        book.originType,
        book.coverPath,
        book.latestChapterTitle,
        book.totalChapterNum,
        book.durChapterIndex,
        book.durChapterPos,
        book.durChapterTime,
        book.addTime,
        book.groupId,
        book.orderNum,
        book.readTime
      ]);
      return await this.queryIdByUrl(book.bookUrl);
    } catch (err) {
      Logger.error('BookRepositoryImpl.insert failed: ' + (err as Error).message);
      throw err as Error;
    }
  }

  async update(book: Book): Promise<void> {
    try {
      await this.store.executeSql(SQL_UPDATE, [
        book.name,
        book.author,
        book.originType,
        book.coverPath,
        book.latestChapterTitle,
        book.totalChapterNum,
        book.durChapterIndex,
        book.durChapterPos,
        book.durChapterTime,
        book.addTime,
        book.groupId,
        book.orderNum,
        book.readTime,
        book.bookUrl
      ]);
    } catch (err) {
      Logger.error('BookRepositoryImpl.update failed: ' + (err as Error).message);
      throw err as Error;
    }
  }

  /** 删书同时清掉章节，避免目录残留 */
  async delete(bookUrl: string): Promise<void> {
    let txId: number = 0;
    try {
      txId = await this.store.beginTrans();
      await this.store.executeSql(SQL_DELETE_CHAPTERS, [bookUrl]);
      await this.store.executeSql(SQL_DELETE_BOOK, [bookUrl]);
      await this.store.commit(txId);
    } catch (err) {
      await this.rollbackQuietly(txId);
      Logger.error('BookRepositoryImpl.delete failed: ' + (err as Error).message);
      throw err as Error;
    }
  }

  async queryAll(): Promise<Book[]> {
    try {
      const resultSet: relationalStore.ResultSet = await this.store.querySql(SQL_QUERY_ALL);
      try {
        const books: Book[] = [];
        while (resultSet.goToNextRow()) {
          books.push(BookRepositoryImpl.readBook(resultSet));
        }
        return books;
      } finally {
        resultSet.close();
      }
    } catch (err) {
      Logger.error('BookRepositoryImpl.queryAll failed: ' + (err as Error).message);
      throw err as Error;
    }
  }

  async queryByUrl(bookUrl: string): Promise<Book | null> {
    try {
      const resultSet: relationalStore.ResultSet = await this.store.querySql(SQL_QUERY_BY_URL, [bookUrl]);
      try {
        if (resultSet.goToNextRow()) {
          return BookRepositoryImpl.readBook(resultSet);
        }
        return null;
      } finally {
        resultSet.close();
      }
    } catch (err) {
      Logger.error('BookRepositoryImpl.queryByUrl failed: ' + (err as Error).message);
      throw err as Error;
    }
  }

  /** 累加阅读时长（毫秒） */
  async addReadTime(bookUrl: string, millis: number): Promise<void> {
    if (millis <= 0) {
      return;
    }
    try {
      await this.store.executeSql(
        'UPDATE books SET read_time = COALESCE(read_time, 0) + ? WHERE book_url = ?', [millis, bookUrl]);
    } catch (err) {
      Logger.error('addReadTime failed: ' + (err as Error).message);
    }
  }

  async updateProgress(bookUrl: string, chapterIndex: number, chapterPos: number): Promise<void> {
    try {
      await this.store.executeSql(SQL_UPDATE_PROGRESS, [chapterIndex, chapterPos, Date.now(), bookUrl]);
    } catch (err) {
      Logger.error('BookRepositoryImpl.updateProgress failed: ' + (err as Error).message);
      throw err as Error;
    }
  }

  private async queryIdByUrl(bookUrl: string): Promise<number> {
    const resultSet: relationalStore.ResultSet = await this.store.querySql(SQL_QUERY_ID_BY_URL, [bookUrl]);
    try {
      if (resultSet.goToNextRow()) {
        return resultSet.getLong(resultSet.getColumnIndex('id'));
      }
      return 0;
    } finally {
      resultSet.close();
    }
  }

  /** 事务回滚失败只记日志，不覆盖原始异常 */
  private async rollbackQuietly(txId: number): Promise<void> {
    if (txId === 0) {
      return;
    }
    try {
      await this.store.rollback(txId);
    } catch (rollbackErr) {
      Logger.error('BookRepositoryImpl rollback failed: ' + (rollbackErr as Error).message);
    }
  }

  private static readBook(resultSet: relationalStore.ResultSet): Book {
    const book: Book = new Book();
    book.id = resultSet.getLong(resultSet.getColumnIndex('id'));
    book.name = resultSet.getString(resultSet.getColumnIndex('name'));
    book.author = resultSet.getString(resultSet.getColumnIndex('author'));
    book.bookUrl = resultSet.getString(resultSet.getColumnIndex('book_url'));
    book.originType = resultSet.getLong(resultSet.getColumnIndex('origin_type'));
    book.coverPath = resultSet.getString(resultSet.getColumnIndex('cover_path'));
    book.latestChapterTitle = resultSet.getString(resultSet.getColumnIndex('latest_chapter_title'));
    book.totalChapterNum = resultSet.getLong(resultSet.getColumnIndex('total_chapter_num'));
    book.durChapterIndex = resultSet.getLong(resultSet.getColumnIndex('dur_chapter_index'));
    book.durChapterPos = resultSet.getDouble(resultSet.getColumnIndex('dur_chapter_pos'));
    book.durChapterTime = resultSet.getLong(resultSet.getColumnIndex('dur_chapter_time'));
    book.addTime = resultSet.getLong(resultSet.getColumnIndex('add_time'));
    book.groupId = resultSet.getLong(resultSet.getColumnIndex('group_id'));
    book.orderNum = resultSet.getLong(resultSet.getColumnIndex('order_num'));
    book.readTime = resultSet.getLong(resultSet.getColumnIndex('read_time'));
    return book;
  }
}
