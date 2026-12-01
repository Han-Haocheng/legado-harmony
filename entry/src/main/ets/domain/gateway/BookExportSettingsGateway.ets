import { BookExportSettings } from '../../help/config/settings/BookExportSettings';

/**
 * 逐项取自上游 `domain/gateway/BookExportSettingsGateway.kt`（8 行）。
 * 差异：上游 `Flow<BookExportSettings>` → 本端「getter 现算 + subscribe 回调」；
 * `update(transform)` 的原子写窗口（上游 atomicUpdate）暂未转写，见实现类 TODO。
 */
export interface BookExportSettingsGateway {
  readonly currentSettings: BookExportSettings;

  readonly settings: BookExportSettings;

  update(transform: (settings: BookExportSettings) => BookExportSettings): Promise<void>;

  /** 配置变化订阅（替代上游 StateFlow.collect；返回取消订阅函数） */
  subscribe(listener: () => void): () => void;
}
