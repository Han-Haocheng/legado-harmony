import { ChangeSourceSettings } from '../../help/config/settings/ChangeSourceSettings';
import { ChangeSourceMigrationOptions } from '../../domain/model/ChangeSourceMigrationOptions';

/**
 * ChangeSourceSettingsGateway — 上游 domain/gateway/ChangeSourceSettingsGateway.kt（13 行）逐项复刻。
 *
 * 形态差异（本仓 settings 网关的统一映射，与已有 10 个 *SettingsGateway 同一口径）：
 *  - val currentSettings: X（同步属性）        -> currentSettings(): Promise<X>
 *  - val settings: Flow<X>                     -> settings(): Promise<X>（一次性快照，本端无 Flow）
 *  - 订阅（Flow 的替代）                        -> subscribe(listener): () => void，返回退订函数
 *  - suspend fun update(transform: (X) -> X)    -> update(transform): Promise<void>
 * 额外成员：上游 suspend fun setMigrationOptions(options: ChangeSourceMigrationOptions)，
 * 选项类型取 domain/model/ChangeSourceMigrationOptions.ets 的定义（与 ResolveBookshelfConflictUseCase 一致）。
 */
export interface ChangeSourceSettingsGateway {
  /** 上游 val currentSettings: ChangeSourceSettings */
  currentSettings(): Promise<ChangeSourceSettings>;

  /** 上游 val settings: Flow<ChangeSourceSettings>（本端取一次快照） */
  settings(): Promise<ChangeSourceSettings>;

  /** Flow 的订阅替代：通知监听者当前值与后续变更，返回退订函数。 */
  subscribe(listener: (value: ChangeSourceSettings) => void): () => void;

  /** 上游 suspend fun update(transform: (ChangeSourceSettings) -> ChangeSourceSettings) */
  update(transform: (value: ChangeSourceSettings) => ChangeSourceSettings): Promise<void>;

  /** 上游 suspend fun setMigrationOptions(options: ChangeSourceMigrationOptions) */
  setMigrationOptions(options: ChangeSourceMigrationOptions): Promise<void>;
}
