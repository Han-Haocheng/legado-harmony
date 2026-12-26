import { ChangeSourceSettingsGateway } from '../../domain/gateway/ChangeSourceSettingsGateway';
import { ChangeSourceSettings } from '../../help/config/settings/ChangeSourceSettings';
import { ChangeSourceMigrationOptions } from '../../domain/model/ChangeSourceMigrationOptions';
import { AppConfigStore } from '../../help/config/AppConfigStore';
import { ConfigPrefs, ConfigValue } from '../../help/config/ConfigPrefs';
import { LocalPreferenceKeys } from '../../constant/LocalPreferenceKeys';

/**
 * 换源设置仓储。上游：`app/src/main/java/io/legado/app/data/repository/ChangeSourceSettingsRepository.kt`（90 行）。
 *
 * 1:1 口径：读（5 个搜索/加载开关）+ 迁移选项（9 个开关）的键与默认值逐条对齐：
 *   searchScope ""、checkAuthor/loadInfo/loadToc/loadWordCount 全 false；
 *   migrateChapters..migrateReadConfig 全 true、deleteDownloadedChapters false。
 * 形态：按产品 `ChangeSourceSettingsGateway`（已有文件）的签名实现——currentSettings()/settings()
 *   返回 Promise 快照、subscribe(listener) 通知、update(transform) 待 atomicUpdate。
 * 注：update(transform) 走 AppConfigStore.updateAndAwait；setMigrationOptions 走 putAllAndAwait（整批一次落盘）。
 * TODO(实现差异)：上游 `putAll(map)` 批量写 → 本端 9 次 putBoolean / putString 逐键写（键同上游常量）。
 */
export class ChangeSourceSettingsRepository implements ChangeSourceSettingsGateway {
  private static readonly KEY_MIGRATE_CHAPTERS: string = 'migrateChapters';
  private static readonly KEY_MIGRATE_READING_PROGRESS: string = 'migrateReadingProgress';
  private static readonly KEY_MIGRATE_GROUP: string = 'migrateGroup';
  private static readonly KEY_MIGRATE_COVER: string = 'migrateCover';
  private static readonly KEY_MIGRATE_CATEGORY: string = 'migrateCategory';
  private static readonly KEY_MIGRATE_REMARK: string = 'migrateRemark';
  private static readonly KEY_MIGRATE_AUTHOR: string = 'migrateAuthor';
  private static readonly KEY_MIGRATE_READ_CONFIG: string = 'migrateReadConfig';
  private static readonly KEY_DELETE_DOWNLOADED_CHAPTERS: string = 'deleteDownloadedChapters';

  /** 上游 override val currentSettings: ChangeSourceSettings */
  async currentSettings(): Promise<ChangeSourceSettings> {
    return ChangeSourceSettings.read(AppConfigStore.preferences);
  }

  /** 上游 override val settings: Flow<ChangeSourceSettings>（本端一次性快照） */
  async settings(): Promise<ChangeSourceSettings> {
    return await this.currentSettings();
  }

  /** Flow 的订阅替代：立即推一次当前值，之后配置变化再推；返回退订函数 */
  subscribe(listener: (value: ChangeSourceSettings) => void): () => void {
    listener(ChangeSourceSettings.read(AppConfigStore.preferences));
    return AppConfigStore.subscribe(() => {
      listener(ChangeSourceSettings.read(AppConfigStore.preferences));
    });
  }

  /** 上游 override suspend fun update(transform: (ChangeSourceSettings) -> ChangeSourceSettings) */
  async update(transform: (value: ChangeSourceSettings) => ChangeSourceSettings): Promise<void> {
    // 上游 atomicUpdate(read, toPrefMap, transform)
    await AppConfigStore.updateAndAwait<ChangeSourceSettings>(
      (prefs: ConfigPrefs): ChangeSourceSettings => ChangeSourceSettings.read(prefs),
      (value: ChangeSourceSettings): Map<string, ConfigValue> => value.toPrefMap(),
      transform
    );
  }

  /** 上游 override suspend fun setMigrationOptions(options: ChangeSourceMigrationOptions) */
  async setMigrationOptions(options: ChangeSourceMigrationOptions): Promise<void> {
    // 上游 putAll(mapOf(...))：整批一次落盘（不是逐键写），与 9 个开关同表
    const values: Map<string, ConfigValue> = new Map<string, ConfigValue>();
    values.set(ChangeSourceSettingsRepository.KEY_MIGRATE_CHAPTERS, options.migrateChapters);
    values.set(ChangeSourceSettingsRepository.KEY_MIGRATE_READING_PROGRESS, options.migrateReadingProgress);
    values.set(ChangeSourceSettingsRepository.KEY_MIGRATE_GROUP, options.migrateGroup);
    values.set(ChangeSourceSettingsRepository.KEY_MIGRATE_COVER, options.migrateCover);
    values.set(ChangeSourceSettingsRepository.KEY_MIGRATE_CATEGORY, options.migrateCategory);
    values.set(ChangeSourceSettingsRepository.KEY_MIGRATE_REMARK, options.migrateRemark);
    values.set(ChangeSourceSettingsRepository.KEY_MIGRATE_AUTHOR, options.migrateAuthor);
    values.set(ChangeSourceSettingsRepository.KEY_MIGRATE_READ_CONFIG, options.migrateReadConfig);
    values.set(ChangeSourceSettingsRepository.KEY_DELETE_DOWNLOADED_CHAPTERS, options.deleteDownloadedChapters);
    await AppConfigStore.putAllAndAwait(values);
  }
}
