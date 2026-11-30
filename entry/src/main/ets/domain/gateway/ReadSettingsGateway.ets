import { ReadSettings } from '../../help/config/settings/ReadSettings';

/**
 * ReadSettingsGateway — 上游 domain/gateway/ReadSettingsGateway.kt（20 行）逐项复刻。
 *
 * 形态差异（本仓 settings 网关的统一映射，与已有 10 个 *SettingsGateway 同一口径）：
 *  - val currentSettings: X（同步属性）        -> currentSettings(): Promise<X>
 *  - val settings: Flow<X>                     -> settings(): Promise<X>（一次性快照，本端无 Flow）
 *  - 订阅（Flow 的替代）                        -> subscribe(listener): () => void，返回退订函数
 *  - suspend fun update(transform: (X) -> X)    -> update(transform): Promise<void>
 * 上游注释要点：update 只落盘「gateway 映射声明过的键」；copy 到未覆盖字段会被静默丢弃，
 * 本端实现时同样只写映射表里有的键。
 */
export interface ReadSettingsGateway {
  /** 上游 val currentSettings: ReadSettings */
  currentSettings(): Promise<ReadSettings>;

  /** 上游 val settings: Flow<ReadSettings>（本端取一次快照） */
  settings(): Promise<ReadSettings>;

  /** Flow 的订阅替代：通知监听者当前值与后续变更，返回退订函数。 */
  subscribe(listener: (value: ReadSettings) => void): () => void;

  /** 上游 suspend fun update(transform: (ReadSettings) -> ReadSettings)：只落盘映射声明过的键。 */
  update(transform: (value: ReadSettings) => ReadSettings): Promise<void>;
}
