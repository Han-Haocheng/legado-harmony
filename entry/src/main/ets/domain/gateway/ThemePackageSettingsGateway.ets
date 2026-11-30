import { ThemeExportData } from '../model/settings/ThemeExportData';

/**
 * ThemePackageSettingsGateway —— 上游 domain/gateway/ThemePackageSettingsGateway.kt（10 行，2 个方法）逐项复刻。
 *
 * 形态差异：applyAndAwait 是 suspend（-> async）；exportCurrent 上游是同步 fun，本端也走 Promise
 * （与同批其他 gateway 一致）。
 */
export interface ThemePackageSettingsGateway {
  /** 上游 fun exportCurrent(): ThemeExportData */
  exportCurrent(): Promise<ThemeExportData>;

  /** 上游 suspend fun applyAndAwait(data: ThemeExportData) */
  applyAndAwait(data: ThemeExportData): Promise<void>;
}
