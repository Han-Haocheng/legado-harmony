import { Book } from '../entities/Book';
import { BookShelfItem } from '../entities/BookShelfItem';
import { BookSource } from '../entities/BookSource';
import { CacheableBook } from '../entities/CacheableBook';
import { GroupBookCount } from '../entities/GroupBookCount';
import { PrivateBookFacts } from '../entities/PrivateBookFacts';
import { ShelfBookSummary } from '../entities/ShelfBookSummary';

/**
 * BookDao 存储契约 —— 上游 data/dao/BookDao.kt 的方法逐个对应（本次生成 97 个，未生成 2 个，见文件末尾）。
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

  /** 上游 @Query：select * from books where type & ${BookType.text} > 0 and type & ${BookType.local} = 0 and ($PUBLIC_GROUP_MASK & `group`) = 0 and $PUBLIC_BOOK_FILTER and (select show from book_groups where groupId = ${BookGroup.IdNetNone}) != 1（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowRoot(): Promise<Book[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books where type & ${BookType.text} > 0 and type & ${BookType.local} = 0 and ($PUBLIC_GROUP_MASK & `group`) = 0 and $PUBLIC_BOOK_FILTER and (select show from book_groups where groupId = ${BookGroup.IdNetNone}) != 1（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowBookShelfRoot(): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT * FROM books order by durChapterTime desc（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowAll(): Promise<Book[]>;

  /** 上游 @Query：SELECT * FROM books */
  getAll(): Promise<Book[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE $PUBLIC_BOOK_FILTER ORDER BY durChapterTime DESC（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowBookShelf(): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT * FROM books WHERE type & ${BookType.audio} > 0（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowAudio(): Promise<Book[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE type & ${BookType.audio} > 0 AND $PUBLIC_BOOK_FILTER（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowBookShelfAudio(): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT * FROM books WHERE type & ${BookType.local} > 0（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowLocal(): Promise<Book[]>;

  /** 上游 @Query：SELECT * FROM books WHERE type & ${BookType.local} > 0 */
  getLocal(): Promise<Book[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE type & ${BookType.local} > 0 AND $PUBLIC_BOOK_FILTER（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowBookShelfLocal(): Promise<BookShelfItem[]>;

  /** 上游 @Query：select * from books where type & ${BookType.audio} = 0 and type & ${BookType.video} = 0 and type & ${BookType.local} = 0 and ((SELECT sum(groupId) FROM book_groups where groupId > 0) & `group`) = 0（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowNetNoGroup(): Promise<Book[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books where type & ${BookType.audio} = 0 and type & ${BookType.video} = 0 and type & ${BookType.local} = 0 and ($PUBLIC_GROUP_MASK & `group`) = 0 and $PUBLIC_BOOK_FILTER（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowBookShelfNetNoGroup(): Promise<BookShelfItem[]>;

  /** 上游 @Query：select * from books where type & ${BookType.local} > 0 and ((SELECT sum(groupId) FROM book_groups where groupId > 0) & `group`) = 0（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowLocalNoGroup(): Promise<Book[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books where type & ${BookType.local} > 0 and ($PUBLIC_GROUP_MASK & `group`) = 0 and $PUBLIC_BOOK_FILTER（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowBookShelfLocalNoGroup(): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT * FROM books WHERE (`group` & :group) > 0（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowByUserGroup(group: number): Promise<Book[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE (`group` & :group) > 0 AND ((SELECT isPrivate FROM book_groups WHERE groupId = :group) = 1 OR $PUBLIC_BOOK_FILTER)（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowBookShelfByUserGroup(group: number): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT * FROM books WHERE name like '%'||:key||'%' or author like '%'||:key||'%' or originName like '%'||:key||'%'（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowSearch(key: string): Promise<Book[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE (name like '%'||:key||'%' or author like '%'||:key||'%' or originName like '%'||:key||'%' or kind like '%'||:key||'%' or customTag like '%'||:key||'%') AND $PUBLIC_BOOK_FILTER（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowBookShelfSearch(key: string): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT * FROM books where type & ${BookType.updateError} > 0 order by durChapterTime desc（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowUpdateError(): Promise<Book[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books where type & ${BookType.updateError} > 0 and $PUBLIC_BOOK_FILTER order by durChapterTime desc（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowBookShelfUpdateError(): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT * FROM books WHERE durChapterIndex = 0 AND durChapterPos = 0（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowUnread(): Promise<Book[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE durChapterIndex = 0 AND durChapterPos = 0 AND $PUBLIC_BOOK_FILTER（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowBookShelfUnread(): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT * FROM books WHERE totalChapterNum > 0 AND durChapterIndex >= totalChapterNum - 1（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowReadFinished(): Promise<Book[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE totalChapterNum > 0 AND durChapterIndex >= totalChapterNum - 1 AND $PUBLIC_BOOK_FILTER（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowBookShelfReadFinished(): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT * FROM books WHERE totalChapterNum > 0 AND durChapterIndex >= totalChapterNum - 1 AND canUpdate = 1（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowReadFinishedUpdate(): Promise<Book[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE totalChapterNum > 0 AND durChapterIndex >= totalChapterNum - 1 AND canUpdate = 1 AND $PUBLIC_BOOK_FILTER（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowBookShelfReadFinishedUpdate(): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT * FROM books WHERE totalChapterNum > 0 AND durChapterIndex >= totalChapterNum - 1 AND canUpdate = 0（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowReadFinishedComplete(): Promise<Book[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE totalChapterNum > 0 AND durChapterIndex >= totalChapterNum - 1 AND canUpdate = 0 AND $PUBLIC_BOOK_FILTER（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowBookShelfReadFinishedComplete(): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT * FROM books WHERE totalChapterNum > 0 AND durChapterIndex > 0 AND durChapterIndex < totalChapterNum - 1（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowReading(): Promise<Book[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE totalChapterNum > 0 AND durChapterIndex > 0 AND durChapterIndex < totalChapterNum - 1 AND $PUBLIC_BOOK_FILTER（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowBookShelfReading(): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT * FROM books WHERE type & ${BookType.image} > 0（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowManga(): Promise<Book[]>;

  /** 上游 @Query：SELECT * FROM books WHERE type & ${BookType.video} > 0（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowVideo(): Promise<Book[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE type & ${BookType.image} > 0 AND $PUBLIC_BOOK_FILTER（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowBookShelfManga(): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE type & ${BookType.video} > 0 AND $PUBLIC_BOOK_FILTER（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowBookShelfVideo(): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT * FROM books WHERE type & ${BookType.text} > 0（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowText(): Promise<Book[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE type & ${BookType.text} > 0 AND $PUBLIC_BOOK_FILTER（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowBookShelfText(): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT * FROM books WHERE (`group` & :group) > 0 */
  getBooksByGroup(group: number): Promise<Book[]>;

  /** 上游 @Query：SELECT * FROM books WHERE `name` in (:names) */
  findByName(names: string[]): Promise<Book[]>;

  /** 上游 @Query：select * from books where originName = :fileName */
  getBookByFileName(fileName: string): Promise<Book | null>;

  /** 上游 @Query：SELECT * FROM books WHERE bookUrl = :bookUrl */
  getBook(bookUrl: string): Promise<Book | null>;

  /** 上游 @Query：SELECT * FROM books WHERE bookUrl IN (:bookUrls) */
  getBooksByUrls(bookUrls: string[]): Promise<Book[]>;

  /** 上游 @Query：SELECT bookUrl, type & ${BookType.local} > 0 AS isLocal, type & ${BookType.audio} > 0 AS isAudio, type & ${BookType.video} > 0 AS isVideo, durChapterIndex, totalChapterNum - 1 AS lastChapterIndex FROM books WHERE bookUrl IN (:bookUrls) */
  getCacheableBooks(bookUrls: string[]): Promise<CacheableBook[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, coverUrl, customCoverUrl, origin, originName, totalChapterNum, latestChapterTitle, durChapterTime FROM books WHERE type & ${BookType.notShelf} = 0 */
  getShelfBookSummaries(): Promise<ShelfBookSummary[]>;

  /** 上游 @Query：SELECT COUNT(*) FROM books（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowBookCount(): Promise<number>;

  /** 上游 @Query：SELECT * FROM books WHERE bookUrl = :bookUrl（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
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

  /** 上游 @Query：update books set wordCount = :wordCount where bookUrl = :bookUrl */
  upWordCount(bookUrl: string, wordCount: string): Promise<void>;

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

  /** 上游 @Query：SELECT COUNT(*) FROM books WHERE $PUBLIC_BOOK_FILTER（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowAllBookShelfCount(): Promise<number>;

  /** 上游 @Query：SELECT ${BookGroup.IdAll} AS groupId, COUNT(*) AS count FROM books WHERE $PUBLIC_BOOK_FILTER UNION ALL SELECT ${BookGroup.IdRoot}, COUNT(*) FROM books WHERE type & ${BookType.text} > 0 AND type & ${BookType.local} = 0 AND ($PUBLIC_GROUP_MASK & `group`) = 0 AND $PUBLIC_BOOK_FILTER AND (SELECT show FROM book_groups WHERE groupId = ${BookGroup.IdNetNone}) != 1 UNION ALL SELECT ${BookGroup.IdLocal}, COUNT(*) FROM books WHERE type & ${BookType.local} > 0 AND $PUBLIC_BOOK_FILTER UNION ALL SELECT ${BookGroup.IdAudio}, COUNT(*) FROM books WHERE type & ${BookType.audio} > 0 AND $PUBLIC_BOOK_FILTER UNION ALL SELECT ${BookGroup.IdVideo}, COUNT(*) FROM books WHERE type & ${BookType.video} > 0 AND $PUBLIC_BOOK_FILTER UNION ALL SELECT ${BookGroup.IdNetNone}, COUNT(*) FROM books WHERE type & ${BookType.audio} = 0 AND type & ${BookType.video} = 0 AND type & ${BookType.local} = 0 AND ($PUBLIC_GROUP_MASK & `group`) = 0 AND $PUBLIC_BOOK_FILTER UNION ALL SELECT ${BookGroup.IdLocalNone}, COUNT(*) FROM books WHERE type & ${BookType.local} > 0 AND ($PUBLIC_GROUP_MASK & `group`) = 0 AND $PUBLIC_BOOK_FILTER UNION ALL SELECT ${BookGroup.IdManga}, COUNT(*) FROM books WHERE type & ${BookType.image} > 0 AND $PUBLIC_BOOK_FILTER UNION ALL SELECT ${BookGroup.IdText}, COUNT(*) FROM books WHERE type & ${BookType.text} > 0 AND $PUBLIC_BOOK_FILTER UNION ALL SELECT ${BookGroup.IdError}, COUNT(*) FROM books WHERE type & ${BookType.updateError} > 0 AND $PUBLIC_BOOK_FILTER UNION ALL SELECT ${BookGroup.IdUnread}, COUNT(*) FROM books WHERE durChapterIndex = 0 AND durChapterPos = 0 AND $PUBLIC_BOOK_FILTER UNION ALL SELECT ${BookGroup.IdReading}, COUNT(*) FROM books WHERE totalChapterNum > 0 AND durChapterIndex > 0 AND durChapterIndex < totalChapterNum - 1 AND $PUBLIC_BOOK_FILTER UNION ALL SELECT ${BookGroup.IdReadFinished}, COUNT(*) FROM books WHERE totalChapterNum > 0 AND durChapterIndex >= totalChapterNum - 1 AND $PUBLIC_BOOK_FILTER UNION ALL SELECT ${BookGroup.IdReadFinishedUpdate}, COUNT(*) FROM books WHERE totalChapterNum > 0 AND durChapterIndex >= totalChapterNum - 1 AND canUpdate = 1 AND $PUBLIC_BOOK_FILTER UNION ALL SELECT ${BookGroup.IdReadFinishedComplete}, COUNT(*) FROM books WHERE totalChapterNum > 0 AND durChapterIndex >= totalChapterNum - 1 AND canUpdate = 0 AND $PUBLIC_BOOK_FILTER（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowSystemGroupCounts(): Promise<GroupBookCount[]>;

  /** 上游 @Query：SELECT COUNT(*) FROM books WHERE (`group` & :groupId) > 0 AND ((SELECT isPrivate FROM book_groups WHERE groupId = :groupId) = 1 OR $PUBLIC_BOOK_FILTER)（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowUserGroupBookCount(groupId: number): Promise<number>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE $PUBLIC_BOOK_FILTER ORDER BY durChapterTime DESC LIMIT 10（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowBookShelfPreview(): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE type & ${BookType.text} > 0 AND type & ${BookType.local} = 0 AND ($PUBLIC_GROUP_MASK & `group`) = 0 AND $PUBLIC_BOOK_FILTER AND (SELECT show FROM book_groups WHERE groupId = ${BookGroup.IdNetNone}) != 1 ORDER BY durChapterTime DESC LIMIT 10（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowBookShelfRootPreview(): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE type & ${BookType.local} > 0 AND $PUBLIC_BOOK_FILTER ORDER BY durChapterTime DESC LIMIT 10（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowBookShelfLocalPreview(): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE type & ${BookType.audio} > 0 AND $PUBLIC_BOOK_FILTER ORDER BY durChapterTime DESC LIMIT 10（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowBookShelfAudioPreview(): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE type & ${BookType.audio} = 0 AND type & ${BookType.video} = 0 AND type & ${BookType.local} = 0 AND ($PUBLIC_GROUP_MASK & `group`) = 0 AND $PUBLIC_BOOK_FILTER ORDER BY durChapterTime DESC LIMIT 10（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowBookShelfNetNoGroupPreview(): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE type & ${BookType.local} > 0 AND ($PUBLIC_GROUP_MASK & `group`) = 0 AND $PUBLIC_BOOK_FILTER ORDER BY durChapterTime DESC LIMIT 10（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowBookShelfLocalNoGroupPreview(): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE type & ${BookType.image} > 0 AND $PUBLIC_BOOK_FILTER ORDER BY durChapterTime DESC LIMIT 10（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowBookShelfMangaPreview(): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE type & ${BookType.video} > 0 AND $PUBLIC_BOOK_FILTER ORDER BY durChapterTime DESC LIMIT 10（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowBookShelfVideoPreview(): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE type & ${BookType.text} > 0 AND $PUBLIC_BOOK_FILTER ORDER BY durChapterTime DESC LIMIT 10（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowBookShelfTextPreview(): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE type & ${BookType.updateError} > 0 AND $PUBLIC_BOOK_FILTER ORDER BY durChapterTime DESC LIMIT 10（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowBookShelfUpdateErrorPreview(): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE durChapterIndex = 0 AND durChapterPos = 0 AND $PUBLIC_BOOK_FILTER ORDER BY durChapterTime DESC LIMIT 10（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowBookShelfUnreadPreview(): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE totalChapterNum > 0 AND durChapterIndex > 0 AND durChapterIndex < totalChapterNum - 1 AND $PUBLIC_BOOK_FILTER ORDER BY durChapterTime DESC LIMIT 10（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowBookShelfReadingPreview(): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE totalChapterNum > 0 AND durChapterIndex >= totalChapterNum - 1 AND $PUBLIC_BOOK_FILTER ORDER BY durChapterTime DESC LIMIT 10（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowBookShelfReadFinishedPreview(): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE totalChapterNum > 0 AND durChapterIndex >= totalChapterNum - 1 AND canUpdate = 1 AND $PUBLIC_BOOK_FILTER ORDER BY durChapterTime DESC LIMIT 10（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowBookShelfReadFinishedUpdatePreview(): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE totalChapterNum > 0 AND durChapterIndex >= totalChapterNum - 1 AND canUpdate = 0 AND $PUBLIC_BOOK_FILTER ORDER BY durChapterTime DESC LIMIT 10（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowBookShelfReadFinishedCompletePreview(): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT bookUrl, name, author, origin, originName, coverUrl, customCoverUrl, durChapterTitle, durChapterTime, durChapterPos, latestChapterTitle, latestChapterTime, lastCheckCount, totalChapterNum, durChapterIndex, type, `group`, `order`, canUpdate, ifnull(customIntro, ifnull(listIntro, intro)) as intro, kind, customTag, wordCount FROM books WHERE (`group` & :groupId) > 0 AND ((SELECT isPrivate FROM book_groups WHERE groupId = :groupId) = 1 OR $PUBLIC_BOOK_FILTER) ORDER BY durChapterTime DESC LIMIT 10（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowBookShelfPreviewByUserGroup(groupId: number): Promise<BookShelfItem[]>;

  /** 上游 @Query：SELECT bookUrl FROM books WHERE isPrivate = 1（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowPrivateBookUrls(): Promise<string[]>;

  /** 上游 @Query：SELECT CASE WHEN COALESCE((SELECT isPrivate FROM books WHERE bookUrl = :bookUrl), 0) = 1 OR ($PRIVATE_GROUP_MASK & COALESCE((SELECT `group` FROM books WHERE bookUrl = :bookUrl), 0)) <> 0 THEN 1 ELSE 0 END AS isPrivate, COALESCE((SELECT `group` FROM books WHERE bookUrl = :bookUrl), 0) AS groupMask */
  privateFacts(bookUrl: string): Promise<PrivateBookFacts | null>;

  /** 上游 @Query：UPDATE books SET isPrivate = :isPrivate WHERE bookUrl IN (:bookUrls) */
  setBooksPrivate(bookUrls: string[], isPrivate: boolean): Promise<void>;

  /** 上游 @PropertyQuery（上游返回 Int；本端 executeSql 不回传行 id / 影响行数，统一返回 void） */
  noGroupSize(): Promise<number>;

  /** 上游 @PropertyQuery（上游返回 List<Book>；本端 executeSql 不回传行 id / 影响行数，统一返回 void） */
  webBooks(): Promise<Book[]>;

  /** 上游 @PropertyQuery（上游返回 List<Book>；本端 executeSql 不回传行 id / 影响行数，统一返回 void） */
  hasUpdateBooks(): Promise<Book[]>;

  /** 上游 @PropertyQuery（上游返回 List<Book>；本端 executeSql 不回传行 id / 影响行数，统一返回 void） */
  all(): Promise<Book[]>;

  /** 上游 @PropertyQuery（上游返回 Book?；本端 executeSql 不回传行 id / 影响行数，统一返回 void） */
  lastReadBook(): Promise<Book | null>;

  /** 上游 @PropertyQuery（上游返回 List<String>；本端 executeSql 不回传行 id / 影响行数，统一返回 void） */
  allBookUrls(): Promise<string[]>;

  /** 上游 @PropertyQuery（上游返回 Int；本端 executeSql 不回传行 id / 影响行数，统一返回 void） */
  allBookCount(): Promise<number>;

  /** 上游 @PropertyQuery（上游返回 Int；本端 executeSql 不回传行 id / 影响行数，统一返回 void） */
  minOrder(): Promise<number>;

  /** 上游 @PropertyQuery（上游返回 Int；本端 executeSql 不回传行 id / 影响行数，统一返回 void） */
  maxOrder(): Promise<number>;

  // ---------------- 手工补写：@Transaction / 有 Kotlin 函数体的方法（生成器无法机械推出）

  /** 上游有函数体：按 BookGroup.Id* 分发到各分组查询，再滤掉未上架的临时书。 */
  flowByGroup(groupId: number): Promise<Book[]>;

  /** 上游有函数体：按 BookGroup.Id* 分发到书架投影查询，再滤掉未上架的临时书（按 type 位掩码判定）。 */
  flowBookShelfByGroup(groupId: number): Promise<BookShelfItem[]>;

  /** 上游有函数体：书架预览按 BookGroup.Id* 分发（同样滤掉未上架的书）。 */
  flowGroupPreview(groupId: number): Promise<BookShelfItem[]>;

  /** 上游 @Transaction：删旧书 + 插新书，两条语句必须同成同败。 */
  replace(oldBook: Book, newBook: Book): Promise<void>;

  /** 上游 @Transaction：清空 books 后整批写入（上游 deleteAll + insert(*books)）。 */
  replaceAll(books: Book[]): Promise<void>;
}

/**
 * 未生成的上游方法（本端暂缺，需按下面的原因单独落地）：
 *   - replace（@Transaction → Unit）：@Transaction 需手写
 *   - replaceAll（@Transaction → Unit）：@Transaction 需手写
 */
