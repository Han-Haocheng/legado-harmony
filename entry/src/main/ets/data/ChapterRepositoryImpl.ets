import { relationalStore } from '@kit.ArkData';
import { BookChapter } from '../model/BookChapter';
import { ChapterRepository } from './ChapterRepository';
import { Logger } from '../common/Logger';

/**
 * 列与 model/BookChapter.ets 逐项对应（camelCase → snake_case）。
 *
 * 两个例外（与上游 data/entities/BookChapter.kt 的列名不同，均为 SQL 关键字/兼容原因）：
 *   - `end` 是 SQLite 关键字 → chapter_end（`start` 对称改成 chapter_start）；
 *   - end_pos 是鸿蒙端 1.0 历史列，上游没有对应字段（见 model/BookChapter.ets 文件头）。
 */
const COLUMNS: string = 'book_url, chapter_index, title, url, end_pos, is_volume, toc_level, '
  + 'base_url, is_vip, is_pay, resource_url, tag, word_count, chapter_start, chapter_end, '
  + 'start_fragment_id, end_fragment_id, variable, review_img';

const SQL_QUERY_ALL: string = 'SELECT ' + COLUMNS + ' FROM chapters WHERE book_url = ? ORDER BY chapter_index ASC';

const SQL_QUERY_BY_INDEX: string = 'SELECT ' + COLUMNS + ' FROM chapters WHERE book_url = ? AND chapter_index = ?';

const SQL_INSERT: string = 'INSERT INTO chapters(' + COLUMNS + ') VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)';

const SQL_DELETE_BY_BOOK: string = 'DELETE FROM chapters WHERE book_url = ?';

/** 批量卷标记投影（见 queryVolumeMarks）：只读三列，占位符按书籍数量拼在括号里 */
const SQL_VOLUME_MARKS_HEAD: string = 'SELECT book_url, chapter_index, is_volume FROM chapters WHERE book_url IN (';

const SQL_VOLUME_MARKS_TAIL: string = ') ORDER BY book_url ASC, chapter_index ASC';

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
          chapter.endPos,
          ChapterRepositoryImpl.toInt(chapter.isVolume),
          chapter.tocLevel,
          chapter.baseUrl,
          ChapterRepositoryImpl.toInt(chapter.isVip),
          ChapterRepositoryImpl.toInt(chapter.isPay),
          chapter.resourceUrl,
          chapter.tag,
          chapter.wordCount,
          chapter.start,
          chapter.end,
          chapter.startFragmentId,
          chapter.endFragmentId,
          chapter.variable,
          chapter.reviewImg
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

  /**
   * 一次查完整个书架的卷标记：书架类页面每次渲染都要算可读章数与可读序号，
   * 逐本 queryAll 会把每本书的标题全部读进来，这里只要 is_volume 一列。
   */
  async queryVolumeMarks(bookUrls: string[]): Promise<Map<string, BookChapter[]>> {
    const marks: Map<string, BookChapter[]> = new Map<string, BookChapter[]>();
    if (bookUrls.length === 0) {
      return marks;
    }
    const placeholders: string[] = [];
    const args: relationalStore.ValueType[] = [];
    for (let i: number = 0; i < bookUrls.length; i++) {
      placeholders.push('?');
      args.push(bookUrls[i]);
    }
    const sql: string = SQL_VOLUME_MARKS_HEAD + placeholders.join(', ') + SQL_VOLUME_MARKS_TAIL;
    try {
      const resultSet: relationalStore.ResultSet = await this.store.querySql(sql, args);
      try {
        while (resultSet.goToNextRow()) {
          const bookUrl: string = ChapterRepositoryImpl.getString(resultSet, 'book_url');
          const chapter: BookChapter = new BookChapter();
          chapter.bookUrl = bookUrl;
          chapter.index = ChapterRepositoryImpl.getLong(resultSet, 'chapter_index');
          chapter.isVolume = ChapterRepositoryImpl.getBoolean(resultSet, 'is_volume');
          const existing: BookChapter[] | undefined = marks.get(bookUrl);
          const list: BookChapter[] = existing === undefined ? [] : existing;
          list.push(chapter);
          marks.set(bookUrl, list);
        }
      } finally {
        resultSet.close();
      }
      return marks;
    } catch (err) {
      Logger.error('ChapterRepositoryImpl.queryVolumeMarks failed: ' + (err as Error).message);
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
    chapter.bookUrl = ChapterRepositoryImpl.getString(resultSet, 'book_url');
    chapter.index = ChapterRepositoryImpl.getLong(resultSet, 'chapter_index');
    chapter.title = ChapterRepositoryImpl.getString(resultSet, 'title');
    chapter.url = ChapterRepositoryImpl.getString(resultSet, 'url');
    chapter.endPos = ChapterRepositoryImpl.getLong(resultSet, 'end_pos');
    chapter.isVolume = ChapterRepositoryImpl.getBoolean(resultSet, 'is_volume');
    chapter.tocLevel = ChapterRepositoryImpl.getLong(resultSet, 'toc_level');
    chapter.baseUrl = ChapterRepositoryImpl.getString(resultSet, 'base_url');
    chapter.isVip = ChapterRepositoryImpl.getBoolean(resultSet, 'is_vip');
    chapter.isPay = ChapterRepositoryImpl.getBoolean(resultSet, 'is_pay');
    chapter.resourceUrl = ChapterRepositoryImpl.getStringOrNull(resultSet, 'resource_url');
    chapter.tag = ChapterRepositoryImpl.getStringOrNull(resultSet, 'tag');
    chapter.wordCount = ChapterRepositoryImpl.getStringOrNull(resultSet, 'word_count');
    chapter.start = ChapterRepositoryImpl.getLongOrNull(resultSet, 'chapter_start');
    chapter.end = ChapterRepositoryImpl.getLongOrNull(resultSet, 'chapter_end');
    chapter.startFragmentId = ChapterRepositoryImpl.getStringOrNull(resultSet, 'start_fragment_id');
    chapter.endFragmentId = ChapterRepositoryImpl.getStringOrNull(resultSet, 'end_fragment_id');
    chapter.variable = ChapterRepositoryImpl.getStringOrNull(resultSet, 'variable');
    chapter.reviewImg = ChapterRepositoryImpl.getStringOrNull(resultSet, 'review_img');
    return chapter;
  }

  /** RDB 没有布尔类型，按 0/1 落库（与上游 Room 的 Boolean → INTEGER 一致） */
  private static toInt(value: boolean): number {
    return value ? 1 : 0;
  }

  /** 文本列：NULL 兜底成空串 */
  private static getString(resultSet: relationalStore.ResultSet, column: string): string {
    const index: number = resultSet.getColumnIndex(column);
    return resultSet.isColumnNull(index) ? '' : resultSet.getString(index);
  }

  /** 可空文本列：NULL 保持 null */
  private static getStringOrNull(resultSet: relationalStore.ResultSet, column: string): string | null {
    const index: number = resultSet.getColumnIndex(column);
    return resultSet.isColumnNull(index) ? null : resultSet.getString(index);
  }

  /** 整数列：NULL 兜底成 0 */
  private static getLong(resultSet: relationalStore.ResultSet, column: string): number {
    const index: number = resultSet.getColumnIndex(column);
    return resultSet.isColumnNull(index) ? 0 : resultSet.getLong(index);
  }

  /** 可空整数列（上游 start / end 是 Long?）：NULL 保持 null */
  private static getLongOrNull(resultSet: relationalStore.ResultSet, column: string): number | null {
    const index: number = resultSet.getColumnIndex(column);
    return resultSet.isColumnNull(index) ? null : resultSet.getLong(index);
  }

  private static getBoolean(resultSet: relationalStore.ResultSet, column: string): boolean {
    return ChapterRepositoryImpl.getLong(resultSet, column) !== 0;
  }
}
