/**
 * 各设置实体的读写门面实例，对应上游 di/appModule.kt 里 XxxSettingsRepository 的
 * single<XxxSettingsGateway> { ... } 绑定 + domain/gateway/XxxSettingsGateway.currentSettings/update。
 *
 * 上游每个实体一个 Repository 类（读 buildXxx + 写 toPrefMap + 一堆 setXxx 便捷方法）。
 * 读写在实体类里（XxxSettings.read / toPrefMap），本文件只把它们装配成单例门面：
 *
 *   SettingsGateways.read.currentSettings             // 读
 *   SettingsGateways.read.update(cur => { ... })      // 写（对应上游 update { current -> current.copy(...) })
 *
 * 上游还有大量 setXxx 便捷方法（逐个键写），需要时直接 cfg.putXxx(PreferKey.key, value)，
 * 不必为每个 setter 生成一个方法：两者最终都走 AppConfigStore 的同一条写路径。
 */
import { ConfigGateway } from '../AppConfigStore';
import type { ConfigValue } from '../ConfigPrefs';
import { AppShellSettings } from './AppShellSettings';
import { BackupSettings } from './BackupSettings';
import { BookExportSettings } from './BookExportSettings';
import { BookshelfSettings } from './BookshelfSettings';
import { ChangeSourceSettings } from './ChangeSourceSettings';
import { CoverSettings } from './CoverSettings';
import { DownloadCacheSettings } from './DownloadCacheSettings';
import { HomepageSettings } from './HomepageSettings';
import { ImportBookSettings } from './ImportBookSettings';
import { LabSettings } from './LabSettings';
import { MangaSettings } from './MangaSettings';
import { OtherSettings } from './OtherSettings';
import { PrivateAccessSettings } from './PrivateAccessSettings';
import { ReadAloudSettings } from './ReadAloudSettings';
import { ReadSettings } from './ReadSettings';
import { ThemeSettings } from './ThemeSettings';
import { TranslationSettings } from './TranslationSettings';

export class SettingsGateways {
  static readonly appShell: ConfigGateway<AppShellSettings> =
    new ConfigGateway<AppShellSettings>(AppShellSettings.read,
      (value: AppShellSettings): Map<string, ConfigValue> => value.toPrefMap());

  static readonly theme: ConfigGateway<ThemeSettings> =
    new ConfigGateway<ThemeSettings>(ThemeSettings.read,
      (value: ThemeSettings): Map<string, ConfigValue> => value.toPrefMap());

  static readonly cover: ConfigGateway<CoverSettings> =
    new ConfigGateway<CoverSettings>(CoverSettings.read,
      (value: CoverSettings): Map<string, ConfigValue> => value.toPrefMap());

  static readonly bookshelf: ConfigGateway<BookshelfSettings> =
    new ConfigGateway<BookshelfSettings>(BookshelfSettings.read,
      (value: BookshelfSettings): Map<string, ConfigValue> => value.toPrefMap());

  static readonly read: ConfigGateway<ReadSettings> =
    new ConfigGateway<ReadSettings>(ReadSettings.read,
      (value: ReadSettings): Map<string, ConfigValue> => value.toPrefMap());

  static readonly readAloud: ConfigGateway<ReadAloudSettings> =
    new ConfigGateway<ReadAloudSettings>(ReadAloudSettings.read,
      (value: ReadAloudSettings): Map<string, ConfigValue> => value.toPrefMap());

  static readonly backup: ConfigGateway<BackupSettings> =
    new ConfigGateway<BackupSettings>(BackupSettings.read,
      (value: BackupSettings): Map<string, ConfigValue> => value.toPrefMap());

  static readonly downloadCache: ConfigGateway<DownloadCacheSettings> =
    new ConfigGateway<DownloadCacheSettings>(DownloadCacheSettings.read,
      (value: DownloadCacheSettings): Map<string, ConfigValue> => value.toPrefMap());

  static readonly other: ConfigGateway<OtherSettings> =
    new ConfigGateway<OtherSettings>(OtherSettings.read,
      (value: OtherSettings): Map<string, ConfigValue> => value.toPrefMap());

  static readonly manga: ConfigGateway<MangaSettings> =
    new ConfigGateway<MangaSettings>(MangaSettings.read,
      (value: MangaSettings): Map<string, ConfigValue> => value.toPrefMap());

  static readonly importBook: ConfigGateway<ImportBookSettings> =
    new ConfigGateway<ImportBookSettings>(ImportBookSettings.read,
      (value: ImportBookSettings): Map<string, ConfigValue> => value.toPrefMap());

  static readonly bookExport: ConfigGateway<BookExportSettings> =
    new ConfigGateway<BookExportSettings>(BookExportSettings.read,
      (value: BookExportSettings): Map<string, ConfigValue> => value.toPrefMap());

  static readonly changeSource: ConfigGateway<ChangeSourceSettings> =
    new ConfigGateway<ChangeSourceSettings>(ChangeSourceSettings.read,
      (value: ChangeSourceSettings): Map<string, ConfigValue> => value.toPrefMap());

  static readonly lab: ConfigGateway<LabSettings> =
    new ConfigGateway<LabSettings>(LabSettings.read,
      (value: LabSettings): Map<string, ConfigValue> => value.toPrefMap());

  static readonly translation: ConfigGateway<TranslationSettings> =
    new ConfigGateway<TranslationSettings>(TranslationSettings.read,
      (value: TranslationSettings): Map<string, ConfigValue> => value.toPrefMap());

  static readonly homepage: ConfigGateway<HomepageSettings> =
    new ConfigGateway<HomepageSettings>(HomepageSettings.read,
      (value: HomepageSettings): Map<string, ConfigValue> => value.toPrefMap());

  static readonly privateAccess: ConfigGateway<PrivateAccessSettings> =
    new ConfigGateway<PrivateAccessSettings>(PrivateAccessSettings.read,
      (value: PrivateAccessSettings): Map<string, ConfigValue> => value.toPrefMap());
}
