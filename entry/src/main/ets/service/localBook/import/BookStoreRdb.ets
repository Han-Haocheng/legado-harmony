// 边界：BookStore → RDB（books / chapters 表）。
//
// 为什么是同步实现：翻译版 LocalBook 的导入规划是同步流程（上游 appDb.bookDao 是同步 API），
// 而鸿蒙的 BookRepositoryImpl 全返回 Promise。RdbStore 提供 executeSync / querySqlSync /
// beginTransaction / commit / rollBack（@since 9 / 12），正好满足「同步 + 真事务」，
// 所以这条边界直接读写同一张 books 表，列映射与 data/BookRepositoryImpl.ets 保持一致，
// 事务语义对齐 Room 的 runInTransaction：块内抛错 → 整块 rollBack（见 ImportChunks）。
//
// 只写翻译版 Book 覆盖的 12 个业务列：其余列（分组、阅读进度、缓存、自定义封面等）
// 归其它页面维护，update 不碰它们，这样「同名失效记录接回」才能保留分组/进度。

import { relationalStore } from '@kit.ArkData';
import { Book } from '../../../data/entities/Book';
import { BookType } from '../../../constant/BookType';
import type { BookStore } from '../../../model/localBook/LocalBook';

/** 翻译版 Book 覆盖的列；顺序与 readBook / updateArgs 严格一致（不含 book_url） */
const COLUMNS: string = 'book_url, origin, origin_name, name, author, kind, cover_url, intro, type, ' +
  'latest_chapter_time, order_num, word_count';

const SQL_GET_BOOK: string = 'SELECT ' + COLUMNS + ' FROM books WHERE book_url = ?';

const SQL_GET_BY_FILE_NAME: string = 'SELECT ' + COLUMNS + ' FROM books WHERE origin_name = ? LIMIT 1';

const SQL_HAS_BOOK: string = 'SELECT book_url FROM books WHERE book_url = ? LIMIT 1';

const SQL_MIN_ORDER: string = 'SELECT ifnull(min(order_num), 0) AS min_order FROM books';

/** add_time 由导入侧补（鸿蒙本地列，书架兜底排序用），update 不写 */
const SQL_INSERT: string = 'INSERT OR REPLACE INTO books(book_url, origin, origin_name, name, author, kind, ' +
  'cover_url, intro, type, latest_chapter_time, order_num, word_count, add_time) ' +
  'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)';

const SQL_UPDATE: string = 'UPDATE books SET origin = ?, origin_name = ?, name = ?, author = ?, kind = ?, ' +
  'cover_url = ?, intro = ?, type = ?, latest_chapter_time = ?, order_num = ?, word_count = ? WHERE book_url = ?';

/** 接回失效记录：改主键 + 本次导入推导出的字段，其余列原样保留 */
const SQL_REPLACE: string = 'UPDATE books SET book_url = ?, origin = ?, origin_name = ?, name = ?, author = ?, ' +
  'kind = ?, cover_url = ?, intro = ?, type = ?, latest_chapter_time = ?, order_num = ?, word_count = ? ' +
  'WHERE book_url = ?';

/** 上游 BookDao.hasFile：type & local > 0 and (originName = ? or (origin != loc_book and origin like %?)) */
const SQL_HAS_FILE: string = 'SELECT book_url FROM books WHERE (type & ' + BookType.local.toString() + ') > 0 ' +
  'AND (origin_name = ? OR (origin != \'' + BookType.localTag + '\' AND origin LIKE \'%\' || ?)) LIMIT 1';

/** 上游 BookChapterDao.delByBook */
/** 本端新增（#340）：媒体书单章目录。列清单与空值口径同 data/BookChapterDaoImpl.ets 的 SQL_INSERT（19 列） */
const SQL_INSERT_MEDIA_CHAPTER: string = 'INSERT OR REPLACE INTO chapters(book_url, chapter_index, title, url, ' +
  'end_pos, is_volume, toc_level, base_url, is_vip, is_pay, resource_url, tag, word_count, chapter_start, ' +
  'chapter_end, start_fragment_id, end_fragment_id, variable, review_img) ' +
  'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)';

const SQL_DELETE_CHAPTERS: string = 'DELETE FROM chapters WHERE book_url = ?';

function columnString(resultSet: relationalStore.ResultSet, column: string): string {
  const index: number = resultSet.getColumnIndex(column);
  return resultSet.isColumnNull(index) ? '' : resultSet.getString(index);
}

function columnStringOrNull(resultSet: relationalStore.ResultSet, column: string): string | null {
  const index: number = resultSet.getColumnIndex(column);
  return resultSet.isColumnNull(index) ? null : resultSet.getString(index);
}

function columnNumber(resultSet: relationalStore.ResultSet, column: string): number {
  const index: number = resultSet.getColumnIndex(column);
  return resultSet.isColumnNull(index) ? 0 : resultSet.getLong(index);
}

function readBook(resultSet: relationalStore.ResultSet): Book {
  const book: Book = new Book();
  book.bookUrl = columnString(resultSet, 'book_url');
  book.origin = columnString(resultSet, 'origin');
  book.originName = columnString(resultSet, 'origin_name');
  book.name = columnString(resultSet, 'name');
  book.author = columnString(resultSet, 'author');
  book.kind = columnStringOrNull(resultSet, 'kind');
  book.coverUrl = columnStringOrNull(resultSet, 'cover_url');
  book.intro = columnStringOrNull(resultSet, 'intro');
  book.type = columnNumber(resultSet, 'type');
  book.latestChapterTime = columnNumber(resultSet, 'latest_chapter_time');
  book.order = columnNumber(resultSet, 'order_num');
  book.wordCount = columnStringOrNull(resultSet, 'word_count');
  return book;
}

/** 写入列（不含 book_url），顺序与 SQL_UPDATE 的占位符一致 */
function updateArgs(book: Book): (string | number | null)[] {
  return [
    book.origin,
    book.originName,
    book.name,
    book.author,
    book.kind,
    book.coverUrl,
    book.intro,
    book.type,
    book.latestChapterTime,
    book.order,
    book.wordCount,
  ];
}

export class RdbBookStore implements BookStore {
  private store: relationalStore.RdbStore;
  private txDepth: number = 0;
  private written: string[] = [];
  private writtenIndex: Set<string> = new Set<string>();

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  /** 本次导入实际写过的 book_url（按写入顺序去重），供 ImportService 回读成鸿蒙 Book */
  writtenUrls(): string[] {
    return this.written.slice();
  }

  /** 上游 BookDao.minOrder：select min(order) from books，空表 Room 取 0 */
  get minOrder(): number {
    try {
      const resultSet: relationalStore.ResultSet = this.store.querySqlSync(SQL_MIN_ORDER);
      try {
        if (resultSet.goToNextRow()) {
          return resultSet.getLong(resultSet.getColumnIndex('min_order'));
        }
        return 0;
      } finally {
        resultSet.close();
      }
    } catch (err) {
      return 0;
    }
  }

  getBook(bookUrl: string): Book | null {
    return this.queryOne(SQL_GET_BOOK, [bookUrl]);
  }

  getBookByFileName(fileName: string): Book | null {
    return this.queryOne(SQL_GET_BY_FILE_NAME, [fileName]);
  }

  has(bookUrl: string): boolean {
    return this.exists(SQL_HAS_BOOK, [bookUrl]);
  }

  hasFile(fileName: string): boolean {
    return this.exists(SQL_HAS_FILE, [fileName, fileName]);
  }

  insert(book: Book): void {
    const args: (string | number | null)[] = [book.bookUrl];
    const rest: (string | number | null)[] = updateArgs(book);
    for (let i = 0; i < rest.length; i++) {
      args.push(rest[i]);
    }
    args.push(Date.now());
    this.store.executeSync(SQL_INSERT, args);
    this.markWritten(book.bookUrl);
  }

  update(book: Book): void {
    const args: (string | number | null)[] = updateArgs(book);
    args.push(book.bookUrl);
    this.store.executeSync(SQL_UPDATE, args);
    this.markWritten(book.bookUrl);
  }

  /**
   * 上游 BookDao.replace(oldBook, newBook) = delete + insert。
   * 鸿蒙这里改成「带着新主键更新同一行」：等价于 delete+insert，但能把翻译版拿不到的其他列
   * （分组、阅读进度、add_time 等）原样带过去；行不存在时退回插入。
   */
  replace(oldBook: Book, newBook: Book): void {
    if (!this.has(oldBook.bookUrl)) {
      this.insert(newBook);
      return;
    }
    const args: (string | number | null)[] = [newBook.bookUrl];
    const rest: (string | number | null)[] = updateArgs(newBook);
    for (let i = 0; i < rest.length; i++) {
      args.push(rest[i]);
    }
    args.push(oldBook.bookUrl);
    this.store.executeSync(SQL_REPLACE, args);
    this.markWritten(newBook.bookUrl);
  }

  delByBook(bookUrl: string): void {
    this.store.executeSync(SQL_DELETE_CHAPTERS, [bookUrl]);
  }

  /**
   * 本端新增（产品目标 #340 本地视频/音频导入）：媒体书的单章目录（index=0、url=书籍 url）。
   * 只被 LocalBook.importFile / rebindLocalBook 在块事务内调用，故与 books 行同事务；
   * chapters 主键是 (book_url, chapter_index)，重复导入用 INSERT OR REPLACE 收敛成一行。
   */
  insertMediaChapter(bookUrl: string, title: string): void {
    this.store.executeSync(SQL_INSERT_MEDIA_CHAPTER, [
      bookUrl, 0, title, bookUrl, 0, 0, 0, '', 0, 0,
      null, null, null, null, null, null, null, null, null,
    ]);
  }

  /**
   * 上游 appDb.runInTransaction：块内抛错整块回滚。
   * 导入路径里块事务只在外层开（ImportChunks 逐块调用），内层调用（接回失效记录的
   * del+replace+updateCacheFolder）直接并进外层事务，与 Room 的嵌套事务语义一致。
   */
  runInTransaction<T>(block: () => T): T {
    const outermost: boolean = this.txDepth === 0;
    if (outermost) {
      this.store.beginTransaction();
    }
    this.txDepth += 1;
    try {
      const result: T = block();
      this.txDepth -= 1;
      if (outermost) {
        this.store.commit();
      }
      return result;
    } catch (error) {
      this.txDepth -= 1;
      if (outermost) {
        try {
          this.store.rollBack();
        } catch (rollbackError) {
          // 回滚失败只记日志，不覆盖原始异常（与 BookRepositoryImpl.rollbackQuietly 一致）
        }
      }
      throw error as Error;
    }
  }

  private markWritten(bookUrl: string): void {
    if (!this.writtenIndex.has(bookUrl)) {
      this.writtenIndex.add(bookUrl);
      this.written.push(bookUrl);
    }
  }

  private queryOne(sql: string, args: (string | number | null)[]): Book | null {
    const resultSet: relationalStore.ResultSet = this.store.querySqlSync(sql, args);
    try {
      if (resultSet.goToNextRow()) {
        return readBook(resultSet);
      }
      return null;
    } finally {
      resultSet.close();
    }
  }

  private exists(sql: string, args: (string | number | null)[]): boolean {
    const resultSet: relationalStore.ResultSet = this.store.querySqlSync(sql, args);
    try {
      return resultSet.goToNextRow();
    } finally {
      resultSet.close();
    }
  }
}
