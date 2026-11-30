import { ImportBookSettingsGateway } from '../../domain/gateway/ImportBookSettingsGateway';
import { ImportBookSettings } from '../../help/config/settings/ImportBookSettings';
import { AppConfigStore } from '../../help/config/AppConfigStore';

/**
 * 导入书设置仓储。上游：`app/src/main/java/io/legado/app/data/repository/ImportBookSettingsRepository.kt`（44 行）。
 *
 * 1:1：4 个键（importBookPath / bookImportFileName / localBookImportSort / remoteServerId）与默认值
 * 由产品 `ImportBookSettings.read(prefs)` 承载，本类不重复维护键表。
 * TODO(依赖缺口)：`AppConfigStore.atomicUpdate` 未转写 → update(transform) 抛「未转写」错误（不写假成功）；
 * 与 BookExport/Bookshelf/ChangeSource 三个设置仓储同一口径。
 */
export class ImportBookSettingsRepository implements ImportBookSettingsGateway {

  /** 上游 override val currentSettings */
  get currentSettings(): ImportBookSettings {
    return ImportBookSettings.read(AppConfigStore.preferences);
  }

  /** 上游 override suspend fun update(transform) */
  async update(transform: (settings: ImportBookSettings) => ImportBookSettings): Promise<void> {
    // TODO(依赖缺口)：AppConfigStore.atomicUpdate 尚未转写
    const next: ImportBookSettings = transform(this.currentSettings);
    throw new Error('ImportBookSettingsRepository.update: AppConfigStore.atomicUpdate 未转写');
  }

  subscribe(listener: () => void): () => void {
    return AppConfigStore.subscribe(listener);
  }
}
