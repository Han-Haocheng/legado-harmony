import { RssSource } from './entities/RssSource';
import { RssRepository } from './repository/RssRepository';
import { RssSourceDao } from './dao/RssSourceDao';
import { RssArticleDao } from './dao/RssArticleDao';
import { CacheDao } from './dao/CacheDao';
import { AppDatabase } from './AppDatabase';

/**
 * RssRepository 的存储实现 —— 上游 data/repository/RssRepository.kt 的 26 个方法逐个对应。
 *
 * 全部分支与调用顺序照上游；持久化一律经 data/dao/RssSourceDao.ets（与上游 `private val dao` 同一职责）。
 *
 * 与上游的内部实现差异（都不改变落库结果，逐条登记）：
 *   1) 上游用 `source.copy(customOrder = …)` / `copy(enabled = …)` 产生新实例再 update；
 *      本端实体没有 data class 的 copy，改为**原地**改 customOrder / enabled / sourceGroup 后整行 update。
 *      落库等价；副作用是「调用方若持有同一实例，其字段会同步变化」（本端仓储的持有者都是页面级临时对象）。
 *   2) 上游 delete 委托 SourceHelp.deleteRssSources（appDb.runInTransaction 包住 rssSourceDao.delete +
 *      rssArticleDao.delete + cacheDao.deleteSourceVariables，末尾 AppCacheManager.clearSourceVariables()）。
 *      本端 SourceHelp 尚未接入，故把这三步**内联**在本类私有方法里（顺序一致），并补注入两个 DAO；
 *      跨 DAO 事务入口本端已有（AppDatabase.withTransaction，按源一个事务）：改前「逐条执行、
 *      中途失败留下部分删除」的偏差已消除，见 deleteOneByKey。
 *      末尾的 clearSourceVariables 是全量清空（本端 help/http/MemoryCache.ets 只有 clear()，语义是全清，
 *      范围大于上游的「源变量」），故不调用。
 *   3) 上游 minOrder / maxOrder 是 Room 的 `select min/max(customOrder)` 聚合查询（表空时为 null）；
 *      本端 DAO 未暴露这两个聚合，改为 flowAll() 后在内存里取最小 / 最大值，表空返回 0（不抛错）。
 *   4) 上游 `sourceGroup?.split(",")?.toHashSet()` 的 HashSet 无序，本端用 Set（保持插入顺序），
 *      因此 join 出来的分组串顺序可能与上游不同 —— 集合语义等价（成员一致、无重复）。
 */
export class RssRepositoryImpl implements RssRepository {
  private readonly rssSourceDao: RssSourceDao;
  private readonly rssArticleDao: RssArticleDao;
  private readonly cacheDao: CacheDao;

  constructor(rssSourceDao: RssSourceDao, rssArticleDao: RssArticleDao, cacheDao: CacheDao) {
    this.rssSourceDao = rssSourceDao;
    this.rssArticleDao = rssArticleDao;
    this.cacheDao = cacheDao;
  }

  /** 分组切分正则，上游 AppPattern.splitGroupRegex = "[\\s,;，；]+"（dao 的 dealGroups 用） */
  private static readonly SPLIT_GROUP_REGEX: RegExp = /[\s,;，；]+/;

  // ---- 查询 -----------------------------------------------------------------

  async getEnabledSources(): Promise<RssSource[]> {
    return this.rssSourceDao.flowEnabled();
  }

  async getEnabledSourcesBySearchKey(searchKey: string): Promise<RssSource[]> {
    return this.rssSourceDao.flowEnabledSearch(searchKey);
  }

  async getEnabledSourcesByGroup(group: string): Promise<RssSource[]> {
    return this.rssSourceDao.flowEnabledByGroup(group);
  }

  async getEnabledSourcesFiltered(searchKey: string, group: string): Promise<RssSource[]> {
    // 上游 when 的顺序：searchKey 非空优先，其次 group，最后全量。
    if (searchKey.length > 0) {
      return this.rssSourceDao.flowEnabledSearch(searchKey);
    }
    if (group.length > 0) {
      return this.rssSourceDao.flowEnabledByGroup(group);
    }
    return this.rssSourceDao.flowEnabled();
  }

  async getEnabledGroups(): Promise<string[]> {
    const raw: string[] = await this.rssSourceDao.flowEnabledGroupsUnProcessed();
    return RssRepositoryImpl.dealGroups(raw);
  }

  async flowAll(): Promise<RssSource[]> {
    return this.rssSourceDao.flowAll();
  }

  async flowGroups(): Promise<string[]> {
    const raw: string[] = await this.rssSourceDao.flowGroupsUnProcessed();
    return RssRepositoryImpl.dealGroups(raw);
  }

  async getByKey(sourceUrl: string): Promise<RssSource | null> {
    return this.rssSourceDao.getByKey(sourceUrl);
  }

  // ---- 写入 -----------------------------------------------------------------

  async insertSources(sources: RssSource[]): Promise<void> {
    for (let i: number = 0; i < sources.length; i++) {
      await this.rssSourceDao.insert(sources[i]);
    }
  }

  async updateSources(sources: RssSource[]): Promise<void> {
    for (let i: number = 0; i < sources.length; i++) {
      await this.rssSourceDao.update(sources[i]);
    }
  }

  async updateRedirectPolicy(sourceUrl: string, redirectPolicy: string): Promise<void> {
    await this.rssSourceDao.updateRedirectPolicy(sourceUrl, redirectPolicy);
  }

  async topSources(sources: RssSource[]): Promise<void> {
    const minOrder: number = await this.getMinOrder();
    const base: number = minOrder - 1;
    const sorted: RssSource[] = this.sortedByCustomOrder(sources);
    await AppDatabase.withTransaction(async (): Promise<void> => {
      for (let i: number = 0; i < sorted.length; i++) {
        const source: RssSource = sorted[i];
        source.customOrder = base - i;
        await this.rssSourceDao.update(source);
      }
    });
  }

  async bottomSources(sources: RssSource[]): Promise<void> {
    const maxOrder: number = await this.getMaxOrder();
    const base: number = maxOrder + 1;
    const sorted: RssSource[] = this.sortedByCustomOrder(sources);
    await AppDatabase.withTransaction(async (): Promise<void> => {
      for (let i: number = 0; i < sorted.length; i++) {
        const source: RssSource = sorted[i];
        source.customOrder = base + i;
        await this.rssSourceDao.update(source);
      }
    });
  }

  async disableSource(source: RssSource): Promise<void> {
    source.enabled = false;
    await this.rssSourceDao.update(source);
  }

  async deleteSources(sources: RssSource[]): Promise<void> {
    for (let i: number = 0; i < sources.length; i++) {
      await this.deleteOneByKey(sources[i].sourceUrl);
    }
  }

  async deleteByIds(ids: string[]): Promise<void> {
    // 上游：if (ids.isEmpty()) return@withContext —— 空集合不查库。
    if (ids.length === 0) {
      return;
    }
    const rows: RssSource[] = await this.rssSourceDao.getRssSources(ids);
    for (let i: number = 0; i < rows.length; i++) {
      await this.deleteOneByKey(rows[i].sourceUrl);
    }
  }

  async saveOrder(sources: RssSource[]): Promise<void> {
    // 多行重排包成一个事务：中途失败会留下「一半新序号、一半旧序号」，排序面板出现断号/重号
    await AppDatabase.withTransaction(async (): Promise<void> => {
      for (let i: number = 0; i < sources.length; i++) {
        const source: RssSource = sources[i];
        source.customOrder = i + 1;
        await this.rssSourceDao.update(source);
      }
    });
  }

  async normalizeOrder(): Promise<void> {
    const all: RssSource[] = await this.rssSourceDao.flowAll();
    // 多行重排包成一个事务：中途失败会留下「一半新序号、一半旧序号」，排序面板出现断号/重号
    await AppDatabase.withTransaction(async (): Promise<void> => {
      for (let i: number = 0; i < all.length; i++) {
        const source: RssSource = all[i];
        source.customOrder = i + 1;
        await this.rssSourceDao.update(source);
      }
    });
  }

  async setEnabled(ids: string[], enabled: boolean): Promise<void> {
    if (ids.length === 0) {
      return;
    }
    const rows: RssSource[] = await this.rssSourceDao.getRssSources(ids);
    // 批量启停包成一个事务：中途失败会留下「部分已停用」，面板开关与实际状态不一致
    await AppDatabase.withTransaction(async (): Promise<void> => {
      for (let i: number = 0; i < rows.length; i++) {
        const source: RssSource = rows[i];
        source.enabled = enabled;
        await this.rssSourceDao.update(source);
      }
    });
  }

  async addGroup(ids: string[], group: string): Promise<void> {
    if (ids.length === 0) {
      return;
    }
    const rows: RssSource[] = await this.rssSourceDao.getRssSources(ids);
    // 批量改分组成员包成一个事务：中途失败会留下部分源已进/已出该组，同一分组下成员不一致
    await AppDatabase.withTransaction(async (): Promise<void> => {
      for (let i: number = 0; i < rows.length; i++) {
        const source: RssSource = rows[i];
        source.addGroup(group);
        await this.rssSourceDao.update(source);
      }
    });
  }

  async removeGroup(ids: string[], group: string): Promise<void> {
    if (ids.length === 0) {
      return;
    }
    const rows: RssSource[] = await this.rssSourceDao.getRssSources(ids);
    // 批量改分组成员包成一个事务：中途失败会留下部分源已进/已出该组，同一分组下成员不一致
    await AppDatabase.withTransaction(async (): Promise<void> => {
      for (let i: number = 0; i < rows.length; i++) {
        const source: RssSource = rows[i];
        source.removeGroup(group);
        await this.rssSourceDao.update(source);
      }
    });
  }

  async renameGroup(oldGroup: string, newGroup: string): Promise<void> {
    const sources: RssSource[] = await this.rssSourceDao.getByGroup(oldGroup);
    for (let i: number = 0; i < sources.length; i++) {
      const source: RssSource = sources[i];
      const raw: string | null = source.sourceGroup;
      if (raw === null) {
        continue;
      }
      // 上游这里按单个 "," 切（不是 splitGroupRegex），保持一字不差。
      const groups: Set<string> = new Set<string>(raw.split(','));
      groups.delete(oldGroup);
      if (newGroup.length > 0) {
        groups.add(newGroup);
      }
      source.sourceGroup = Array.from(groups).join(',');
    }
    // 上游对 getByGroup 命中的**全部**行执行 update（命中行里 sourceGroup 为 null 的也照更）。
    // 改名包成一个事务：中途失败会留下「一半源已改名、一半还是旧名」的新旧两名并存
    await AppDatabase.withTransaction(async (): Promise<void> => {
      for (let i: number = 0; i < sources.length; i++) {
        await this.rssSourceDao.update(sources[i]);
      }
    });
  }

  async deleteGroup(group: string): Promise<void> {
    const sources: RssSource[] = await this.rssSourceDao.getByGroup(group);
    for (let i: number = 0; i < sources.length; i++) {
      const source: RssSource = sources[i];
      const raw: string | null = source.sourceGroup;
      if (raw === null) {
        continue;
      }
      const groups: Set<string> = new Set<string>(raw.split(','));
      groups.delete(group);
      source.sourceGroup = Array.from(groups).join(',');
    }
    await AppDatabase.withTransaction(async (): Promise<void> => {
      for (let i: number = 0; i < sources.length; i++) {
        await this.rssSourceDao.update(sources[i]);
      }
    });
  }

  async deleteGroups(groups: string[]): Promise<void> {
    const toRemove: Set<string> = new Set<string>(groups);
    const removed: string[] = Array.from(toRemove);
    const allSources: Map<string, RssSource> = new Map<string, RssSource>();
    for (let i: number = 0; i < groups.length; i++) {
      const rows: RssSource[] = await this.rssSourceDao.getByGroup(groups[i]);
      for (let j: number = 0; j < rows.length; j++) {
        const source: RssSource = rows[j];
        const key: string = source.sourceUrl;
        let current: RssSource | undefined = allSources.get(key);
        if (current === undefined) {
          current = source;
          allSources.set(key, source);
        }
        const raw: string | null = current.sourceGroup;
        if (raw === null) {
          continue;
        }
        const set: Set<string> = new Set<string>(raw.split(','));
        for (let k: number = 0; k < removed.length; k++) {
          set.delete(removed[k]);
        }
        current.sourceGroup = Array.from(set).join(',');
      }
    }
    // 上游：if (allSources.isNotEmpty()) dao.update(*allSources.values.toTypedArray())
    const values: RssSource[] = Array.from(allSources.values());
    // 删分组 = 只改源的 sourceGroup 串（本端无 rss_groups 表）：包成一个事务，
    // 中途失败不会留下「一半源已摘掉该分组、一半还挂着」的幽灵分组
    await AppDatabase.withTransaction(async (): Promise<void> => {
      for (let i: number = 0; i < values.length; i++) {
        await this.rssSourceDao.update(values[i]);
      }
    });
  }

  async getMinOrder(): Promise<number> {
    const all: RssSource[] = await this.rssSourceDao.flowAll();
    if (all.length === 0) {
      return 0;
    }
    let min: number = all[0].customOrder;
    for (let i: number = 1; i < all.length; i++) {
      if (all[i].customOrder < min) {
        min = all[i].customOrder;
      }
    }
    return min;
  }

  async getMaxOrder(): Promise<number> {
    const all: RssSource[] = await this.rssSourceDao.flowAll();
    if (all.length === 0) {
      return 0;
    }
    let max: number = all[0].customOrder;
    for (let i: number = 1; i < all.length; i++) {
      if (all[i].customOrder > max) {
        max = all[i].customOrder;
      }
    }
    return max;
  }

  // ---- 私有 -----------------------------------------------------------------

  /**
   * 上游 SourceHelp.deleteRssSourceInternal(key)：删源 + 删该源的文章 + 删该源的变量缓存。
   * 上游用 appDb.runInTransaction 包住；本端同样包成**按源一个事务**（AppDatabase.withTransaction）。
   *
   * 为什么按源而不是按批：上游就是每个 key 一个事务；批内某个源失败时，已删的源保持已删、
   * 失败的源整源回滚，不会留下「源没了、文章还在」或「源还在、文章没了」的半删除。
   */
  private async deleteOneByKey(sourceUrl: string): Promise<void> {
    await AppDatabase.withTransaction(async (): Promise<void> => {
      await this.rssSourceDao.deleteByUrl(sourceUrl);
      await this.rssArticleDao.delete(sourceUrl);
      await this.cacheDao.deleteSourceVariables(sourceUrl);
    });
  }

  /** 上游 `sources.sortedBy { it.customOrder }`（稳定排序；JS 的 Array#sort 自 ES2019 起也是稳定的） */
  private sortedByCustomOrder(sources: RssSource[]): RssSource[] {
    const sorted: RssSource[] = sources.slice();
    sorted.sort((a: RssSource, b: RssSource): number => a.customOrder - b.customOrder);
    return sorted;
  }

  /**
   * 上游 RssSourceDao.dealGroups：把每一行的 sourceGroup 按 splitGroupRegex 拆开、去空、去重，
   * 再按 cnCompare（Collator SIMPLIFIED_CHINESE）排序 —— 本端用 localeCompare('zh-Hans-CN')，
   * 与 data/BookSourceRepositoryImpl.ets:236 的同一取舍保持一致。
   */
  private static dealGroups(list: string[]): string[] {
    const groups: Set<string> = new Set<string>();
    for (let i: number = 0; i < list.length; i++) {
      const parts: string[] = list[i].split(RssRepositoryImpl.SPLIT_GROUP_REGEX);
      for (let j: number = 0; j < parts.length; j++) {
        const group: string = parts[j].trim();
        if (group.length > 0) {
          groups.add(group);
        }
      }
    }
    const out: string[] = Array.from(groups);
    out.sort((a: string, b: string): number => a.localeCompare(b, 'zh-Hans-CN'));
    return out;
  }
}
