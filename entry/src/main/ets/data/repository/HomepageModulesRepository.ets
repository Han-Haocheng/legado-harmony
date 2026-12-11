import { HomepageModulesGateway } from '../../domain/gateway/HomepageModulesGateway';
import { CustomSetItem, ModuleItem } from '../../domain/model/HomepageModels';

/**
 * 首页模块仓储契约 —— 上游 app/src/main/java/io/legado/app/data/repository/HomepageModulesRepository.kt（98 行，
 * 实现 HomepageModulesGateway）。
 * 唯一实现：HomepageModulesRepositoryImpl.ets（docs/facts/reuse-index.json 族 repositoryImplSplit）。
 * 1:1 口径：19 个网关方法名、参数、语义逐项对齐（ModuleItem ↔ HomepageModule 16 字段双向映射、
 * CustomSetItem ↔ HomepageCustomSet 3 字段由实现侧承载）。
 * 形态差异（唯一允许）：上游四个 `Flow` → 本端一次性 Promise 快照。
 * TODO(依赖缺口)：`HomepageCustomSetDao` 没有 `batchSetSortOrders`（上游那是一条批量 SQL），
 *   实现侧退化为逐条 setSortOrder —— 行集等价、原子性不等价（已登记），等 DAO 补批量方法后换掉。
 */
export interface HomepageModulesRepository extends HomepageModulesGateway {
  // 上游 98 行文件的 19 个方法全部在 HomepageModulesGateway 上声明（createCustomSet/renameCustomSet/
  // deleteCustomSet 亦为网关成员，本端网关面逐项对齐），此处仅收敛命名。
}
