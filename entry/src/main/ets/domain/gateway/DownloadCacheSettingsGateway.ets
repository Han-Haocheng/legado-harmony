import { DownloadCacheSettings } from '../model/settings/DownloadCacheSettings';

/**
 * DownloadCacheSettingsGateway —— 上游 domain/gateway/DownloadCacheSettings.kt（10 行）逐项复刻。
 *
 * 形态差异（本仓 settings 类 gateway 的统一映射）：
 *  - val currentSettings: X（同步属性）-> currentSettings(): Promise<X>；
 *  - val settings: Flow<X> -> settings(): Promise<X>（一次性快照，本端没有 Flow）；
 *  - suspend fun update(transform: (X) -> X) -> update(transform) : Promise<void>，
 *    transform 用 ArkTS 函数类型 (value: X) => X 表达，语义是「读旧值→给定新值」。
 */
export interface DownloadCacheSettingsGateway {
  /** 上游 val currentSettings: DownloadCacheSettings */
  currentSettings(): Promise<DownloadCacheSettings>;

  /** 上游 val settings: Flow<DownloadCacheSettings>（本端快照） */
  settings(): Promise<DownloadCacheSettings>;

  /** 上游 suspend fun update(transform: (DownloadCacheSettings) -> DownloadCacheSettings) */
  update(transform: (value: DownloadCacheSettings) => DownloadCacheSettings): Promise<void>;
}
