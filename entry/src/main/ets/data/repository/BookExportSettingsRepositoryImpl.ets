import { BookExportSettingsGateway } from '../../domain/gateway/BookExportSettingsGateway';
import { BookExportSettings } from '../../help/config/settings/BookExportSettings';
import { AppConfigStore } from '../../help/config/AppConfigStore';
import { ConfigPrefs, ConfigValue } from '../../help/config/ConfigPrefs';
import { BookExportSettingsRepository } from './BookExportSettingsRepository';

/**
 * BookExportSettingsRepositoryImpl —— 上游 data/repository/BookExportSettingsRepository.kt（59 行）的产品落地。
 * 契约：BookExportSettingsRepository.ets；设置面：help/config/AppConfigStore + BookExportSettings.read/toPrefMap。
 *
 * 1:1 口径：currentSettings / settings / update 三面与上游一致；上游 Preferences 扩展
 * `toBookExportSettings()`/`toPrefMap()` 在产品里已是 `BookExportSettings.read(prefs)`（help/config/settings），
 * 本类只做聚合，不再重复维护 11 个键。
 *
 * TODO(依赖缺口)：上游 `AppConfigStore.atomicUpdate(read, toPrefMap, transform)`（一次读改写 + 原子提交）
 *   已随 AppConfigStore.updateAndAwait 转写，update(transform) 直接走它。
 * TODO(依赖缺口)：`settings: Flow<BookExportSettings>` 的推送语义 → 本端 getter + subscribe 回调
 *   （每次读都是最新值；没有 distinctUntilChanged 的去重推送）。
 */
export class BookExportSettingsRepositoryImpl implements BookExportSettingsRepository, BookExportSettingsGateway {

  /** 上游 override val currentSettings: BookExportSettings */
  get currentSettings(): BookExportSettings {
    return BookExportSettings.read(AppConfigStore.preferences);
  }

  /** 上游 override val settings: Flow<BookExportSettings>（本端 getter 现算，见文件头 TODO） */
  get settings(): BookExportSettings {
    return this.currentSettings;
  }

  /** 上游 override suspend fun update(transform: (BookExportSettings) -> BookExportSettings) */
  async update(transform: (settings: BookExportSettings) => BookExportSettings): Promise<void> {
    // 上游 atomicUpdate(read, toPrefMap, transform)：基于生效快照读改写、只入队有变化的键、单次落盘
    await AppConfigStore.updateAndAwait<BookExportSettings>(
      (prefs: ConfigPrefs): BookExportSettings => BookExportSettings.read(prefs),
      (value: BookExportSettings): Map<string, ConfigValue> => value.toPrefMap(),
      transform
    );
  }

  /** 配置变化订阅（替代上游 StateFlow.collect；返回取消订阅函数） */
  subscribe(listener: () => void): () => void {
    return AppConfigStore.subscribe(listener);
  }
}
