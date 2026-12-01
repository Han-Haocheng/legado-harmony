import { ImportBookSettingsGateway } from '../../domain/gateway/ImportBookSettingsGateway';
import { ImportBookSettings } from '../../help/config/settings/ImportBookSettings';
import { AppConfigStore } from '../../help/config/AppConfigStore';
import { ConfigPrefs, ConfigValue } from '../../help/config/ConfigPrefs';

/**
 * 导入书设置仓储。上游：`app/src/main/java/io/legado/app/data/repository/ImportBookSettingsRepository.kt`（44 行）。
 *
 * 1:1：4 个键（importBookPath / bookImportFileName / localBookImportSort / remoteServerId）与默认值
 * 由产品 `ImportBookSettings.read(prefs)` 承载，本类不重复维护键表。
 * 注：update(transform) 走 AppConfigStore.updateAndAwait（原子读改写，只写有变化的键），
 * 与 BookExport/Bookshelf/ChangeSource 三个设置仓储同一口径。
 */
export class ImportBookSettingsRepository implements ImportBookSettingsGateway {

  /** 上游 override val currentSettings */
  get currentSettings(): ImportBookSettings {
    return ImportBookSettings.read(AppConfigStore.preferences);
  }

  /** 上游 override val settings: Flow<ImportBookSettings>（本端 getter 现算，与 currentSettings 同值） */
  get settings(): ImportBookSettings {
    return this.currentSettings;
  }

  /** 上游 override suspend fun update(transform) */
  async update(transform: (settings: ImportBookSettings) => ImportBookSettings): Promise<void> {
    // 上游 atomicUpdate(read, toPrefMap, transform)：基于生效快照读改写、只入队有变化的键、单次落盘
    await AppConfigStore.updateAndAwait<ImportBookSettings>(
      (prefs: ConfigPrefs): ImportBookSettings => ImportBookSettings.read(prefs),
      (value: ImportBookSettings): Map<string, ConfigValue> => value.toPrefMap(),
      transform
    );
  }

  subscribe(listener: () => void): () => void {
    return AppConfigStore.subscribe(listener);
  }
}
