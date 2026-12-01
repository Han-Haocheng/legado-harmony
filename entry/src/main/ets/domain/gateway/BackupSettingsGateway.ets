import { BackupSettings } from '../../help/config/settings/BackupSettings';

/**
 * BackupSettingsGateway —— 上游 domain/gateway/BackupSettingsGateway.kt（10 行，3 个成员）逐项复刻。
 *
 * 形态差异：与已落地的 BookExportSettingsGateway / BookshelfSettingsGateway /
 * CheckSourceSettingsGateway 完全同构（settings 类 gateway 的统一口径）：
 *  - val currentSettings: X -> readonly 属性（getter 现算，不缓存）；
 *  - val settings: Flow<X> -> readonly 属性 + subscribe(listener) 回调（替代上游 StateFlow.collect，
 *    回调返回取消订阅函数）；
 *  - suspend fun update(transform: (X) -> X) -> Promise。
 * 设置模型本身复用 help/config/settings/BackupSettings.ets（由 help/config/verify/gen-settings.mjs 生成，
 * 带 read()/toPrefMap()/clone()），不在 domain/model/settings 下另建一份。
 */
export interface BackupSettingsGateway {
  /** 上游 val currentSettings: BackupSettings */
  readonly currentSettings: BackupSettings;

  /** 上游 val settings: Flow<BackupSettings>（本端 getter 现算 + subscribe 订阅） */
  readonly settings: BackupSettings;

  /** 上游 suspend fun update(transform: (BackupSettings) -> BackupSettings) */
  update(transform: (settings: BackupSettings) => BackupSettings): Promise<void>;

  /** 配置变化订阅（替代上游 StateFlow.collect；返回取消订阅函数） */
  subscribe(listener: () => void): () => void;
}
