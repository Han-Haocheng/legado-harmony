import { CustomSetItem, ModuleItem } from '../model/HomepageModels';

/**
 * HomepageModulesGateway —— 上游 domain/gateway/HomepageModulesGateway.kt（35 行，20 个方法）逐项复刻。
 *
 * 形态差异（本仓数据层约定）：Flow<List<T>> -> Promise<T[]>（一次性快照）；suspend -> async；
 * Map<String, Int> -> Map<string, number>；String? -> string | null。
 * 方法分组沿用上游注释的三段：模块查询 / 模块变更 / 自定义集合（查询 + 变更）。
 */
export interface HomepageModulesGateway {
  /** 上游 fun flowEnabled(): Flow<List<ModuleItem>> */
  flowEnabled(): Promise<ModuleItem[]>;

  /** 上游 fun flowAll(): Flow<List<ModuleItem>> */
  flowAll(): Promise<ModuleItem[]>;

  /** 上游 fun flowBySource(sourceUrl: String): Flow<List<ModuleItem>> */
  flowBySource(sourceUrl: string): Promise<ModuleItem[]>;

  /** 上游 suspend fun getById(id: String): ModuleItem? */
  getById(id: string): Promise<ModuleItem | null>;

  /** 上游 suspend fun upsertAll(modules: List<ModuleItem>) */
  upsertAll(modules: ModuleItem[]): Promise<void>;

  /** 上游 suspend fun setEnabled(id: String, enabled: Boolean) */
  setEnabled(id: string, enabled: boolean): Promise<void>;

  /** 上游 suspend fun setSortOrder(id: String, order: Int) */
  setSortOrder(id: string, order: number): Promise<void>;

  /** 上游 suspend fun batchSetSortOrders(orders: Map<String, Int>) */
  batchSetSortOrders(orders: Map<string, number>): Promise<void>;

  /** 上游 suspend fun setCustomSetId(id: String, setId: String?) */
  setCustomSetId(id: string, setId: string | null): Promise<void>;

  /** 上游 suspend fun setCustomSetTitle(id: String, title: String?) */
  setCustomSetTitle(id: string, title: string | null): Promise<void>;

  /** 上游 suspend fun delete(id: String) */
  delete(id: string): Promise<void>;

  /** 上游 suspend fun deleteStale(sourceUrl: String, currentIds: List<String>) */
  deleteStale(sourceUrl: string, currentIds: string[]): Promise<void>;

  /** 上游 fun flowCustomSets(): Flow<List<CustomSetItem>> */
  flowCustomSets(): Promise<CustomSetItem[]>;

  /** 上游 suspend fun getCustomSetById(id: String): CustomSetItem? */
  getCustomSetById(id: string): Promise<CustomSetItem | null>;

  /** 上游 suspend fun upsertCustomSet(set: CustomSetItem) */
  upsertCustomSet(set: CustomSetItem): Promise<void>;

  /** 上游 suspend fun setCustomSetSortOrder(id: String, order: Int) */
  setCustomSetSortOrder(id: string, order: number): Promise<void>;

  /** 上游 suspend fun batchSetCustomSetSortOrders(orders: Map<String, Int>) */
  batchSetCustomSetSortOrders(orders: Map<string, number>): Promise<void>;

  /** 上游 suspend fun createCustomSet(name: String): CustomSetItem */
  createCustomSet(name: string): Promise<CustomSetItem>;

  /** 上游 suspend fun renameCustomSet(id: String, name: String) */
  renameCustomSet(id: string, name: string): Promise<void>;

  /** 上游 suspend fun deleteCustomSet(id: String) */
  deleteCustomSet(id: string): Promise<void>;
}
