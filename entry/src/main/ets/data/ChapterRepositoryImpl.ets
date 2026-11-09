import { relationalStore } from '@kit.ArkData';
import { BookChapter } from '../model/BookChapter';
import { ChapterRepository } from './ChapterRepository';
import { Logger } from '../common/Logger';

const COLUMNS: string = 'book_url, chapter_index, title, url, end_pos';

const SQL_QUERY_ALL: string = 'SELECT ' + COLUMNS + ' FROM chapters WHERE book_url = ? ORDER BY chapter_index ASC';

const SQL_QUERY_BY_INDEX: string = 'SELECT ' + COLUMNS + ' FROM chapters WHERE book_url = ? AND chapter_index = ?';

const SQL_INSERT: string = 'INSERT INTO chapters(book_url, chapter_index, title, url, end_pos) VALUES (?, ?, ?, ?, ?)';

const SQL_DELETE_BY_BOOK: string = 'DELETE FROM chapters WHERE book_url = ?';

/**
 * ChapterRepository 的 RDB 实现。整本目录覆盖写放在一个事务里。
 */
export class ChapterRepositoryImpl implements ChapterRepository {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  async replaceAll(bookUrl: string, chapters: BookChapter[]): Promise<void> {
    let txId: number = 0;
    try {
      txId = await this.store.beginTrans();
      await this.store.executeSql(SQL_DELETE_BY_BOOK, [bookUrl]);
      for (const chapter of chapters) {
        await this.store.executeSql(SQL_INSERT, [
          bookUrl,
          chapter.index,
          chapter.title,
          chapter.url,
          chapter.endPos
        ]);
      }
      await this.store.commit(txId);
    } catch (err) {
      await this.rollbackQuietly(txId);
      Logger.error('ChapterRepositoryImpl.replaceAll failed: ' + (err as Error).message);
      throw err as Error;
    }
  }

  async queryAll(bookUrl: string): Promise<BookChapter[]> {
    try {
      const resultSet: relationalStore.ResultSet = await this.store.querySql(SQL_QUERY_ALL, [bookUrl]);
      try {
        const chapters: BookChapter[] = [];
        while (resultSet.goToNextRow()) {
          chapters.push(ChapterRepositoryImpl.readChapter(resultSet));
        }
        return chapters;
      } finally {
        resultSet.close();
      }
    } catch (err) {
      Logger.error('ChapterRepositoryImpl.queryAll failed: ' + (err as Error).message);
      throw err as Error;
    }
  }

  async queryByIndex(bookUrl: string, index: number): Promise<BookChapter | null> {
    try {
      const resultSet: relationalStore.ResultSet = await this.store.querySql(SQL_QUERY_BY_INDEX, [bookUrl, index]);
      try {
        if (resultSet.goToNextRow()) {
          return ChapterRepositoryImpl.readChapter(resultSet);
        }
        return null;
      } finally {
        resultSet.close();
      }
    } catch (err) {
      Logger.error('ChapterRepositoryImpl.queryByIndex failed: ' + (err as Error).message);
      throw err as Error;
    }
  }

  async deleteByBook(bookUrl: string): Promise<void> {
    try {
      await this.store.executeSql(SQL_DELETE_BY_BOOK, [bookUrl]);
    } catch (err) {
      Logger.error('ChapterRepositoryImpl.deleteByBook failed: ' + (err as Error).message);
      throw err as Error;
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
      Logger.error('ChapterRepositoryImpl rollback failed: ' + (rollbackErr as Error).message);
    }
  }

  private static readChapter(resultSet: relationalStore.ResultSet): BookChapter {
    const chapter: BookChapter = new BookChapter();
    chapter.bookUrl = resultSet.getString(resultSet.getColumnIndex('book_url'));
    chapter.index = resultSet.getLong(resultSet.getColumnIndex('chapter_index'));
    chapter.title = resultSet.getString(resultSet.getColumnIndex('title'));
    chapter.url = resultSet.getString(resultSet.getColumnIndex('url'));
    chapter.endPos = resultSet.getLong(resultSet.getColumnIndex('end_pos'));
    return chapter;
  }
}
