import { BookSource } from '../entities/BookSource';
import { BookSourcePart } from '../entities/BookSourcePart';

/**
 * BookSourceDao 存储契约 —— 上游 data/dao/BookSourceDao.kt 的方法逐个对应（本次生成 39 个，未生成 7 个，见文件末尾）。
 *
 * 与上游的形态差异（沿用本端数据层约定）：Room 的同步 / Flow 返回统一成 Promise；
 * 上游查询里的 :param 命名参数在实现里是 ? 占位符，参数顺序即上游首次出现顺序。
 *
 * 关键：本 DAO 查询的历史表（books / book_sources）是 1.0 遗留的 snake_case 列名，
 * 上游 SQL 里的 camelCase 列名已由 harmony/scripts/data/rewrite-dao-sql.mjs 改写，
 * 改写结果见 data/BookSourceDaoImpl.ets 的 SQL 常量。
 */
export interface BookSourceDao {
  /** 上游 @Query：select * from book_sources_part order by customOrder asc */
  flowAll(): Promise<BookSourcePart[]>;

  /** 上游 @Query：select bp.* from book_sources b join book_sources_part bp on b.bookSourceUrl = bp.bookSourceUrl where b.bookSourceName like '%' || :searchKey || '%' or b.bookSourceGroup like '%' || :searchKey || '%' or b.bookSourceUrl like '%' || :searchKey || '%' or b.bookSourceComment like '%' || :searchKey || '%' order by b.customOrder asc */
  flowSearch(searchKey: string): Promise<BookSourcePart[]>;

  /** 上游 @Query：select * from book_sources where bookSourceName like '%' || :searchKey || '%' or bookSourceGroup like '%' || :searchKey || '%' or bookSourceUrl like '%' || :searchKey || '%' or bookSourceComment like '%' || :searchKey || '%' order by customOrder asc */
  search(searchKey: string): Promise<BookSource[]>;

  /** 上游 @Query：select bp.* from book_sources b join book_sources_part bp on b.bookSourceUrl = bp.bookSourceUrl where b.enabled = 1 and (b.bookSourceName like '%' || :searchKey || '%' or b.bookSourceGroup like '%' || :searchKey || '%' or b.bookSourceUrl like '%' || :searchKey || '%' or b.bookSourceComment like '%' || :searchKey || '%') order by b.customOrder asc */
  flowSearchEnabled(searchKey: string): Promise<BookSourcePart[]>;

  /** 上游 @Query：select * from book_sources_part where bookSourceGroup = :searchKey or bookSourceGroup like :searchKey || ',%' or bookSourceGroup like '%,' || :searchKey or bookSourceGroup like '%,' || :searchKey || ',%' order by customOrder asc */
  flowGroupSearch(searchKey: string): Promise<BookSourcePart[]>;

  /** 上游 @Query：select * from book_sources where bookSourceGroup = :searchKey or bookSourceGroup like :searchKey || ',%' or bookSourceGroup like '%,' || :searchKey or bookSourceGroup like '%,' || :searchKey || ',%' order by customOrder asc */
  groupSearch(searchKey: string): Promise<BookSource[]>;

  /** 上游 @Query：select * from book_sources_part where enabled = 1 order by customOrder asc */
  flowEnabled(): Promise<BookSourcePart[]>;

  /** 上游 @Query：select * from book_sources_part where enabled = 0 order by customOrder asc */
  flowDisabled(): Promise<BookSourcePart[]>;

  /** 上游 @Query：select * from book_sources where enabled = 1 and enabledExplore = 1 and homepageModules is not null order by customOrder asc */
  flowHomepageModules(): Promise<BookSource[]>;

  /** 上游 @Query：select * from book_sources where enabled = 1 and enabledExplore = 1 order by customOrder asc */
  flowExploreSources(): Promise<BookSource[]>;

  /** 上游 @Query：select * from book_sources_part where enabled = 1 and enabledExplore = 1 order by customOrder asc */
  flowExploreSourceParts(): Promise<BookSourcePart[]>;

  /** 上游 @Query：select * from book_sources_part where enabledExplore = 1 and hasExploreUrl = 1 order by customOrder asc */
  flowExplore(): Promise<BookSourcePart[]>;

  /** 上游 @Query：select * from book_sources_part where hasLoginUrl = 1 order by customOrder asc */
  flowLogin(): Promise<BookSourcePart[]>;

  /** 上游 @Query：select * from book_sources_part where bookSourceGroup is null or bookSourceGroup = '' or bookSourceGroup like '%未分组%' order by customOrder asc */
  flowNoGroup(): Promise<BookSourcePart[]>;

  /** 上游 @Query：select * from book_sources_part where enabledExplore = 1 order by customOrder asc */
  flowEnabledExplore(): Promise<BookSourcePart[]>;

  /** 上游 @Query：select * from book_sources_part where enabledExplore = 0 order by customOrder asc */
  flowDisabledExplore(): Promise<BookSourcePart[]>;

  /** 上游同名重载 flowExplore(key: string)，本端按参数名加后缀区分 */
  /** 上游 @Query：select * from book_sources_part where enabledExplore = 1 and hasExploreUrl = 1 and (bookSourceGroup like '%' || :key || '%' or bookSourceName like '%' || :key || '%') order by customOrder asc */
  flowExploreByKey(key: string): Promise<BookSourcePart[]>;

  /** 上游 @Query：select * from book_sources_part where enabledExplore = 1 and hasExploreUrl = 1 and (bookSourceGroup = :key or bookSourceGroup like :key || ',%' or bookSourceGroup like '%,' || :key or bookSourceGroup like '%,' || :key || ',%') order by customOrder asc */
  flowGroupExplore(key: string): Promise<BookSourcePart[]>;

  /** 上游 @Query：select distinct bookSourceGroup from book_sources where trim(bookSourceGroup) <> '' */
  flowGroupsUnProcessed(): Promise<string[]>;

  /** 上游 @Query：select distinct bookSourceGroup from book_sources where enabled = 1 and trim(bookSourceGroup) <> '' */
  flowEnabledGroupsUnProcessed(): Promise<string[]>;

  /** 上游 @Query：select distinct bookSourceGroup from book_sources where enabledExplore = 1 and trim(exploreUrl) <> '' and trim(bookSourceGroup) <> '' order by customOrder */
  flowExploreGroupsUnProcessed(): Promise<string[]>;

  /** 上游 @Query：select * from book_sources where bookSourceGroup like '%' || :group || '%' order by customOrder asc */
  getByGroup(group: string): Promise<BookSource[]>;

  /** 上游 @Query：select * from book_sources where enabled = 1 and (bookSourceGroup = :group or bookSourceGroup like :group || ',%' or bookSourceGroup like '%,' || :group or bookSourceGroup like '%,' || :group || ',%') order by customOrder asc */
  getEnabledByGroup(group: string): Promise<BookSource[]>;

  /** 上游 @Query：select * from book_sources_part where enabled = 1 and (bookSourceGroup = :group or bookSourceGroup like :group || ',%' or bookSourceGroup like '%,' || :group or bookSourceGroup like '%,' || :group || ',%') order by customOrder asc */
  getEnabledPartByGroup(group: string): Promise<BookSourcePart[]>;

  /** 上游 @Query：select * from book_sources_part where bookSourceGroup = :group or bookSourceGroup like :group || ',%' or bookSourceGroup like '%,' || :group or bookSourceGroup like '%,' || :group || ',%' order by customOrder asc */
  getPartByGroup(group: string): Promise<BookSourcePart[]>;

  /** 上游 @Query：select * from book_sources where bookUrlPattern != 'NONE' and bookSourceType = :type order by customOrder asc */
  getEnabledByType(type: number): Promise<BookSource[]>;

  /** 上游 @Query：select * from book_sources where enabled = 1 and bookSourceUrl = :baseUrl */
  getBookSourceAddBook(baseUrl: string): Promise<BookSource | null>;

  /** 上游 @Query：select * from book_sources where bookSourceUrl = :key */
  getBookSource(key: string): Promise<BookSource | null>;

  /** 上游 @Query：select * from book_sources_part where bookSourceUrl = :key */
  getBookSourcePart(key: string): Promise<BookSourcePart | null>;

  /** 上游 @Query：select count(*) from book_sources */
  allCount(): Promise<number>;

  /** 上游 @Query：SELECT EXISTS(select 1 from book_sources where bookSourceUrl = :key) */
  has(key: string): Promise<boolean>;

  /** 上游 @Insert */
  insert(bookSource: BookSource[]): Promise<void>;

  /** 上游 @Update */
  update(bookSource: BookSource[]): Promise<void>;

  /** 上游 @Delete */
  delete(bookSource: BookSource[]): Promise<void>;

  /** 上游同名重载 delete(key: string)，本端按参数名加后缀区分 */
  /** 上游 @Query：delete from book_sources where bookSourceUrl = :key */
  deleteByKey(key: string): Promise<void>;

  /** 上游 @Query：update book_sources set enabled = :enable where bookSourceUrl = :bookSourceUrl */
  enable(bookSourceUrl: string, enable: boolean): Promise<void>;

  /** 上游 @Query：update book_sources set enabledExplore = :enable where bookSourceUrl = :bookSourceUrl */
  enableExplore(bookSourceUrl: string, enable: boolean): Promise<void>;

  /** 上游 @Query：update book_sources set customOrder = :customOrder where bookSourceUrl = :bookSourceUrl */
  upOrder(bookSourceUrl: string, customOrder: number): Promise<void>;

  /** 上游 @Query：update book_sources set bookSourceGroup = :bookSourceGroup where bookSourceUrl = :bookSourceUrl */
  upGroup(bookSourceUrl: string, bookSourceGroup: string): Promise<void>;
}

/**
 * 未生成的上游方法（本端暂缺，需按下面的原因单独落地）：
 *   - delete（@Transaction → Unit）：@Transaction 需手写
 *   - moveToTop（@Transaction → Int?）：@Transaction 需手写
 *   - moveToBottom（@Transaction → Int?）：@Transaction 需手写
 *   - enable（@Transaction → Unit）：@Transaction 需手写
 *   - enableExplore（@Transaction → Unit）：@Transaction 需手写
 *   - upOrder（@Transaction → Unit）：@Transaction 需手写
 *   - upGroup（@Transaction → Unit）：@Transaction 需手写
 */
