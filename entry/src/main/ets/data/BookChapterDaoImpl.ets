import { relationalStore } from '@kit.ArkData';
import { AppDatabase } from './AppDatabase';
import { BookChapter } from './entities/BookChapter';
import { BookChapterCacheInfo } from './model/BookChapterCacheInfo';
import { BookChapterDao } from './dao/BookChapterDao';
import { Logger } from '../utils/AppLog';

/**
 * 列与 data/entities/BookChapter.ets 逐项对应（camelCase → snake_case）。
 *
 * 两个例外（与上游 data/entities/BookChapter.kt 的列名不同，均为 SQL 关键字/兼容原因）：
 *   - `end` 是 SQLite 关键字 → chapter_end（`start` 对称改成 chapter_start）；
 *   - end_pos 是鸿蒙端 1.0 历史列，上游没有对应字段（见 data/entities/BookChapter.ets 文件头）。
 */
const COLUMNS: string = 'book_url, chapter_index, title, url, end_pos, is_volume, toc_level, '
  + 'base_url, is_vip, is_pay, resource_url, tag, word_count, chapter_start, chapter_end, '
  + 'start_fragment_id, end_fragment_id, variable, review_img';

const SQL_QUERY_ALL: string = 'SELECT ' + COLUMNS + ' FROM chapters WHERE book_url = ? ORDER BY chapter_index ASC';

const SQL_QUERY_BY_INDEX: string = 'SELECT ' + COLUMNS + ' FROM chapters WHERE book_url = ? AND chapter_index = ?';

const SQL_INSERT: string = 'INSERT INTO chapters(' + COLUMNS + ') VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)';

const SQL_DELETE_BY_BOOK: string = 'DELETE FROM chapters WHERE book_url = ?';

/** 上游 getChapterCount：select count(url) from chapters where bookUrl = :bookUrl */
const SQL_COUNT_CHAPTERS: string = 'SELECT COUNT(url) FROM chapters WHERE book_url = ?';

/** 上游 getVolumeCount：select count(url) from chapters where bookUrl = :bookUrl and isVolume = 1 */
const SQL_COUNT_VOLUMES: string = 'SELECT COUNT(url) FROM chapters WHERE book_url = ? AND is_volume = 1';

/** 上游 getChapterCacheInfoList(bookUrl)：select url, title, isVolume, index ... order by index */
const SQL_QUERY_CACHE_INFO: string = 'SELECT url, title, is_volume, chapter_index FROM chapters '
  + 'WHERE book_url = ? ORDER BY chapter_index ASC';

/** 批量目录骨架投影（上游 getChapterCacheInfoList）：只读三列，占位符按书籍数量拼在括号里 */
const SQL_VOLUME_MARKS_HEAD: string = 'SELECT book_url, chapter_index, is_volume FROM chapters WHERE book_url IN (';

const SQL_VOLUME_MARKS_TAIL: string = ') ORDER BY book_url ASC, chapter_index ASC';

/** 上游 Room @Update：按主键（book_url + chapter_index）整行更新 */
const SQL_UPDATE_CHAPTER: string = 'UPDATE chapters SET title = ?, url = ?, end_pos = ?, is_volume = ?, toc_level = ?,'
  + ' base_url = ?, is_vip = ?, is_pay = ?, resource_url = ?, tag = ?, word_count = ?, chapter_start = ?,'
  + ' chapter_end = ?, start_fragment_id = ?, end_fragment_id = ?, variable = ?, review_img = ?'
  + ' WHERE book_url = ? AND chapter_index = ?';

/** 上游 updateOffsets：update chapters set start = start + :diff, end = end + :diff where bookUrl = :bookUrl and index > :index */
const SQL_UPDATE_OFFSETS: string = 'UPDATE chapters SET chapter_start = chapter_start + ?, chapter_end = chapter_end + ?'
  + ' WHERE book_url = ? AND chapter_index > ?';

/**
 * BookChapterDao 的 RDB 实现。整本目录覆盖写放在一个事务里。
 */
export class BookChapterDaoImpl implements BookChapterDao {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  /**
   * 整本目录覆盖写放在一个事务里。
   *
   * 用 AppDatabase.withTransaction 而不是本方法自己 beginTransaction：外层（导入/补目录）会把这
   * 一次覆盖写和「书的统计列更新」包成同一个事务，自开事务撞上外层会抛「已在事务中」。
   * withTransaction 在已有事务时直接复用，不自开自合并。
   */
  async insert(bookUrl: string, chapters: BookChapter[]): Promise<void> {
    try {
      await AppDatabase.withTransaction(async (): Promise<void> => {
        await this.store.executeSql(SQL_DELETE_BY_BOOK, [bookUrl]);
        for (const chapter of chapters) {
          await this.store.executeSql(SQL_INSERT, [
          bookUrl,
          chapter.index,
          chapter.title,
          chapter.url,
          chapter.endPos,
          BookChapterDaoImpl.toInt(chapter.isVolume),
          chapter.tocLevel,
          chapter.baseUrl,
          BookChapterDaoImpl.toInt(chapter.isVip),
          BookChapterDaoImpl.toInt(chapter.isPay),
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
      });
    } catch (err) {
      Logger.error('BookChapterDaoImpl.insert failed: ' + (err as Error).message);
      throw err as Error;
    }
  }

  async getChapterList(bookUrl: string): Promise<BookChapter[]> {
    try {
      const resultSet: relationalStore.ResultSet = await this.store.querySql(SQL_QUERY_ALL, [bookUrl]);
      try {
        const chapters: BookChapter[] = [];
        while (resultSet.goToNextRow()) {
          chapters.push(BookChapterDaoImpl.readChapter(resultSet));
        }
        return chapters;
      } finally {
        resultSet.close();
      }
    } catch (err) {
      Logger.error('BookChapterDaoImpl.getChapterList failed: ' + (err as Error).message);
      throw err as Error;
    }
  }

  async getChapter(bookUrl: string, index: number): Promise<BookChapter | null> {
    try {
      const resultSet: relationalStore.ResultSet = await this.store.querySql(SQL_QUERY_BY_INDEX, [bookUrl, index]);
      try {
        if (resultSet.goToNextRow()) {
          return BookChapterDaoImpl.readChapter(resultSet);
        }
        return null;
      } finally {
        resultSet.close();
      }
    } catch (err) {
      Logger.error('BookChapterDaoImpl.getChapter failed: ' + (err as Error).message);
      throw err as Error;
    }
  }

  async delByBook(bookUrl: string): Promise<void> {
    try {
      await this.store.executeSql(SQL_DELETE_BY_BOOK, [bookUrl]);
    } catch (err) {
      Logger.error('BookChapterDaoImpl.delByBook failed: ' + (err as Error).message);
      throw err as Error;
    }
  }

  /**
   * 上游 BookChapterDao.update(vararg bookChapter)：Room @Update 按主键整行更新。
   * 本端单条形态：参数是 BookChapter（含 bookUrl / index）。
   */
  async update(chapter: BookChapter): Promise<void> {
    try {
      await this.store.executeSql(SQL_UPDATE_CHAPTER, [
        chapter.title,
        chapter.url,
        chapter.endPos,
        BookChapterDaoImpl.toInt(chapter.isVolume),
        chapter.tocLevel,
        chapter.baseUrl,
        BookChapterDaoImpl.toInt(chapter.isVip),
        BookChapterDaoImpl.toInt(chapter.isPay),
        chapter.resourceUrl,
        chapter.tag,
        chapter.wordCount,
        chapter.start,
        chapter.end,
        chapter.startFragmentId,
        chapter.endFragmentId,
        chapter.variable,
        chapter.reviewImg,
        chapter.bookUrl,
        chapter.index,
      ]);
    } catch (err) {
      Logger.error('BookChapterDaoImpl.update failed: ' + (err as Error).message);
      throw err as Error;
    }
  }

  /** 上游 BookChapterDao.updateOffsets(bookUrl, index, diff)：index 之后的章节 start/end 同加 diff */
  async updateOffsets(bookUrl: string, index: number, diff: number): Promise<void> {
    try {
      await this.store.executeSql(SQL_UPDATE_OFFSETS, [diff, diff, bookUrl, index]);
    } catch (err) {
      Logger.error('BookChapterDaoImpl.updateOffsets failed: ' + (err as Error).message);
      throw err as Error;
    }
  }

  /**
   * 一次查完整个书架的卷标记：书架类页面每次渲染都要算可读章数与可读序号，
   * 逐本 queryAll 会把每本书的标题全部读进来，这里只要 is_volume 一列。
   */

  async getChapterCacheInfoList(bookUrls: string[]): Promise<Map<string, BookChapter[]>> {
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
          const bookUrl: string = BookChapterDaoImpl.getString(resultSet, 'book_url');
          const chapter: BookChapter = new BookChapter();
          chapter.bookUrl = bookUrl;
          chapter.index = BookChapterDaoImpl.getLong(resultSet, 'chapter_index');
          chapter.isVolume = BookChapterDaoImpl.getBoolean(resultSet, 'is_volume');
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
      Logger.error('BookChapterDaoImpl.getChapterCacheInfoList failed: ' + (err as Error).message);
      throw err as Error;
    }
  }

  /** 上游 suspend getChapterCount(bookUrl)：COUNT(url) */
  async getChapterCount(bookUrl: string): Promise<number> {
    return await this.countBySql(SQL_COUNT_CHAPTERS, [bookUrl]);
  }

  /** 上游 getVolumeCount(bookUrl)：COUNT(url) and isVolume = 1 */
  async getVolumeCount(bookUrl: string): Promise<number> {
    return await this.countBySql(SQL_COUNT_VOLUMES, [bookUrl]);
  }

  /** 上游 getChapterCacheInfoList(bookUrl)：四列投影，按 chapter_index 升序 */
  async getChapterCacheInfoListForBook(bookUrl: string): Promise<BookChapterCacheInfo[]> {
    try {
      const resultSet: relationalStore.ResultSet = await this.store.querySql(SQL_QUERY_CACHE_INFO, [bookUrl]);
      try {
        const list: BookChapterCacheInfo[] = [];
        while (resultSet.goToNextRow()) {
          const info: BookChapterCacheInfo = new BookChapterCacheInfo();
          info.url = BookChapterDaoImpl.getString(resultSet, 'url');
          info.title = BookChapterDaoImpl.getString(resultSet, 'title');
          info.isVolume = BookChapterDaoImpl.getBoolean(resultSet, 'is_volume');
          info.index = BookChapterDaoImpl.getLong(resultSet, 'chapter_index');
          list.push(info);
        }
        return list;
      } finally {
        resultSet.close();
      }
    } catch (err) {
      Logger.error('BookChapterDaoImpl.getChapterCacheInfoListForBook failed: ' + (err as Error).message);
      throw err as Error;
    }
  }

  /** COUNT 查询：无行或异常时返回 0（上游 Room 的 count 同理不会返回 null） */
  private async countBySql(sql: string, args: relationalStore.ValueType[]): Promise<number> {
    try {
      const resultSet: relationalStore.ResultSet = await this.store.querySql(sql, args);
      try {
        if (resultSet.goToFirstRow()) {
          return resultSet.getLong(0);
        }
        return 0;
      } finally {
        resultSet.close();
      }
    } catch (err) {
      Logger.error('BookChapterDaoImpl.countBySql failed: ' + (err as Error).message);
      throw err as Error;
    }
  }

  private static readChapter(resultSet: relationalStore.ResultSet): BookChapter {
    const chapter: BookChapter = new BookChapter();
    chapter.bookUrl = BookChapterDaoImpl.getString(resultSet, 'book_url');
    chapter.index = BookChapterDaoImpl.getLong(resultSet, 'chapter_index');
    chapter.title = BookChapterDaoImpl.getString(resultSet, 'title');
    chapter.url = BookChapterDaoImpl.getString(resultSet, 'url');
    chapter.endPos = BookChapterDaoImpl.getLong(resultSet, 'end_pos');
    chapter.isVolume = BookChapterDaoImpl.getBoolean(resultSet, 'is_volume');
    chapter.tocLevel = BookChapterDaoImpl.getLong(resultSet, 'toc_level');
    chapter.baseUrl = BookChapterDaoImpl.getString(resultSet, 'base_url');
    chapter.isVip = BookChapterDaoImpl.getBoolean(resultSet, 'is_vip');
    chapter.isPay = BookChapterDaoImpl.getBoolean(resultSet, 'is_pay');
    chapter.resourceUrl = BookChapterDaoImpl.getStringOrNull(resultSet, 'resource_url');
    chapter.tag = BookChapterDaoImpl.getStringOrNull(resultSet, 'tag');
    chapter.wordCount = BookChapterDaoImpl.getStringOrNull(resultSet, 'word_count');
    chapter.start = BookChapterDaoImpl.getLongOrNull(resultSet, 'chapter_start');
    chapter.end = BookChapterDaoImpl.getLongOrNull(resultSet, 'chapter_end');
    chapter.startFragmentId = BookChapterDaoImpl.getStringOrNull(resultSet, 'start_fragment_id');
    chapter.endFragmentId = BookChapterDaoImpl.getStringOrNull(resultSet, 'end_fragment_id');
    chapter.variable = BookChapterDaoImpl.getStringOrNull(resultSet, 'variable');
    chapter.reviewImg = BookChapterDaoImpl.getStringOrNull(resultSet, 'review_img');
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
    return BookChapterDaoImpl.getLong(resultSet, column) !== 0;
  }
}
