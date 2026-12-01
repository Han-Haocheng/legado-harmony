import { MangaSettings } from '../../help/config/settings/MangaSettings';

/**
 * MangaSettingsGateway — 上游 domain/gateway/MangaSettingsGateway.kt（11 行）逐项复刻。
 *
 * 形态差异（本仓 settings 网关的统一映射，与已有 10 个 *SettingsGateway 同一口径）：
 *  - val currentSettings: X（同步属性）        -> currentSettings(): Promise<X>
 *  - val settings: Flow<X>                     -> settings(): Promise<X>（一次性快照，本端无 Flow）
 *  - 订阅（Flow 的替代）                        -> subscribe(listener): () => void，返回退订函数
 *  - suspend fun update(transform: (X) -> X)    -> update(transform): Promise<void>
 */
export interface MangaSettingsGateway {
  /** 上游 val currentSettings: MangaSettings */
  currentSettings(): Promise<MangaSettings>;

  /** 上游 val settings: Flow<MangaSettings>（本端取一次快照） */
  settings(): Promise<MangaSettings>;

  /** Flow 的订阅替代：通知监听者当前值与后续变更，返回退订函数。 */
  subscribe(listener: (value: MangaSettings) => void): () => void;

  /** 上游 suspend fun update(transform: (MangaSettings) -> MangaSettings) */
  update(transform: (value: MangaSettings) => MangaSettings): Promise<void>;
}
