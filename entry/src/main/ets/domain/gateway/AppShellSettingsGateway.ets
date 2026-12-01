import { AppShellSettings } from '../../help/config/settings/AppShellSettings';

/**
 * AppShellSettingsGateway — 上游 domain/gateway/AppShellSettingsGateway.kt（11 行）逐项复刻。
 *
 * 形态差异（本仓 settings 网关的统一映射，与已有 10 个 *SettingsGateway 同一口径）：
 *  - val currentSettings: X（同步属性）        -> currentSettings(): Promise<X>
 *  - val settings: Flow<X>                     -> settings(): Promise<X>（一次性快照，本端无 Flow）
 *  - 订阅（Flow 的替代）                        -> subscribe(listener): () => void，返回退订函数
 *  - suspend fun update(transform: (X) -> X)    -> update(transform): Promise<void>
 */
export interface AppShellSettingsGateway {
  /** 上游 val currentSettings: AppShellSettings */
  currentSettings(): Promise<AppShellSettings>;

  /** 上游 val settings: Flow<AppShellSettings>（本端取一次快照） */
  settings(): Promise<AppShellSettings>;

  /** Flow 的订阅替代：通知监听者当前值与后续变更，返回退订函数。 */
  subscribe(listener: (value: AppShellSettings) => void): () => void;

  /** 上游 suspend fun update(transform: (AppShellSettings) -> AppShellSettings) */
  update(transform: (value: AppShellSettings) => AppShellSettings): Promise<void>;
}
