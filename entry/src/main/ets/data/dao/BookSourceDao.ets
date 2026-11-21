import { BookSource } from '../entities/BookSource';
import { BookSourcePart } from '../entities/BookSourcePart';

/**
 * BookSourceDao 存储契约 —— 上游 data/dao/BookSourceDao.kt 的方法逐个对应（本次生成 56 个，未生成 7 个，见文件末尾）。
 *
 * 与上游的形态差异（沿用本端数据层约定）：Room 的同步 / Flow 返回统一成 Promise；
 * 上游查询里的 :param 命名参数在实现里是 ? 占位符，参数顺序即上游首次出现顺序。
 *
 * 关键：本 DAO 查询的历史表（books / book_sources）是 1.0 遗留的 snake_case 列名，
 * 上游 SQL 里的 camelCase 列名已由 harmony/scripts/data/rewrite-dao-sql.mjs 改写，
 * 改写结果见 data/BookSourceDaoImpl.ets 的 SQL 常量。
 */
export interface BookSourceDao {
  /** 上游 @Query：select * from book_sources_part order by customOrder asc（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowAll(): Promise<BookSourcePart[]>;

  /** 上游 @Query：select bp.* from book_sources b join book_sources_part bp on b.bookSourceUrl = bp.bookSourceUrl where b.bookSourceName like '%' || :searchKey || '%' or b.bookSourceGroup like '%' || :searchKey || '%' or b.bookSourceUrl like '%' || :searchKey || '%' or b.bookSourceComment like '%' || :searchKey || '%' order by b.customOrder asc（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowSearch(searchKey: string): Promise<BookSourcePart[]>;

  /** 上游 @Query：select * from book_sources where bookSourceName like '%' || :searchKey || '%' or bookSourceGroup like '%' || :searchKey || '%' or bookSourceUrl like '%' || :searchKey || '%' or bookSourceComment like '%' || :searchKey || '%' order by customOrder asc */
  search(searchKey: string): Promise<BookSource[]>;

  /** 上游 @Query：select bp.* from book_sources b join book_sources_part bp on b.bookSourceUrl = bp.bookSourceUrl where b.enabled = 1 and (b.bookSourceName like '%' || :searchKey || '%' or b.bookSourceGroup like '%' || :searchKey || '%' or b.bookSourceUrl like '%' || :searchKey || '%' or b.bookSourceComment like '%' || :searchKey || '%') order by b.customOrder asc（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowSearchEnabled(searchKey: string): Promise<BookSourcePart[]>;

  /** 上游 @Query：select * from book_sources_part where bookSourceGroup = :searchKey or bookSourceGroup like :searchKey || ',%' or bookSourceGroup like '%,' || :searchKey or bookSourceGroup like '%,' || :searchKey || ',%' order by customOrder asc（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowGroupSearch(searchKey: string): Promise<BookSourcePart[]>;

  /** 上游 @Query：select * from book_sources where bookSourceGroup = :searchKey or bookSourceGroup like :searchKey || ',%' or bookSourceGroup like '%,' || :searchKey or bookSourceGroup like '%,' || :searchKey || ',%' order by customOrder asc */
  groupSearch(searchKey: string): Promise<BookSource[]>;

  /** 上游 @Query：select * from book_sources_part where enabled = 1 order by customOrder asc（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowEnabled(): Promise<BookSourcePart[]>;

  /** 上游 @Query：select * from book_sources_part where enabled = 0 order by customOrder asc（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowDisabled(): Promise<BookSourcePart[]>;

  /** 上游 @Query：select * from book_sources where enabled = 1 and enabledExplore = 1 and homepageModules is not null order by customOrder asc（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowHomepageModules(): Promise<BookSource[]>;

  /** 上游 @Query：select * from book_sources where enabled = 1 and enabledExplore = 1 order by customOrder asc（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowExploreSources(): Promise<BookSource[]>;

  /** 上游 @Query：select * from book_sources_part where enabled = 1 and enabledExplore = 1 order by customOrder asc（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowExploreSourceParts(): Promise<BookSourcePart[]>;

  /** 上游 @Query：select * from book_sources_part where enabledExplore = 1 and hasExploreUrl = 1 order by customOrder asc（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowExplore(): Promise<BookSourcePart[]>;

  /** 上游 @Query：select * from book_sources_part where hasLoginUrl = 1 order by customOrder asc（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowLogin(): Promise<BookSourcePart[]>;

  /** 上游 @Query：select * from book_sources_part where bookSourceGroup is null or bookSourceGroup = '' or bookSourceGroup like '%未分组%' order by customOrder asc（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowNoGroup(): Promise<BookSourcePart[]>;

  /** 上游 @Query：select * from book_sources_part where enabledExplore = 1 order by customOrder asc（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowEnabledExplore(): Promise<BookSourcePart[]>;

  /** 上游 @Query：select * from book_sources_part where enabledExplore = 0 order by customOrder asc（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowDisabledExplore(): Promise<BookSourcePart[]>;

  /** 上游同名重载 flowExplore(key: string)，本端按参数名加后缀区分 */
  /** 上游 @Query：select * from book_sources_part where enabledExplore = 1 and hasExploreUrl = 1 and (bookSourceGroup like '%' || :key || '%' or bookSourceName like '%' || :key || '%') order by customOrder asc（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowExploreByKey(key: string): Promise<BookSourcePart[]>;

  /** 上游 @Query：select * from book_sources_part where enabledExplore = 1 and hasExploreUrl = 1 and (bookSourceGroup = :key or bookSourceGroup like :key || ',%' or bookSourceGroup like '%,' || :key or bookSourceGroup like '%,' || :key || ',%') order by customOrder asc（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowGroupExplore(key: string): Promise<BookSourcePart[]>;

  /** 上游 @Query：select distinct bookSourceGroup from book_sources where trim(bookSourceGroup) <> ''（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowGroupsUnProcessed(): Promise<string[]>;

  /** 上游 @Query：select distinct bookSourceGroup from book_sources where enabled = 1 and trim(bookSourceGroup) <> ''（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  flowEnabledGroupsUnProcessed(): Promise<string[]>;

  /** 上游 @Query：select distinct bookSourceGroup from book_sources where enabledExplore = 1 and trim(exploreUrl) <> '' and trim(bookSourceGroup) <> '' order by customOrder（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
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

  /** 上游 @PropertyQuery（上游返回 List<BookSourcePart>；本端 executeSql 不回传行 id / 影响行数，统一返回 void） */
  hasBookUrlPattern(): Promise<BookSourcePart[]>;

  /** 上游 @PropertyQuery（上游返回 List<BookSource>；本端 executeSql 不回传行 id / 影响行数，统一返回 void） */
  noGroup(): Promise<BookSource[]>;

  /** 上游 @PropertyQuery（上游返回 List<BookSource>；本端 executeSql 不回传行 id / 影响行数，统一返回 void） */
  all(): Promise<BookSource[]>;

  /** 上游 @PropertyQuery（上游返回 List<BookSourcePart>；本端 executeSql 不回传行 id / 影响行数，统一返回 void） */
  allPart(): Promise<BookSourcePart[]>;

  /** 上游 @PropertyQuery（上游返回 List<BookSource>；本端 executeSql 不回传行 id / 影响行数，统一返回 void） */
  allEnabled(): Promise<BookSource[]>;

  /** 上游 @PropertyQuery（上游返回 List<BookSourcePart>；本端 executeSql 不回传行 id / 影响行数，统一返回 void） */
  allEnabledPart(): Promise<BookSourcePart[]>;

  /** 上游 @PropertyQuery（上游返回 List<BookSource>；本端 executeSql 不回传行 id / 影响行数，统一返回 void） */
  allDisabled(): Promise<BookSource[]>;

  /** 上游 @PropertyQuery（上游返回 List<BookSource>；本端 executeSql 不回传行 id / 影响行数，统一返回 void） */
  allNoGroup(): Promise<BookSource[]>;

  /** 上游 @PropertyQuery（上游返回 List<BookSource>；本端 executeSql 不回传行 id / 影响行数，统一返回 void） */
  allEnabledExplore(): Promise<BookSource[]>;

  /** 上游 @PropertyQuery（上游返回 List<BookSource>；本端 executeSql 不回传行 id / 影响行数，统一返回 void） */
  allDisabledExplore(): Promise<BookSource[]>;

  /** 上游 @PropertyQuery（上游返回 List<BookSource>；本端 executeSql 不回传行 id / 影响行数，统一返回 void） */
  allLogin(): Promise<BookSource[]>;

  /** 上游 @PropertyQuery（上游返回 List<BookSourcePart>；本端 executeSql 不回传行 id / 影响行数，统一返回 void） */
  allTextEnabledPart(): Promise<BookSourcePart[]>;

  /** 上游 @PropertyQuery（上游返回 List<String>；本端 executeSql 不回传行 id / 影响行数，统一返回 void） */
  allGroupsUnProcessed(): Promise<string[]>;

  /** 上游 @PropertyQuery（上游返回 List<String>；本端 executeSql 不回传行 id / 影响行数，统一返回 void） */
  allEnabledGroupsUnProcessed(): Promise<string[]>;

  /** 上游 @PropertyQuery（上游返回 Int；本端 executeSql 不回传行 id / 影响行数，统一返回 void） */
  minOrder(): Promise<number>;

  /** 上游 @PropertyQuery（上游返回 Int；本端 executeSql 不回传行 id / 影响行数，统一返回 void） */
  maxOrder(): Promise<number>;

  /** 上游 @PropertyQuery（上游返回 Boolean；本端 executeSql 不回传行 id / 影响行数，统一返回 void） */
  hasDuplicateOrder(): Promise<boolean>;

  // ---------------- 手工补写：@Transaction / 有 Kotlin 函数体的方法（生成器无法机械推出）

  /** 上游同名重载 @Transaction delete(List<BookSourcePart>)：按 url 逐条删除，整体一个事务。 */
  deleteParts(bookSources: BookSourcePart[]): Promise<void>;

  /** 上游 @Transaction：把 customOrder 改成 minOrder - 1 并写回；书源不存在返回 null。 */
  moveToTop(sourceUrl: string): Promise<number | null>;

  /** 上游 @Transaction：把 customOrder 改成 maxOrder + 1 并写回；书源不存在返回 null。 */
  moveToBottom(sourceUrl: string): Promise<number | null>;

  /** 上游同名重载 @Transaction enable(enable, List<BookSourcePart>)：逐条改 enabled，整体一个事务。 */
  enableAll(enable: boolean, bookSources: BookSourcePart[]): Promise<void>;

  /** 上游同名重载 @Transaction enableExplore(enable, List<BookSourcePart>)：逐条改 enabledExplore。 */
  enableExploreAll(enable: boolean, bookSources: BookSourcePart[]): Promise<void>;

  /** 上游同名重载 @Transaction upOrder(List<BookSourcePart>)：逐条写 customOrder。 */
  upOrderAll(bookSources: BookSourcePart[]): Promise<void>;

  /** 上游同名重载 upOrder(BookSourcePart)（有函数体）：转调按 url + customOrder 的写方法。 */
  upOrderPart(bookSource: BookSourcePart): Promise<void>;

  /** 上游同名重载 @Transaction upGroup(List<BookSourcePart>)：分组为 null 的跳过（上游 ?.let）。 */
  upGroupAll(bookSources: BookSourcePart[]): Promise<void>;

  /** 上游有函数体：allGroupsUnProcessed 的分组名按 [,;，；] 拆分、去重、中文排序。 */
  allGroups(): Promise<string[]>;

  /** 上游有函数体：allEnabledGroupsUnProcessed 的拆分、去重、排序。 */
  allEnabledGroups(): Promise<string[]>;

  /** 上游是 Flow + flowOn(IO)：本端无 Flow，返回同一处理结果数组（差异见接口注释）。 */
  flowGroups(): Promise<string[]>;

  /** 上游是 Flow + flowOn(IO)：本端无 Flow，返回同一处理结果数组（差异见接口注释）。 */
  flowExploreGroups(): Promise<string[]>;

  /** 上游是 Flow + flowOn(IO)：本端无 Flow，返回同一处理结果数组（差异见接口注释）。 */
  flowEnabledGroups(): Promise<string[]>;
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
