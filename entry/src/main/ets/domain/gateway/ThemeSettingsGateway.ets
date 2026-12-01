import { ThemeSettings } from '../../help/config/settings/ThemeSettings';

/**
 * ThemeSettingsGateway — 上游 domain/gateway/ThemeSettingsGateway.kt（14 行）逐项复刻。
 *
 * 形态差异（本仓 settings 网关的统一映射，与已有 10 个 *SettingsGateway 同一口径）：
 *  - val currentSettings: X（同步属性）        -> currentSettings(): Promise<X>
 *  - val settings: Flow<X>                     -> settings(): Promise<X>（一次性快照，本端无 Flow）
 *  - 订阅（Flow 的替代）                        -> subscribe(listener): () => void，返回退订函数
 *  - suspend fun update(transform: (X) -> X)    -> update(transform): Promise<void>
 * 上游注释要点：ThemeSettings 是含主题包专用字段的 61 字段读模型，但 update 只持久化映射声明的 59 个键；
 * customMode / bookInfoInputColor 由主题包事务写入，不能靠 update 后的 copy 自动落盘。
 */
export interface ThemeSettingsGateway {
  /** 上游 val currentSettings: ThemeSettings */
  currentSettings(): Promise<ThemeSettings>;

  /** 上游 val settings: Flow<ThemeSettings>（本端取一次快照） */
  settings(): Promise<ThemeSettings>;

  /** Flow 的订阅替代：通知监听者当前值与后续变更，返回退订函数。 */
  subscribe(listener: (value: ThemeSettings) => void): () => void;

  /** 上游 suspend fun update(transform: (ThemeSettings) -> ThemeSettings)：只落盘映射声明的 59 个键。 */
  update(transform: (value: ThemeSettings) => ThemeSettings): Promise<void>;
}
