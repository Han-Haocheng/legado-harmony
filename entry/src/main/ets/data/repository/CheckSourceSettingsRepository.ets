import { CheckSourceSettings, CheckSourceSettingsGateway } from '../../domain/gateway/CheckSourceSettingsGateway';
import { AppConfigStore } from '../../help/config/AppConfigStore';
import { ConfigValue } from '../../help/config/ConfigPrefs';
import { LocalPreferenceKeys } from '../../constant/LocalPreferenceKeys';

/**
 * 书源检测设置仓储。上游：`app/src/main/java/io/legado/app/data/repository/CheckSourceSettingsRepository.kt`（44 行）。
 *
 * 1:1 口径：currentSettings / settings / update 三面一致；6 个键与默认值逐条对齐
 * （CHECK_SOURCE_TIMEOUT 180000 / SEARCH,DISCOVERY,INFO,CATEGORY,CONTENT 全 true）。
 * 差异：Flow → getter 现算；`putAllAndAwait(map)` → 逐键 putLong/putBoolean（产品 AppConfigStore 无批量写）。
 */
export class CheckSourceSettingsRepository implements CheckSourceSettingsGateway {

  /** 上游 override val currentSettings: CheckSourceSettings */
  get currentSettings(): CheckSourceSettings {
    return CheckSourceSettingsRepository.readSettings();
  }

  /** 上游 override val settings: Flow<CheckSourceSettings>（本端 getter 现算） */
  get settings(): CheckSourceSettings {
    return this.currentSettings;
  }

  /** 上游 override suspend fun update(settings: CheckSourceSettings) */
  async update(settings: CheckSourceSettings): Promise<void> {
    if (!(settings.timeoutMillis > 0)) {
      throw new Error('check source timeout must be positive');
    }
    if (!settings.checkSearch && !settings.checkDiscovery) {
      throw new Error('either search or discovery check must be enabled');
    }
    // 上游 putAllAndAwait(mapOf(...))：6 个键整批一次落盘
    const values: Map<string, ConfigValue> = new Map<string, ConfigValue>();
    values.set(LocalPreferenceKeys.CHECK_SOURCE_TIMEOUT, settings.timeoutMillis);
    values.set(LocalPreferenceKeys.CHECK_SOURCE_SEARCH, settings.checkSearch);
    values.set(LocalPreferenceKeys.CHECK_SOURCE_DISCOVERY, settings.checkDiscovery);
    values.set(LocalPreferenceKeys.CHECK_SOURCE_INFO, settings.checkInfo);
    values.set(LocalPreferenceKeys.CHECK_SOURCE_CATEGORY, settings.checkCategory);
    values.set(LocalPreferenceKeys.CHECK_SOURCE_CONTENT, settings.checkContent);
    await AppConfigStore.putAllAndAwait(values);
  }

  /** 上游 private fun Preferences.toSettings() */
  private static readSettings(): CheckSourceSettings {
    const settings = new CheckSourceSettings();
    settings.timeoutMillis = CheckSourceSettingsRepository.readLong(LocalPreferenceKeys.CHECK_SOURCE_TIMEOUT, 180000);
    settings.checkSearch = CheckSourceSettingsRepository.readBoolean(LocalPreferenceKeys.CHECK_SOURCE_SEARCH, true);
    settings.checkDiscovery = CheckSourceSettingsRepository.readBoolean(LocalPreferenceKeys.CHECK_SOURCE_DISCOVERY, true);
    settings.checkInfo = CheckSourceSettingsRepository.readBoolean(LocalPreferenceKeys.CHECK_SOURCE_INFO, true);
    settings.checkCategory = CheckSourceSettingsRepository.readBoolean(LocalPreferenceKeys.CHECK_SOURCE_CATEGORY, true);
    settings.checkContent = CheckSourceSettingsRepository.readBoolean(LocalPreferenceKeys.CHECK_SOURCE_CONTENT, true);
    return settings;
  }

  private static readLong(key: string, fallback: number): number {
    const value: ConfigValue | undefined = AppConfigStore.preferences.get(key);
    return typeof value === 'number' ? value : fallback;
  }

  private static readBoolean(key: string, fallback: boolean): boolean {
    const value: ConfigValue | undefined = AppConfigStore.preferences.get(key);
    return typeof value === 'boolean' ? value : fallback;
  }
}
