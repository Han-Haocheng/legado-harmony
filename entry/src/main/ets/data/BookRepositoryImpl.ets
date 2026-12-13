import { relationalStore } from '@kit.ArkData';
import { Book, ReadConfig } from './entities/Book';
import { BookChapter } from './entities/BookChapter';
import { BookType } from '../constant/BookType';
import { BookOrigin } from '../common/Constants';
import { AppModule } from '../di/AppModule';
import { BookRepository } from './repository/BookRepository';
import { Logger } from '../utils/AppLog';

/**
 * books 表写库列，除自增主键 id 外的全部列，顺序与建表语句一致。
 * 第一列必须是 book_url：insert 用它做唯一键，update 用它做 where 条件。
 */
const INSERT_COLUMNS: string[] = [
  'book_url', 'toc_url', 'origin', 'origin_name', 'name', 'author', 'kind', 'custom_tag',
  'cover_url', 'custom_cover_url', 'intro', 'custom_intro', 'remark', 'charset', 'type', 'group_id',
  'is_private', 'latest_chapter_title', 'latest_chapter_time', 'last_check_time', 'last_check_count',
  'total_chapter_num', 'dur_chapter_title', 'dur_chapter_index', 'dur_chapter_pos', 'dur_chapter_time',
  'word_count', 'can_update', 'disable_read_record', 'order_num', 'origin_order', 'variable',
  'read_config', 'sync_time', 'list_intro', 'add_time', 'read_time'
];

/** update 时不写 book_url（它在 where 里） */
const UPDATE_COLUMNS: string[] = INSERT_COLUMNS.slice(1);

/** 上游 BookChapterDao.getChapterCount（BookChapterDao.kt:39）：count(url) from chapters */
const SQL_COUNT_CHAPTERS: string = 'SELECT COUNT(url) FROM chapters WHERE book_url = ?';

/** 上游 BookChapterDao.getVolumeCount（BookChapterDao.kt:42）：count(url) and isVolume=1 */
const SQL_COUNT_VOLUMES: string = 'SELECT COUNT(url) FROM chapters WHERE book_url = ? AND is_volume = 1';

/** 上游 BookDao.minOrder（BookDao.kt:837）：select min(`order`)，空表 NULL → 0 */
const SQL_MIN_ORDER: string = 'select min(`order_num`) from books';

/** books 表全部读取列（含自增主键 id） */
const COLUMNS: string = 'id, ' + INSERT_COLUMNS.join(', ');

/** 生成 count 个逗号分隔的占位符 */
function placeholders(count: number): string {
  let text: string = '?';
  for (let i = 1; i < count; i++) {
    text = text + ', ?';
  }
  return text;
}

/** 生成 "col = ?, col = ?" 形式的赋值串 */
function assignments(columns: string[]): string {
  return columns.map((column: string) => column + ' = ?').join(', ');
}

const SQL_QUERY_ALL: string = 'SELECT ' + COLUMNS + ' FROM books ORDER BY order_num ASC, add_time DESC';

const SQL_QUERY_BY_URL: string = 'SELECT ' + COLUMNS + ' FROM books WHERE book_url = ?';

const SQL_QUERY_ID_BY_URL: string = 'SELECT id FROM books WHERE book_url = ?';

/** book_url 唯一，重复导入时覆盖旧记录，与 Android 侧 OnConflictStrategy.REPLACE 一致 */
const SQL_INSERT: string = 'INSERT OR REPLACE INTO books(' + INSERT_COLUMNS.join(', ') +
  ') VALUES (' + placeholders(INSERT_COLUMNS.length) + ')';

const SQL_UPDATE: string = 'UPDATE books SET ' + assignments(UPDATE_COLUMNS) + ' WHERE book_url = ?';

const SQL_UPDATE_PROGRESS: string = 'UPDATE books SET dur_chapter_index = ?, dur_chapter_pos = ?, ' +
  'dur_chapter_time = ? WHERE book_url = ?';

/** #253：进度列与上面同款，title 非空时追加写 dur_chapter_title（列序对齐建表语句） */
const SQL_UPDATE_PROGRESS_TITLE: string = 'UPDATE books SET dur_chapter_index = ?, dur_chapter_pos = ?, ' +
  'dur_chapter_title = ?, dur_chapter_time = ? WHERE book_url = ?';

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
      await this.store.executeSql(SQL_INSERT, BookRepositoryImpl.writeArgs(book));
      return await this.queryIdByUrl(book.bookUrl);
    } catch (err) {
      Logger.error('BookRepositoryImpl.insert failed: ' + (err as Error).message);
      throw err as Error;
    }
  }

  async update(book: Book): Promise<void> {
    try {
      const args: (string | number | null)[] = BookRepositoryImpl.writeArgs(book).slice(1);
      const where: (string | number | null)[] = [book.bookUrl];
      await this.store.executeSql(SQL_UPDATE, args.concat(where));
    } catch (err) {
      Logger.error('BookRepositoryImpl.update failed: ' + (err as Error).message);
      throw err as Error;
    }
  }

  /** 删书同时清掉章节，避免目录残留 */
  async delete(bookUrl: string): Promise<void> {
    let txId: number = 0;
    try {
      this.store.beginTransaction();
      txId = 1;
      await this.store.executeSql(SQL_DELETE_CHAPTERS, [bookUrl]);
      await this.store.executeSql(SQL_DELETE_BOOK, [bookUrl]);
      this.store.commit();
    } catch (err) {
      this.rollbackQuietly();
      Logger.error('BookRepositoryImpl.delete failed: ' + (err as Error).message);
      throw err as Error;
    }
  }

  async getAll(): Promise<Book[]> {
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
      Logger.error('BookRepositoryImpl.getAll failed: ' + (err as Error).message);
      throw err as Error;
    }
  }

  async getBook(bookUrl: string): Promise<Book | null> {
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
      Logger.error('BookRepositoryImpl.getBook failed: ' + (err as Error).message);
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

  async upReadProgress(bookUrl: string, chapterIndex: number, chapterPos: number, chapterTitle?: string): Promise<void> {
    try {
      if (chapterTitle !== undefined && chapterTitle !== null && chapterTitle.length > 0) {
        // #253：目录点章入口把章名同步进进度行（上游 BookDao.upReadProgress 不写 title，
        // 本端扩展在 repository 包装层，DAO 1:1 面不动；既有 3 参调用走原 SQL，title 列零触碰）
        await this.store.executeSql(SQL_UPDATE_PROGRESS_TITLE,
          [chapterIndex, chapterPos, chapterTitle, Date.now(), bookUrl]);
      } else {
        await this.store.executeSql(SQL_UPDATE_PROGRESS, [chapterIndex, chapterPos, Date.now(), bookUrl]);
      }
    } catch (err) {
      Logger.error('BookRepositoryImpl.upReadProgress failed: ' + (err as Error).message);
      throw err as Error;
    }
  }

  /** 上游 update(vararg)：逐行整字段 UPDATE（行数可断言：返回后 books 表该批 bookUrl 的行都在且字段已写） */
  async updateAll(books: Book[]): Promise<void> {
    for (const book of books) {
      await this.update(book);
    }
  }

  /** 上游 getChapterCount（BookRepository.kt:149）：COUNT(url)，章节数查询 */
  async getChapterCount(bookUrl: string): Promise<number> {
    const resultSet: relationalStore.ResultSet = await this.store.querySql(SQL_COUNT_CHAPTERS, [bookUrl]);
    try {
      if (resultSet.goToNextRow()) {
        return resultSet.getLong(0);
      }
      return 0;
    } finally {
      resultSet.close();
    }
  }

  /** 上游 getVolumeCount（BookRepository.kt:155）：COUNT(url) AND is_volume=1，卷标题数查询 */
  async getVolumeCount(bookUrl: string): Promise<number> {
    const resultSet: relationalStore.ResultSet = await this.store.querySql(SQL_COUNT_VOLUMES, [bookUrl]);
    try {
      if (resultSet.goToNextRow()) {
        return resultSet.getLong(0);
      }
      return 0;
    } finally {
      resultSet.close();
    }
  }

  /** 上游 getMinOrder（BookRepository.kt:200）：select min(order)，空表返回 0（与 Room NULL→0 口径一致） */
  async getMinOrder(): Promise<number> {
    const resultSet: relationalStore.ResultSet = await this.store.querySql(SQL_MIN_ORDER, []);
    try {
      if (resultSet.goToNextRow()) {
        return resultSet.getLong(0);
      }
      return 0;
    } finally {
      resultSet.close();
    }
  }

  /** 上游 insertChapters(vararg)：转发 BookChapterDao.insert 的整本覆盖写（bookUrl 维度 REPLACE） */
  async insertChapters(bookUrl: string, chapters: BookChapter[]): Promise<void> {
    await AppModule.chapters.insert(bookUrl, chapters);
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
  private rollbackQuietly(): void {
    try {
      this.store.rollBack();
    } catch (rollbackErr) {
      Logger.error('BookRepositoryImpl rollback failed: ' + (rollbackErr as Error).message);
    }
  }

  /**
   * 绑定值，顺序与 INSERT_COLUMNS 严格一致（第一项是 book_url）。
   * 布尔列按 SQLite 习惯存 0/1；可空文本列存 NULL；read_config 存 JSON。
   */
  private static writeArgs(book: Book): (string | number | null)[] {
    const readConfig: string | null = book.readConfig === null ? null : ReadConfig.toJson(book.readConfig);
    // 1.0 调用方（ImportService）只设置兼容字段 originType，这里补齐上游 origin / type 位：
    // 本地书 = origin 'loc_book' + type text|local，保证入库行的 type 与上游迁移脚本
    // （update books set type = type | local where origin like 'loc_book%'）一致
    const legacyLocal: boolean = book.originType === BookOrigin.LOCAL_TXT ||
      book.originType === BookOrigin.LOCAL_EPUB || book.origin === BookType.localTag;
    const origin: string = legacyLocal ? BookType.localTag : book.origin;
    const type: number = legacyLocal ? (book.type | BookType.local | BookType.text) : book.type;
    // 1.0 调用方可能只写兼容字段 coverPath，coverUrl 为空时回填到上游列
    let coverUrl: string | null = book.coverUrl;
    if ((coverUrl === null || coverUrl.length === 0) && book.coverPath.length > 0) {
      coverUrl = book.coverPath;
    }
    const args: (string | number | null)[] = [
      book.bookUrl,
      book.tocUrl,
      origin,
      book.originName,
      book.name,
      book.author,
      book.kind,
      book.customTag,
      coverUrl,
      book.customCoverUrl,
      book.intro,
      book.customIntro,
      book.remark,
      book.charset,
      type,
      book.group,
      book.isPrivate ? 1 : 0,
      book.latestChapterTitle,
      book.latestChapterTime,
      book.lastCheckTime,
      book.lastCheckCount,
      book.totalChapterNum,
      book.durChapterTitle,
      book.durChapterIndex,
      book.durChapterPos,
      book.durChapterTime,
      book.wordCount,
      book.canUpdate ? 1 : 0,
      book.disableReadRecord ? 1 : 0,
      book.order,
      book.originOrder,
      book.variable,
      readConfig,
      book.syncTime,
      book.listIntro,
      book.addTime,
      book.readTime
    ];
    return args;
  }

  private static readBook(resultSet: relationalStore.ResultSet): Book {
    const book: Book = new Book();
    book.id = BookRepositoryImpl.getLong(resultSet, 'id');
    book.bookUrl = BookRepositoryImpl.getString(resultSet, 'book_url');
    book.tocUrl = BookRepositoryImpl.getString(resultSet, 'toc_url');
    book.origin = BookRepositoryImpl.getString(resultSet, 'origin');
    book.originName = BookRepositoryImpl.getString(resultSet, 'origin_name');
    book.name = BookRepositoryImpl.getString(resultSet, 'name');
    book.author = BookRepositoryImpl.getString(resultSet, 'author');
    book.kind = BookRepositoryImpl.getStringOrNull(resultSet, 'kind');
    book.customTag = BookRepositoryImpl.getStringOrNull(resultSet, 'custom_tag');
    book.coverUrl = BookRepositoryImpl.getStringOrNull(resultSet, 'cover_url');
    book.customCoverUrl = BookRepositoryImpl.getStringOrNull(resultSet, 'custom_cover_url');
    // 兼容字段回填：view 在 @Prop 组件里直接读 coverPath
    book.coverPath = Book.displayCover(book);
    book.intro = BookRepositoryImpl.getStringOrNull(resultSet, 'intro');
    book.customIntro = BookRepositoryImpl.getStringOrNull(resultSet, 'custom_intro');
    book.remark = BookRepositoryImpl.getStringOrNull(resultSet, 'remark');
    book.charset = BookRepositoryImpl.getStringOrNull(resultSet, 'charset');
    book.type = BookRepositoryImpl.getLong(resultSet, 'type');
    book.group = BookRepositoryImpl.getLong(resultSet, 'group_id');
    book.isPrivate = BookRepositoryImpl.getBoolean(resultSet, 'is_private');
    book.latestChapterTitle = BookRepositoryImpl.getStringOrNull(resultSet, 'latest_chapter_title');
    book.latestChapterTime = BookRepositoryImpl.getLong(resultSet, 'latest_chapter_time');
    book.lastCheckTime = BookRepositoryImpl.getLong(resultSet, 'last_check_time');
    book.lastCheckCount = BookRepositoryImpl.getLong(resultSet, 'last_check_count');
    book.totalChapterNum = BookRepositoryImpl.getLong(resultSet, 'total_chapter_num');
    book.durChapterTitle = BookRepositoryImpl.getStringOrNull(resultSet, 'dur_chapter_title');
    book.durChapterIndex = BookRepositoryImpl.getLong(resultSet, 'dur_chapter_index');
    // dur_chapter_pos 沿用 1.0 的 REAL 列：上游是 Int 字符索引，鸿蒙端阅读器目前写的是章内比例，
    // 用 getDouble 读取以免既有进度被截断（阅读器对齐上游后改回 getLong）
    book.durChapterPos = BookRepositoryImpl.getDouble(resultSet, 'dur_chapter_pos');
    book.durChapterTime = BookRepositoryImpl.getLong(resultSet, 'dur_chapter_time');
    book.wordCount = BookRepositoryImpl.getStringOrNull(resultSet, 'word_count');
    book.canUpdate = BookRepositoryImpl.getBoolean(resultSet, 'can_update');
    book.disableReadRecord = BookRepositoryImpl.getBoolean(resultSet, 'disable_read_record');
    book.order = BookRepositoryImpl.getLong(resultSet, 'order_num');
    book.originOrder = BookRepositoryImpl.getLong(resultSet, 'origin_order');
    book.variable = BookRepositoryImpl.getStringOrNull(resultSet, 'variable');
    book.readConfig = ReadConfig.fromJson(BookRepositoryImpl.getStringOrNull(resultSet, 'read_config'));
    book.syncTime = BookRepositoryImpl.getLong(resultSet, 'sync_time');
    book.listIntro = BookRepositoryImpl.getStringOrNull(resultSet, 'list_intro');
    book.addTime = BookRepositoryImpl.getLong(resultSet, 'add_time');
    book.readTime = BookRepositoryImpl.getLong(resultSet, 'read_time');
    // 兼容字段回填：AppModule.parserOf 在 @Prop 拿到的 Book 上读 originType 选解析器
    book.originType = Book.localFormat(book);
    return book;
  }

  /** 非空文本列：NULL 兜底成空串 */
  private static getString(resultSet: relationalStore.ResultSet, column: string): string {
    const index: number = resultSet.getColumnIndex(column);
    return resultSet.isColumnNull(index) ? '' : resultSet.getString(index);
  }

  /** 可空文本列：NULL 保持 null，空串保留 */
  private static getStringOrNull(resultSet: relationalStore.ResultSet, column: string): string | null {
    const index: number = resultSet.getColumnIndex(column);
    return resultSet.isColumnNull(index) ? null : resultSet.getString(index);
  }

  /** 整数列：NULL 兜底成 0 */
  private static getLong(resultSet: relationalStore.ResultSet, column: string): number {
    const index: number = resultSet.getColumnIndex(column);
    return resultSet.isColumnNull(index) ? 0 : resultSet.getLong(index);
  }

  private static getDouble(resultSet: relationalStore.ResultSet, column: string): number {
    const index: number = resultSet.getColumnIndex(column);
    return resultSet.isColumnNull(index) ? 0 : resultSet.getDouble(index);
  }

  private static getBoolean(resultSet: relationalStore.ResultSet, column: string): boolean {
    return BookRepositoryImpl.getLong(resultSet, column) !== 0;
  }
}
