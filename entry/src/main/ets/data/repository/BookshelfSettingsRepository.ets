import { BookshelfSettingsGateway } from '../../domain/gateway/BookshelfSettingsGateway';
import { BookshelfSettings } from '../../help/config/settings/BookshelfSettings';
import { AppConfigStore } from '../../help/config/AppConfigStore';

/**
 * 书架设置仓储。上游：`app/src/main/java/io/legado/app/data/repository/BookshelfSettingsRepository.kt`（147 行，
 * 其中约 100 行是 30+ 个键的 Preferences 扩展；这些映射在产品里已由 `BookshelfSettings.read(prefs)` 承载）。
 *
 * 与 BookExportSettingsRepository 同口径：
 * TODO(依赖缺口)：AppConfigStore.atomicUpdate 未转写 → update(transform) 留 TODO 并抛错；
 * TODO(依赖缺口)：Flow<BookshelfSettings> → getter + subscribe（无 distinctUntilChanged）。
 */
export class BookshelfSettingsRepository implements BookshelfSettingsGateway {

  /** 上游 override val currentSettings: BookshelfSettings */
  get currentSettings(): BookshelfSettings {
    return BookshelfSettings.read(AppConfigStore.preferences);
  }

  /** 上游 override val settings: Flow<BookshelfSettings>（本端 getter 现算，见文件头 TODO） */
  get settings(): BookshelfSettings {
    return this.currentSettings;
  }

  /** 上游 override suspend fun update(transform: (BookshelfSettings) -> BookshelfSettings) */
  async update(transform: (settings: BookshelfSettings) => BookshelfSettings): Promise<void> {
    // TODO(依赖缺口)：AppConfigStore.atomicUpdate 尚未转写
    const next: BookshelfSettings = transform(this.currentSettings);
    throw new Error('BookshelfSettingsRepository.update: AppConfigStore.atomicUpdate 未转写');
  }

  /** 配置变化订阅（替代上游 StateFlow.collect；返回取消订阅函数） */
  subscribe(listener: () => void): () => void {
    return AppConfigStore.subscribe(listener);
  }
}
