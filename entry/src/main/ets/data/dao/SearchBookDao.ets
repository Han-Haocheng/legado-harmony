import { SearchBook } from '../entities/SearchBook';

/**
 * SearchBookDao 存储契约 —— 上游 data/dao/SearchBookDao.kt 的方法逐个对应（本次生成 11 个，未生成 0 个，见文件末尾）。
 *
 * 与上游的形态差异（沿用本端数据层约定）：Room 的同步 / Flow 返回统一成 Promise；
 * 上游查询里的 :param 命名参数在实现里是 ? 占位符，参数顺序即上游首次出现顺序。
 *
 * 关键：本 DAO 查询的历史表（books / book_sources）是 1.0 遗留的 snake_case 列名，
 * 上游 SQL 里的 camelCase 列名已由 harmony/scripts/data/rewrite-dao-sql.mjs 改写，
 * 改写结果见 data/SearchBookDaoImpl.ets 的 SQL 常量。
 */
export interface SearchBookDao {
  /** 上游 @Query：select * from searchBooks where bookUrl = :bookUrl */
  getSearchBook(bookUrl: string): Promise<SearchBook | null>;

  /** 上游 @Query：select * from searchBooks where name = :name and author = :author and origin in (select bookSourceUrl from book_sources) order by originOrder limit 1 */
  getFirstByNameAuthor(name: string, author: string): Promise<SearchBook | null>;

  /** 上游 @Query：select t1.name, t1.author, t1.origin, t1.originName, t1.coverUrl, t1.bookUrl, t1.type, t1.time, t1.intro, t1.kind, t1.latestChapterTitle, t1.tocUrl, t1.variable, t1.wordCount, t2.customOrder as originOrder, t1.chapterWordCountText, t1.respondTime, t1.chapterWordCount from searchBooks as t1 inner join book_sources as t2 on t1.origin = t2.bookSourceUrl where t1.name = :name and t1.author like '%'||:author||'%' and t2.enabled = 1 and (:sourceGroup = "" or t2.bookSourceGroup like '%'||:sourceGroup||'%') order by t2.customOrder */
  changeSourceByGroup(name: string, author: string, sourceGroup: string): Promise<SearchBook[]>;

  /** 上游 @Query：select t1.name, t1.author, t1.origin, t1.originName, t1.coverUrl, t1.bookUrl, t1.type, t1.time, t1.intro, t1.kind, t1.latestChapterTitle, t1.tocUrl, t1.variable, t1.wordCount, t2.customOrder as originOrder, t1.chapterWordCountText, t1.respondTime, t1.chapterWordCount from searchBooks as t1 inner join book_sources as t2 on t1.origin = t2.bookSourceUrl where t1.name = :name and t1.author like '%'||:author||'%' and (:sourceGroup = "" or t2.bookSourceGroup like '%'||:sourceGroup||'%') and (originName like '%'||:key||'%' or t1.latestChapterTitle like '%'||:key||'%') and t2.enabled = 1 order by t2.customOrder */
  changeSourceSearch(name: string, author: string, key: string, sourceGroup: string): Promise<SearchBook[]>;

  /** 上游 @Query：select t1.name, t1.author, t1.origin, t1.originName, t1.coverUrl, t1.bookUrl, t1.type, t1.time, t1.intro, t1.kind, t1.latestChapterTitle, t1.tocUrl, t1.variable, t1.wordCount, t2.customOrder as originOrder, t1.chapterWordCountText, t1.respondTime, t1.chapterWordCount from searchBooks as t1 inner join book_sources as t2 on t1.origin = t2.bookSourceUrl where t1.name = :name and t1.author = :author and t1.coverUrl is not null and t1.coverUrl <> '' and t2.enabled = 1 order by t2.customOrder */
  getEnableHasCover(name: string, author: string): Promise<SearchBook[]>;

  /** 上游 @Insert（上游返回 List<Long>；本端 executeSql 不回传行 id / 影响行数，统一返回 void） */
  insert(searchBook: SearchBook[]): Promise<void>;

  /** 上游同名重载 insert(searchBooks: SearchBook[])，本端按参数名加后缀区分 */
  /** 上游 @Insert（上游返回 List<Long>；本端 executeSql 不回传行 id / 影响行数，统一返回 void） */
  insertBySearchBooks(searchBooks: SearchBook[]): Promise<void>;

  /** 上游 @Query：delete from searchBooks where name = :name and author = :author */
  clear(name: string, author: string): Promise<void>;

  /** 上游 @Query：delete from searchBooks where time < :time */
  clearExpired(time: number): Promise<void>;

  /** 上游 @Update */
  update(searchBook: SearchBook[]): Promise<void>;

  /** 上游 @Delete */
  delete(searchBook: SearchBook[]): Promise<void>;
}
