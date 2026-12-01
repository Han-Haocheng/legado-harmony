import { AppUiConfiguration } from '../../help/config/settings/AppUiConfiguration';

/**
 * AppUiConfigurationGateway —— 上游 domain/gateway/AppUiConfigurationGateway.kt（11 行，3 个成员）逐项复刻。
 *
 * 形态差异（与 domain/gateway/BookExportSettingsGateway.ets 同构）：
 *  - val currentConfiguration: X -> readonly 属性（getter 现算）；
 *  - val configuration: StateFlow<X> -> readonly 属性 + subscribe(listener) 回调（替代上游 collect）；
 *  - fun synchronizeSystemDarkTheme(isDarkTheme: Boolean) -> Promise（与同批 gateway 的异步口径一致）。
 */
export interface AppUiConfigurationGateway {
  /** 上游 val currentConfiguration: AppUiConfiguration */
  readonly currentConfiguration: AppUiConfiguration;

  /** 上游 val configuration: StateFlow<AppUiConfiguration>（本端 getter + subscribe） */
  readonly configuration: AppUiConfiguration;

  /** 上游 fun synchronizeSystemDarkTheme(isDarkTheme: Boolean) */
  synchronizeSystemDarkTheme(isDarkTheme: boolean): Promise<void>;

  /** 配置变化订阅（替代上游 StateFlow.collect；返回取消订阅函数） */
  subscribe(listener: () => void): () => void;
}
