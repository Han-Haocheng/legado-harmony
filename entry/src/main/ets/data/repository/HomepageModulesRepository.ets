import { HomepageModuleDao } from '../dao/HomepageModuleDao';
import { HomepageCustomSetDao } from '../dao/HomepageCustomSetDao';
import { HomepageModule } from '../entities/HomepageModule';
import { HomepageCustomSet } from '../entities/HomepageCustomSet';
import { HomepageModulesGateway } from '../../domain/gateway/HomepageModulesGateway';
import { CustomSetItem, ModuleItem } from '../../domain/model/HomepageModels';

/**
 * 首页模块仓储。上游：`app/src/main/java/io/legado/app/data/repository/HomepageModulesRepository.kt`（98 行）。
 *
 * 1:1 口径：19 个网关方法名、参数、语义逐项对齐；ModuleItem ↔ HomepageModule 16 字段双向映射逐字段搬运
 * （CustomSetItem ↔ HomepageCustomSet 3 字段）。
 * 形态差异：上游三个 `Flow`（flowEnabled/flowAll/flowBySource/flowCustomSets）→ 本端一次性 Promise 快照。
 * TODO(依赖缺口)：`HomepageCustomSetDao` 没有 `batchSetSortOrders`（上游那是一条批量 SQL），
 *   这里退化为逐条 setSortOrder —— **行集等价、原子性不等价**（中途失败会留下写了一半的排序），
 *   等 DAO 补批量方法后换掉。
 */
export class HomepageModulesRepository implements HomepageModulesGateway {
  private readonly moduleDao: HomepageModuleDao;
  private readonly customSetDao: HomepageCustomSetDao;

  constructor(moduleDao: HomepageModuleDao, customSetDao: HomepageCustomSetDao) {
    this.moduleDao = moduleDao;
    this.customSetDao = customSetDao;
  }

  /** 上游 override fun flowEnabled() */
  async flowEnabled(): Promise<ModuleItem[]> {
    return HomepageModulesRepository.toModuleItems(await this.moduleDao.flowEnabled());
  }

  /** 上游 override fun flowAll() */
  async flowAll(): Promise<ModuleItem[]> {
    return HomepageModulesRepository.toModuleItems(await this.moduleDao.flowAll());
  }

  /** 上游 override fun flowBySource(sourceUrl) */
  async flowBySource(sourceUrl: string): Promise<ModuleItem[]> {
    return HomepageModulesRepository.toModuleItems(await this.moduleDao.flowBySource(sourceUrl));
  }

  /** 上游 override suspend fun getById(id): ModuleItem? */
  async getById(id: string): Promise<ModuleItem | null> {
    const module: HomepageModule | null = await this.moduleDao.getById(id);
    return module === null ? null : HomepageModulesRepository.toModuleItem(module);
  }

  /** 上游 override suspend fun upsertAll(modules) */
  async upsertAll(modules: ModuleItem[]): Promise<void> {
    const entities: HomepageModule[] = [];
    for (const item of modules) entities.push(HomepageModulesRepository.toModuleEntity(item));
    await this.moduleDao.upsertAll(entities);
  }

  /** 上游 override suspend fun setEnabled(id, enabled) */
  async setEnabled(id: string, enabled: boolean): Promise<void> {
    await this.moduleDao.setEnabled(id, enabled);
  }

  /** 上游 override suspend fun setSortOrder(id, order) */
  async setSortOrder(id: string, order: number): Promise<void> {
    await this.moduleDao.setSortOrder(id, order);
  }

  /** 上游 override suspend fun batchSetSortOrders(orders) */
  async batchSetSortOrders(orders: Map<string, number>): Promise<void> {
    await this.moduleDao.batchSetSortOrders(orders);
  }

  /** 上游 override suspend fun setCustomSetId(id, setId) */
  async setCustomSetId(id: string, setId: string | null): Promise<void> {
    await this.moduleDao.setCustomSetId(id, setId);
  }

  /** 上游 override suspend fun setCustomSetTitle(id, title) */
  async setCustomSetTitle(id: string, title: string | null): Promise<void> {
    await this.moduleDao.setCustomSetTitle(id, title);
  }

  /** 上游 override suspend fun delete(id) */
  async delete(id: string): Promise<void> {
    await this.moduleDao.delete(id);
  }

  /** 上游 override suspend fun deleteStale(sourceUrl, currentIds) */
  async deleteStale(sourceUrl: string, currentIds: string[]): Promise<void> {
    await this.moduleDao.deleteStale(sourceUrl, currentIds);
  }

  /** 上游 override fun flowCustomSets() */
  async flowCustomSets(): Promise<CustomSetItem[]> {
    const sets: HomepageCustomSet[] = await this.customSetDao.flowAll();
    const result: CustomSetItem[] = [];
    for (const set of sets) result.push(HomepageModulesRepository.toCustomSetItem(set));
    return result;
  }

  /** 上游 override suspend fun getCustomSetById(id) */
  async getCustomSetById(id: string): Promise<CustomSetItem | null> {
    const set: HomepageCustomSet | null = await this.customSetDao.getById(id);
    return set === null ? null : HomepageModulesRepository.toCustomSetItem(set);
  }

  /** 上游 override suspend fun upsertCustomSet(set) */
  async upsertCustomSet(set: CustomSetItem): Promise<void> {
    await this.customSetDao.upsert(HomepageModulesRepository.toCustomSetEntity(set));
  }

  /** 上游 override suspend fun setCustomSetSortOrder(id, order) */
  async setCustomSetSortOrder(id: string, order: number): Promise<void> {
    await this.customSetDao.setSortOrder(id, order);
  }

  /** 上游 override suspend fun batchSetCustomSetSortOrders(orders) */
  async batchSetCustomSetSortOrders(orders: Map<string, number>): Promise<void> {
    // TODO(依赖缺口)：CustomSetDao 无批量排序方法，逐条写（原子性不等价，见类头）
    const entries: string[] = [];
    orders.forEach((_value: number, key: string) => {
      entries.push(key);
    });
    for (const id of entries) {
      const order: number | undefined = orders.get(id);
      await this.customSetDao.setSortOrder(id, order === undefined ? 0 : order);
    }
  }

  /** 上游 override suspend fun createCustomSet(name): CustomSetItem */
  async createCustomSet(name: string): Promise<CustomSetItem> {
    // 上游 id = "cs_${System.currentTimeMillis()}"
    const entity = new HomepageCustomSet();
    entity.id = 'cs_' + Date.now().toString();
    entity.name = name;
    await this.customSetDao.upsert(entity);
    return HomepageModulesRepository.toCustomSetItem(entity);
  }

  /** 上游 override suspend fun renameCustomSet(id, name) */
  async renameCustomSet(id: string, name: string): Promise<void> {
    await this.customSetDao.rename(id, name);
  }

  /** 上游 override suspend fun deleteCustomSet(id)：先删该集合下的模块，再删集合 */
  async deleteCustomSet(id: string): Promise<void> {
    await this.moduleDao.deleteByCustomSetId(id);
    await this.customSetDao.delete(id);
  }

  private static toModuleItems(modules: HomepageModule[]): ModuleItem[] {
    const result: ModuleItem[] = [];
    for (const module of modules) result.push(HomepageModulesRepository.toModuleItem(module));
    return result;
  }

  /** 上游 private fun HomepageModule.toModuleItem()：16 字段逐字搬运 */
  private static toModuleItem(module: HomepageModule): ModuleItem {
    return new ModuleItem(
      module.id, module.sourceUrl, module.moduleKey, module.type,
      module.title, module.customTitle, module.customSetTitle, module.args,
      module.layoutConfig, module.url, module.isEnabled, module.customSetId,
      module.isUserCreated, module.sortOrder, module.sourceJsonHash, module.syncedAt
    );
  }

  /** 上游 private fun ModuleItem.toModuleEntity() */
  private static toModuleEntity(item: ModuleItem): HomepageModule {
    const entity = new HomepageModule();
    entity.id = item.id;
    entity.sourceUrl = item.sourceUrl;
    entity.moduleKey = item.moduleKey;
    entity.type = item.type;
    entity.title = item.title;
    entity.customTitle = item.customTitle;
    entity.customSetTitle = item.customSetTitle;
    entity.args = item.args;
    entity.layoutConfig = item.layoutConfig;
    entity.url = item.url;
    entity.isEnabled = item.isEnabled;
    entity.customSetId = item.customSetId;
    entity.isUserCreated = item.isUserCreated;
    entity.sortOrder = item.sortOrder;
    entity.sourceJsonHash = item.sourceJsonHash;
    entity.syncedAt = item.syncedAt;
    return entity;
  }

  private static toCustomSetItem(set: HomepageCustomSet): CustomSetItem {
    return new CustomSetItem(set.id, set.name, set.sortOrder);
  }

  private static toCustomSetEntity(item: CustomSetItem): HomepageCustomSet {
    const entity = new HomepageCustomSet();
    entity.id = item.id;
    entity.name = item.name;
    entity.sortOrder = item.sortOrder;
    return entity;
  }
}
