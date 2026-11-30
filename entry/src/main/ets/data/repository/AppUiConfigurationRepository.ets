import { AppConfigStore } from '../../help/config/AppConfigStore';
import { AppShellSettings } from '../../help/config/settings/AppShellSettings';
import { CoverSettings } from '../../help/config/settings/CoverSettings';
import { ThemeSettings } from '../../help/config/settings/ThemeSettings';
import { AppUiConfiguration } from '../../help/config/settings/AppUiConfiguration';
import { AppUiConfigurationGateway } from '../../domain/gateway/AppUiConfigurationGateway';

/**
 * 应用级 UI 配置聚合仓储。上游：`app/src/main/java/io/legado/app/data/repository/AppUiConfigurationRepository.kt`（61 行）。
 *
 * 1:1 口径：类名、成员名（currentConfiguration / configuration / synchronizeSystemDarkTheme / toAppUiConfiguration）一致。
 * 形态差异：上游是 `StateFlow<AppUiConfiguration>`（combine 语言流 + Preferences 流 + 系统深色流）；
 * 本端设置层是 `AppConfigStore` 的整份快照（preferences + subscribe 回调），没有 Flow 通道，
 * 因此 configuration 改为「getter 现算 + subscribe 转发」：语义等价（每次读取都是最新组合值），
 * 但不再有 pushed 状态的缓存值，见下方 TODO 记录 StateFlow 差异。
 *
 * 语言来源：上游 Flow<String> → 本端注入 languageProvider 回调（装配点传 AppLocaleRepository.currentLanguage）；
 *   AppLocaleGateway 已落地，装配时也可直接接它的 subscribe 转发。
 */
export class AppUiConfigurationRepository implements AppUiConfigurationGateway {
  private readonly languageProvider: () => string;
  private systemDarkTheme: boolean;

  constructor(languageProvider: () => string, initialSystemDarkTheme: boolean = false) {
    this.languageProvider = languageProvider;
    this.systemDarkTheme = initialSystemDarkTheme;
  }

  /** 上游 override val currentConfiguration: AppUiConfiguration */
  get currentConfiguration(): AppUiConfiguration {
    return this.toAppUiConfiguration(this.languageProvider(), this.systemDarkTheme);
  }

  /** 上游 override val configuration: StateFlow<AppUiConfiguration>（本端为 getter 现算，见文件头说明） */
  get configuration(): AppUiConfiguration {
    return this.currentConfiguration;
  }

  /** 上游 override fun synchronizeSystemDarkTheme(isDarkTheme: Boolean) */
  async synchronizeSystemDarkTheme(isDarkTheme: boolean): Promise<void> {
    this.systemDarkTheme = isDarkTheme;
  }

  /** 配置变化订阅（替代上游 StateFlow.collect；返回取消订阅函数） */
  subscribe(listener: () => void): () => void {
    return AppConfigStore.subscribe(listener);
  }

  /** 上游 `Preferences.toAppUiConfiguration(language, isSystemDarkTheme)` */
  private toAppUiConfiguration(language: string, isSystemDarkTheme: boolean): AppUiConfiguration {
    const configuration = new AppUiConfiguration();
    configuration.language = language;
    configuration.appShell = AppShellSettings.read(AppConfigStore.preferences);
    configuration.theme = ThemeSettings.read(AppConfigStore.preferences);
    configuration.cover = CoverSettings.read(AppConfigStore.preferences);
    configuration.isSystemDarkTheme = isSystemDarkTheme;
    return configuration;
  }
}
