import { RssSource } from '../entities/RssSource';

/**
 * RSS 源仓储契约 —— 上游 data/repository/RssRepository.kt（160 行）逐方法复刻。
 * 实现见 data/RssRepositoryImpl.ets；存储层是 data/dao/RssSourceDao.ets（RssSourceDaoImpl）。
 *
 * 上游形态 → 本端（与 data/dao/RssSourceDao.ets 同一套映射口径）：
 *   1) `Flow<List<T>>` → `Promise<T[]>`：本端没有 Flow，DAO 已是 Promise，仓储直接透传；
 *      订阅 / 失效通知的语义由调用方（UI 每次进页面重新查）承担，不由仓储复刻。
 *   2) ArkTS 不支持同名重载：上游 4 个 `getEnabledSources` 拆成 4 个方法名 ——
 *        getEnabledSources()                  → getEnabledSources()
 *        getEnabledSources(searchKey)         → getEnabledSourcesBySearchKey(searchKey)
 *        getEnabledSourcesByGroup(group)      → getEnabledSourcesByGroup(group)
 *        getEnabledSources(searchKey, group)  → getEnabledSourcesFiltered(searchKey, group)
 *   3) `vararg T` → `T[]`（语义同 Room 的多值 insert / update）。
 *   4) `Set<String>` → `string[]`（ArkTS 无不可变集合字面量；成员判定在方法内做）。
 *   5) `withContext(Dispatchers.IO)` → 直接 await DAO（本端 DAO 本身就是异步 RDB 调用）。
 *
 * 方法名、分支顺序、调用顺序与上游逐字对齐；内部实现差异（复制实体 vs 原地改字段）见实现文件头。
 */
export interface RssRepository {
  /** 上游 getEnabledSources(): Flow<List<RssSource>> = dao.flowEnabled() */
  getEnabledSources(): Promise<RssSource[]>;

  /** 上游重载 getEnabledSources(searchKey: String) = dao.flowEnabled(searchKey) */
  getEnabledSourcesBySearchKey(searchKey: string): Promise<RssSource[]>;

  /** 上游 getEnabledSourcesByGroup(group: String) = dao.flowEnabledByGroup(group) */
  getEnabledSourcesByGroup(group: string): Promise<RssSource[]>;

  /**
   * 上游重载 getEnabledSources(searchKey: String, group: String)：
   * 分支顺序是 searchKey 优先、group 其次、都空则全量 —— 顺序即语义，不要重排。
   */
  getEnabledSourcesFiltered(searchKey: string, group: string): Promise<RssSource[]>;

  /** 上游 getEnabledGroups(): Flow<List<String>> = dao.flowEnabledGroups()（拆分 + 去重 + cnCompare 排序） */
  getEnabledGroups(): Promise<string[]>;

  /** 上游 flowAll(): Flow<List<RssSource>> = dao.flowAll() */
  flowAll(): Promise<RssSource[]>;

  /** 上游 flowGroups(): Flow<List<String>> = dao.flowGroups()（拆分 + 去重 + cnCompare 排序） */
  flowGroups(): Promise<string[]>;

  /** 上游 suspend getByKey(sourceUrl: String): RssSource? */
  getByKey(sourceUrl: string): Promise<RssSource | null>;

  /** 上游 suspend insertSources(vararg sources: RssSource) */
  insertSources(sources: RssSource[]): Promise<void>;

  /** 上游 suspend updateSources(vararg sources: RssSource) */
  updateSources(sources: RssSource[]): Promise<void>;

  /** 上游 suspend updateRedirectPolicy(sourceUrl, redirectPolicy) */
  updateRedirectPolicy(sourceUrl: string, redirectPolicy: string): Promise<void>;

  /** 上游 suspend topSources(vararg sources)：置顶 = 按 customOrder 升序重编号到「当前最小序 - 1」之上 */
  topSources(sources: RssSource[]): Promise<void>;

  /** 上游 suspend bottomSources(vararg sources)：置底 = 重编号到「当前最大序 + 1」之下 */
  bottomSources(sources: RssSource[]): Promise<void>;

  /** 上游 suspend disableSource(source)：只关启用位（enabled = false） */
  disableSource(source: RssSource): Promise<void>;

  /** 上游 suspend deleteSources(sources: List<RssSource>)：逐条删「源 + 该源的文章 + 该源的变量缓存」（委托 SourceHelp.deleteRssSources） */
  deleteSources(sources: RssSource[]): Promise<void>;

  /** 上游 suspend deleteByIds(ids: Set<String>)：空集合提前返回（不查库；查到的源委托 SourceHelp.deleteRssSources） */
  deleteByIds(ids: string[]): Promise<void>;

  /**
   * DAO 级删源行端口（仅删 rss_sources 表里该 key 的行；上游 SourceHelp.deleteRssSourceInternal 里的
   * `appDb.rssSourceDao.delete(key)`）。本端 AppModule 未单列 rssSourceDao 槽位，由本接口暴露该操作用作
   * SourceHelp 的底层删源；业务删源请走 deleteSources / deleteByIds（委托 SourceHelp），不要用本方法代替事务编排。
   */
  deleteSourceRow(sourceUrl: string): Promise<void>;

  /** 上游 suspend saveOrder(sources: List<RssSource>)：按入参顺序重编号 1..n */
  saveOrder(sources: RssSource[]): Promise<void>;

  /** 上游 suspend normalizeOrder()：按库内 customOrder 顺序整体重编号 1..n */
  normalizeOrder(): Promise<void>;

  /** 上游 suspend setEnabled(ids, enabled)：空集合提前返回 */
  setEnabled(ids: string[], enabled: boolean): Promise<void>;

  /** 上游 suspend addGroup(ids, group)：空集合提前返回；分组串经 RssSource.addGroup 合并去重 */
  addGroup(ids: string[], group: string): Promise<void>;

  /** 上游 suspend removeGroup(ids, group)：空集合提前返回 */
  removeGroup(ids: string[], group: string): Promise<void>;

  /** 上游 suspend renameGroup(oldGroup, newGroup)：newGroup 为空串 ⇒ 只删不加 */
  renameGroup(oldGroup: string, newGroup: string): Promise<void>;

  /** 上游 suspend deleteGroup(group) */
  deleteGroup(group: string): Promise<void>;

  /** 上游 suspend deleteGroups(groups)：按 sourceUrl 去重后再批量更新（同一个源被多个分组命中只更新一次） */
  deleteGroups(groups: string[]): Promise<void>;

  /** 上游 getMinOrder(): Int = dao.minOrder（select min(customOrder)） */
  getMinOrder(): Promise<number>;

  /** 上游 getMaxOrder(): Int = dao.maxOrder（select max(customOrder)） */
  getMaxOrder(): Promise<number>;
}
