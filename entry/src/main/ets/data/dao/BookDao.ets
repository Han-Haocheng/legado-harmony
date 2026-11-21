import { Book } from '../entities/Book';
import { BookShelfItem } from '../entities/BookShelfItem';
import { BookSource } from '../entities/BookSource';

/**
 * BookDao 存储契约 —— 上游 data/dao/BookDao.kt 的方法逐个对应（本次生成 80 个，未生成 10 个，见文件末尾）。
 *
 * 与上游的形态差异（沿用本端数据层约定）：Room 的同步 / Flow 返回统一成 Promise；
 * 上游查询里的 :param 命名参数在实现里是 ? 占位符，参数顺序即上游首次出现顺序。
 *
 * 关键：本 DAO 查询的历史表（books / book_sources）是 1.0 遗留的 snake_case 列名，
 * 上游 SQL 里的 camelCase 列名已由 harmony/scripts/data/rewrite-dao-sql.mjs 改写，
 * 改写结果见 data/BookDaoImpl.ets 的 SQL 常量。
 */
export interface BookDao {
  /** 上游 @Query：UPDATE books SET disableReadRecord = :disabled WHERE bookUrl = :bookUrl */
  setReadRecordDisabled(bookUrl: string, disabled: boolean): Promise<void>;

  /** 上游 @Query：select * from books where type & ${BookType.text} > 0 and type & ${BookType.local} = 0 and ($PUBLIC_GROUP_MASK & `group`) = 0 and $PUBLIC_BOOK_FILTER and (select show from book_groups where groupId = ${BookGroup.IdNetNone}) != 1 */
  flowRoot(): Promise<Book[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books where type & ${BookType.text} > 0 and type & ${BookType.local} = 0 and ($PUBLIC_GROUP_MASK & `group`) = 0 and $PUBLIC_BOOK_FILTER and (select show from book_groups where groupId = ${BookGroup.IdNetNone}) != 1 */
  flowBookShelfRoot(): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT * FROM books order by durChapterTime desc */
  flowAll(): Promise<Book[]>;

  /** 上游 @Query：SELECT * FROM books */
  getAll(): Promise<Book[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE $PUBLIC_BOOK_FILTER ORDER BY durChapterTime DESC */
  flowBookShelf(): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT * FROM books WHERE type & ${BookType.audio} > 0 */
  flowAudio(): Promise<Book[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE type & ${BookType.audio} > 0 AND $PUBLIC_BOOK_FILTER */
  flowBookShelfAudio(): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT * FROM books WHERE type & ${BookType.local} > 0 */
  flowLocal(): Promise<Book[]>;

  /** 上游 @Query：SELECT * FROM books WHERE type & ${BookType.local} > 0 */
  getLocal(): Promise<Book[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE type & ${BookType.local} > 0 AND $PUBLIC_BOOK_FILTER */
  flowBookShelfLocal(): Promise<BookShelfItem[]>;

  /** 上游 @Query：select * from books where type & ${BookType.audio} = 0 and type & ${BookType.video} = 0 and type & ${BookType.local} = 0 and ((SELECT sum(groupId) FROM book_groups where groupId > 0) & `group`) = 0 */
  flowNetNoGroup(): Promise<Book[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books where type & ${BookType.audio} = 0 and type & ${BookType.video} = 0 and type & ${BookType.local} = 0 and ($PUBLIC_GROUP_MASK & `group`) = 0 and $PUBLIC_BOOK_FILTER */
  flowBookShelfNetNoGroup(): Promise<BookShelfItem[]>;

  /** 上游 @Query：select * from books where type & ${BookType.local} > 0 and ((SELECT sum(groupId) FROM book_groups where groupId > 0) & `group`) = 0 */
  flowLocalNoGroup(): Promise<Book[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books where type & ${BookType.local} > 0 and ($PUBLIC_GROUP_MASK & `group`) = 0 and $PUBLIC_BOOK_FILTER */
  flowBookShelfLocalNoGroup(): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT * FROM books WHERE (`group` & :group) > 0 */
  flowByUserGroup(group: number): Promise<Book[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE (`group` & :group) > 0 AND ((SELECT isPrivate FROM book_groups WHERE groupId = :group) = 1 OR $PUBLIC_BOOK_FILTER) */
  flowBookShelfByUserGroup(group: number): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT * FROM books WHERE name like '%'||:key||'%' or author like '%'||:key||'%' or originName like '%'||:key||'%' */
  flowSearch(key: string): Promise<Book[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE (name like '%'||:key||'%' or author like '%'||:key||'%' or originName like '%'||:key||'%' or kind like '%'||:key||'%' or customTag like '%'||:key||'%') AND $PUBLIC_BOOK_FILTER */
  flowBookShelfSearch(key: string): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT * FROM books where type & ${BookType.updateError} > 0 order by durChapterTime desc */
  flowUpdateError(): Promise<Book[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books where type & ${BookType.updateError} > 0 and $PUBLIC_BOOK_FILTER order by durChapterTime desc */
  flowBookShelfUpdateError(): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT * FROM books WHERE durChapterIndex = 0 AND durChapterPos = 0 */
  flowUnread(): Promise<Book[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE durChapterIndex = 0 AND durChapterPos = 0 AND $PUBLIC_BOOK_FILTER */
  flowBookShelfUnread(): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT * FROM books WHERE totalChapterNum > 0 AND durChapterIndex >= totalChapterNum - 1 */
  flowReadFinished(): Promise<Book[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE totalChapterNum > 0 AND durChapterIndex >= totalChapterNum - 1 AND $PUBLIC_BOOK_FILTER */
  flowBookShelfReadFinished(): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT * FROM books WHERE totalChapterNum > 0 AND durChapterIndex >= totalChapterNum - 1 AND canUpdate = 1 */
  flowReadFinishedUpdate(): Promise<Book[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE totalChapterNum > 0 AND durChapterIndex >= totalChapterNum - 1 AND canUpdate = 1 AND $PUBLIC_BOOK_FILTER */
  flowBookShelfReadFinishedUpdate(): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT * FROM books WHERE totalChapterNum > 0 AND durChapterIndex >= totalChapterNum - 1 AND canUpdate = 0 */
  flowReadFinishedComplete(): Promise<Book[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE totalChapterNum > 0 AND durChapterIndex >= totalChapterNum - 1 AND canUpdate = 0 AND $PUBLIC_BOOK_FILTER */
  flowBookShelfReadFinishedComplete(): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT * FROM books WHERE totalChapterNum > 0 AND durChapterIndex > 0 AND durChapterIndex < totalChapterNum - 1 */
  flowReading(): Promise<Book[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE totalChapterNum > 0 AND durChapterIndex > 0 AND durChapterIndex < totalChapterNum - 1 AND $PUBLIC_BOOK_FILTER */
  flowBookShelfReading(): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT * FROM books WHERE type & ${BookType.image} > 0 */
  flowManga(): Promise<Book[]>;

  /** 上游 @Query：SELECT * FROM books WHERE type & ${BookType.video} > 0 */
  flowVideo(): Promise<Book[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE type & ${BookType.image} > 0 AND $PUBLIC_BOOK_FILTER */
  flowBookShelfManga(): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE type & ${BookType.video} > 0 AND $PUBLIC_BOOK_FILTER */
  flowBookShelfVideo(): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT * FROM books WHERE type & ${BookType.text} > 0 */
  flowText(): Promise<Book[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE type & ${BookType.text} > 0 AND $PUBLIC_BOOK_FILTER */
  flowBookShelfText(): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT * FROM books WHERE (`group` & :group) > 0 */
  getBooksByGroup(group: number): Promise<Book[]>;

  /** 上游 @Query：select * from books where originName = :fileName */
  getBookByFileName(fileName: string): Promise<Book | null>;

  /** 上游 @Query：SELECT * FROM books WHERE bookUrl = :bookUrl */
  getBook(bookUrl: string): Promise<Book | null>;

  /** 上游 @Query：SELECT COUNT(*) FROM books */
  flowBookCount(): Promise<number>;

  /** 上游 @Query：SELECT * FROM books WHERE bookUrl = :bookUrl */
  flowGetBook(bookUrl: string): Promise<Book | null>;

  /** 上游同名重载 getBook(name: string, author: string)，本端按参数名加后缀区分 */
  /** 上游 @Query：SELECT * FROM books WHERE name = :name and author = :author */
  getBookByName(name: string, author: string): Promise<Book | null>;

  /** 上游 @Query：select distinct bs.* from books, book_sources bs where origin == bookSourceUrl and origin not like '${BookType.localTag}%' and origin not like '${BookType.webDavTag}%' */
  getAllUseBookSource(): Promise<BookSource[]>;

  /** 上游 @Query：SELECT * FROM books WHERE name = :name and origin = :origin */
  getBookByOrigin(name: string, origin: string): Promise<Book | null>;

  /** 上游 @Query：SELECT * FROM books where type & :type > 0 and type & ${BookType.local} = 0 */
  getByTypeOnLine(type: number): Promise<Book[]>;

  /** 上游 @Query：select exists(select 1 from books where bookUrl = :bookUrl) */
  has(bookUrl: string): Promise<boolean>;

  /** 上游同名重载 has(name: string, author: string)，本端按参数名加后缀区分 */
  /** 上游 @Query：select exists(select 1 from books where name = :name and author = :author) */
  hasByName(name: string, author: string): Promise<boolean>;

  /** 上游 @Query：select exists(select 1 from books where type & ${BookType.local} > 0 and (originName = :fileName or (origin != '${BookType.localTag}' and origin like '%' || :fileName))) */
  hasFile(fileName: string): Promise<boolean>;

  /** 上游 @Insert */
  insert(book: Book[]): Promise<void>;

  /** 上游 @Update */
  update(book: Book[]): Promise<void>;

  /** 上游 @Delete */
  delete(book: Book[]): Promise<void>;

  /** 上游 @Query：DELETE FROM books */
  deleteAll(): Promise<void>;

  /** 上游 @Query：update books set durChapterPos = :pos where bookUrl = :bookUrl */
  upProgress(bookUrl: string, pos: number): Promise<void>;

  /** 上游 @Query：update books set lastCheckCount = 0, durChapterIndex = :durChapterIndex, durChapterPos = :durChapterPos, durChapterTime = :durChapterTime where bookUrl = :bookUrl */
  upReadProgress(bookUrl: string, durChapterIndex: number, durChapterPos: number, durChapterTime: number): Promise<void>;

  /** 上游 @Query：UPDATE books SET lastCheckCount = 0, durChapterIndex = :chapterIndex, durChapterPos = :chapterPosition, durChapterTitle = :chapterTitle, durChapterTime = :updatedAt WHERE bookUrl = :bookUrl */
  upReadAloudProgress(bookUrl: string, chapterIndex: number, chapterPosition: number, chapterTitle: string, updatedAt: number): Promise<void>;

  /** 上游 @Query：UPDATE books SET lastCheckCount = 0, durChapterIndex = :index, durChapterPos = :pos, durChapterTitle = :chapterTitle, durChapterTime = :time WHERE bookUrl = :bookUrl */
  upVideoPlayProgress(bookUrl: string, index: number, pos: number, chapterTitle: string, time: number): Promise<void>;

  /** 上游 @Query：UPDATE books SET syncTime = :syncTime WHERE bookUrl = :bookUrl AND syncTime < :syncTime */
  upSyncTime(bookUrl: string, syncTime: number): Promise<void>;

  /** 上游 @Query：update books set `group` = :newGroupId where `group` = :oldGroupId */
  upGroup(oldGroupId: number, newGroupId: number): Promise<void>;

  /** 上游 @Query：update books set `group` = `group` - :group where `group` & :group > 0 */
  removeGroup(group: number): Promise<void>;

  /** 上游 @Query：delete from books where type & ${BookType.notShelf} > 0 */
  deleteNotShelfBook(): Promise<void>;

  /** 上游 @Query：SELECT COUNT(*) FROM books WHERE $PUBLIC_BOOK_FILTER */
  flowAllBookShelfCount(): Promise<number>;

  /** 上游 @Query：SELECT COUNT(*) FROM books WHERE (`group` & :groupId) > 0 AND ((SELECT isPrivate FROM book_groups WHERE groupId = :groupId) = 1 OR $PUBLIC_BOOK_FILTER) */
  flowUserGroupBookCount(groupId: number): Promise<number>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE $PUBLIC_BOOK_FILTER ORDER BY durChapterTime DESC LIMIT 10 */
  flowBookShelfPreview(): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE type & ${BookType.text} > 0 AND type & ${BookType.local} = 0 AND ($PUBLIC_GROUP_MASK & `group`) = 0 AND $PUBLIC_BOOK_FILTER AND (SELECT show FROM book_groups WHERE groupId = ${BookGroup.IdNetNone}) != 1 ORDER BY durChapterTime DESC LIMIT 10 */
  flowBookShelfRootPreview(): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE type & ${BookType.local} > 0 AND $PUBLIC_BOOK_FILTER ORDER BY durChapterTime DESC LIMIT 10 */
  flowBookShelfLocalPreview(): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE type & ${BookType.audio} > 0 AND $PUBLIC_BOOK_FILTER ORDER BY durChapterTime DESC LIMIT 10 */
  flowBookShelfAudioPreview(): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE type & ${BookType.audio} = 0 AND type & ${BookType.video} = 0 AND type & ${BookType.local} = 0 AND ($PUBLIC_GROUP_MASK & `group`) = 0 AND $PUBLIC_BOOK_FILTER ORDER BY durChapterTime DESC LIMIT 10 */
  flowBookShelfNetNoGroupPreview(): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE type & ${BookType.local} > 0 AND ($PUBLIC_GROUP_MASK & `group`) = 0 AND $PUBLIC_BOOK_FILTER ORDER BY durChapterTime DESC LIMIT 10 */
  flowBookShelfLocalNoGroupPreview(): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE type & ${BookType.image} > 0 AND $PUBLIC_BOOK_FILTER ORDER BY durChapterTime DESC LIMIT 10 */
  flowBookShelfMangaPreview(): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE type & ${BookType.video} > 0 AND $PUBLIC_BOOK_FILTER ORDER BY durChapterTime DESC LIMIT 10 */
  flowBookShelfVideoPreview(): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE type & ${BookType.text} > 0 AND $PUBLIC_BOOK_FILTER ORDER BY durChapterTime DESC LIMIT 10 */
  flowBookShelfTextPreview(): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE type & ${BookType.updateError} > 0 AND $PUBLIC_BOOK_FILTER ORDER BY durChapterTime DESC LIMIT 10 */
  flowBookShelfUpdateErrorPreview(): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE durChapterIndex = 0 AND durChapterPos = 0 AND $PUBLIC_BOOK_FILTER ORDER BY durChapterTime DESC LIMIT 10 */
  flowBookShelfUnreadPreview(): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE totalChapterNum > 0 AND durChapterIndex > 0 AND durChapterIndex < totalChapterNum - 1 AND $PUBLIC_BOOK_FILTER ORDER BY durChapterTime DESC LIMIT 10 */
  flowBookShelfReadingPreview(): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE totalChapterNum > 0 AND durChapterIndex >= totalChapterNum - 1 AND $PUBLIC_BOOK_FILTER ORDER BY durChapterTime DESC LIMIT 10 */
  flowBookShelfReadFinishedPreview(): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE totalChapterNum > 0 AND durChapterIndex >= totalChapterNum - 1 AND canUpdate = 1 AND $PUBLIC_BOOK_FILTER ORDER BY durChapterTime DESC LIMIT 10 */
  flowBookShelfReadFinishedUpdatePreview(): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE totalChapterNum > 0 AND durChapterIndex >= totalChapterNum - 1 AND canUpdate = 0 AND $PUBLIC_BOOK_FILTER ORDER BY durChapterTime DESC LIMIT 10 */
  flowBookShelfReadFinishedCompletePreview(): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE (`group` & :groupId) > 0 AND ((SELECT isPrivate FROM book_groups WHERE groupId = :groupId) = 1 OR $PUBLIC_BOOK_FILTER) ORDER BY durChapterTime DESC LIMIT 10 */
  flowBookShelfPreviewByUserGroup(groupId: number): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT bookUrl FROM books WHERE isPrivate = 1 */
  flowPrivateBookUrls(): Promise<string[]>;
}

/**
 * 未生成的上游方法（本端暂缺，需按下面的原因单独落地）：
 *   - findByName（@Query → List<Book>）：查询参数 vararg String 需动态 IN
 *   - getBooksByUrls（@Query → List<Book>）：查询参数 Set<String> 需动态 IN
 *   - getCacheableBooks（@Query → List<CacheableBook>）：返回 CacheableBook 无对应实体/投影；查询参数 Set<String> 需动态 IN
 *   - getShelfBookSummaries（@Query → List<ShelfBookSummary>）：返回 ShelfBookSummary 无对应实体/投影
 *   - upWordCount（@Update → Unit）：Update 无实体参数
 *   - replace（@Transaction → Unit）：@Transaction 需手写
 *   - replaceAll（@Transaction → Unit）：@Transaction 需手写
 *   - flowSystemGroupCounts（@Query → Flow<List<GroupBookCount>>）：返回 GroupBookCount 无对应实体/投影
 *   - privateFacts（@Query → PrivateBookFacts）：返回 PrivateBookFacts 无对应实体/投影
 *   - setBooksPrivate（@Query → Unit）：查询参数 Set<String> 需动态 IN
 */
