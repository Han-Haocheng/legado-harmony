import { BookExportSettingsGateway } from '../../domain/gateway/BookExportSettingsGateway';

/**
 * 导出设置仓储契约 —— 上游 app/src/main/java/io/legado/app/data/repository/
 * BookExportSettingsRepository.kt（59 行，实现 BookExportSettingsGateway）。
 * 唯一实现：BookExportSettingsRepositoryImpl.ets（docs/facts/reuse-index.json 族 repositoryImplSplit）。
 * currentSettings/settings/update/subscribe 四面与 BookExportSettingsGateway 一致，此处仅收敛命名。
 * TODO(依赖缺口)（实现侧保留）：settings 推送语义 → getter + subscribe 回调（无 distinctUntilChanged 去重）。
 */
export interface BookExportSettingsRepository extends BookExportSettingsGateway {
}
