/**
 * 特性设置仓储族。上游：app/src/main/java/io/legado/app/data/repository/FeatureSettingsRepositories.kt（604 行，8 个类）。
 *
 * 上游 604 行里的大头是 12 个扩展函数（Preferences.toXSettings / XSettings.toPrefMap，共 179 处 compatDs* 调用），
 * 这些在产品里已经落在 help/config/settings/*Settings.ets 的 static read(prefs) 与 toPrefMap() 上（8/8 实测存在），
 * 所以本文件只保留上游的 8 个仓储类本体：每个类 = currentSettings / settings / subscribe / update，全部委托，无字段搬运。
 *
 * 形态映射（按 domain/gateway 的两种接口形态逐个落）：
 *  A 类（AppShell / Theme / Cover / Other）：currentSettings(): Promise / settings(): Promise / subscribe((value) => void) / update
 *  B 类（DownloadCache / Lab / Translation / Backup）：readonly currentSettings / readonly settings / subscribe(() => void) / update
 *  上游 atomicUpdate           -> AppConfigStore.update(...)（同步入队，不等待落盘）
 *  上游 atomicUpdateAndAwait   -> AppConfigStore.updateAndAwait(...)（等待落盘）
 *  逐个类按上游正文判定：DownloadCache / Other 用 AndAwait，其余 6 个用 atomicUpdate。
 *
 * 写入侧行为差异（平台原因）：上游 atomicUpdate 是 suspend、在调用方协程里完成内存更新；本端 update 是同步方法
 * （入队后立即返回），故 support.ets 里的 async update 在 memory 更新完成后即 resolve，落盘仍由 SettingsWriter 后台完成。
 * 这与上游「await 的是更新、不是落盘」一致；需要落盘确认的调用方走 updateAndAwait（对应上游 atomicUpdateAndAwait）。
 */
import { AppConfigStore } from '../../help/config/AppConfigStore';
import { AppShellSettings } from '../../help/config/settings/AppShellSettings';
import { ThemeSettings } from '../../help/config/settings/ThemeSettings';
import { CoverSettings } from '../../help/config/settings/CoverSettings';
import { OtherSettings } from '../../help/config/settings/OtherSettings';
import { LabSettings } from '../../help/config/settings/LabSettings';
import { TranslationSettings } from '../../help/config/settings/TranslationSettings';
import { BackupSettings } from '../../help/config/settings/BackupSettings';
import { DownloadCacheSettings } from '../../help/config/settings/DownloadCacheSettings';
import { AppShellSettingsGateway } from '../../domain/gateway/AppShellSettingsGateway';
import { ThemeSettingsGateway } from '../../domain/gateway/ThemeSettingsGateway';
import { CoverSettingsGateway } from '../../domain/gateway/CoverSettingsGateway';
import { OtherSettingsGateway } from '../../domain/gateway/OtherSettingsGateway';
import { LabSettingsGateway } from '../../domain/gateway/LabSettingsGateway';
import { TranslationSettingsGateway } from '../../domain/gateway/TranslationSettingsGateway';
import { BackupSettingsGateway } from '../../domain/gateway/BackupSettingsGateway';
import { DownloadCacheSettingsGateway } from '../../domain/gateway/DownloadCacheSettingsGateway';

export class AppShellSettingsRepository implements AppShellSettingsGateway {
  async currentSettings(): Promise<AppShellSettings> {
    return AppShellSettings.read(AppConfigStore.preferences);
  }

  async settings(): Promise<AppShellSettings> {
    return AppShellSettings.read(AppConfigStore.preferences);
  }

  subscribe(listener: (value: AppShellSettings) => void): () => void {
    return AppConfigStore.subscribe(() => listener(AppShellSettings.read(AppConfigStore.preferences)));
  }

  async update(transform: (settings: AppShellSettings) => AppShellSettings): Promise<void> {
    AppConfigStore.update<AppShellSettings>(AppShellSettings.read,
      (value: AppShellSettings) => value.toPrefMap(), transform);
  }
}

export class ThemeSettingsRepository implements ThemeSettingsGateway {
  async currentSettings(): Promise<ThemeSettings> {
    return ThemeSettings.read(AppConfigStore.preferences);
  }

  async settings(): Promise<ThemeSettings> {
    return ThemeSettings.read(AppConfigStore.preferences);
  }

  subscribe(listener: (value: ThemeSettings) => void): () => void {
    return AppConfigStore.subscribe(() => listener(ThemeSettings.read(AppConfigStore.preferences)));
  }

  async update(transform: (settings: ThemeSettings) => ThemeSettings): Promise<void> {
    // 上游这里用 ThemeSettings.toGatewayPrefMap（72 条）；产品 ThemeSettings.toPrefMap() 与它键/值表达式 72:72 全等（已对拍），故直接复用
    AppConfigStore.update<ThemeSettings>(ThemeSettings.read,
      (value: ThemeSettings) => value.toPrefMap(), transform);
  }
}

export class CoverSettingsRepository implements CoverSettingsGateway {
  async currentSettings(): Promise<CoverSettings> {
    return CoverSettings.read(AppConfigStore.preferences);
  }

  async settings(): Promise<CoverSettings> {
    return CoverSettings.read(AppConfigStore.preferences);
  }

  subscribe(listener: (value: CoverSettings) => void): () => void {
    return AppConfigStore.subscribe(() => listener(CoverSettings.read(AppConfigStore.preferences)));
  }

  async update(transform: (settings: CoverSettings) => CoverSettings): Promise<void> {
    AppConfigStore.update<CoverSettings>(CoverSettings.read,
      (value: CoverSettings) => value.toPrefMap(), transform);
  }
}

export class OtherSettingsRepository implements OtherSettingsGateway {
  async currentSettings(): Promise<OtherSettings> {
    return OtherSettings.read(AppConfigStore.preferences);
  }

  async settings(): Promise<OtherSettings> {
    return OtherSettings.read(AppConfigStore.preferences);
  }

  subscribe(listener: (value: OtherSettings) => void): () => void {
    return AppConfigStore.subscribe(() => listener(OtherSettings.read(AppConfigStore.preferences)));
  }

  async update(transform: (settings: OtherSettings) => OtherSettings): Promise<void> {
    await AppConfigStore.updateAndAwait<OtherSettings>(OtherSettings.read,
      (value: OtherSettings) => value.toPrefMap(), transform);
  }
}

export class DownloadCacheSettingsRepository implements DownloadCacheSettingsGateway {
  /** 上游 override val currentSettings: DownloadCacheSettings（getter 现算，不缓存） */
  get currentSettings(): DownloadCacheSettings {
    return DownloadCacheSettings.read(AppConfigStore.preferences);
  }

  /** 上游 override val settings: Flow<DownloadCacheSettings> → 本端快照 + subscribe（B 类网关口径） */
  get settings(): DownloadCacheSettings {
    return DownloadCacheSettings.read(AppConfigStore.preferences);
  }

  /** 上游 Flow.collect 的替代：变化通知（不携带值，订阅方自己取 currentSettings） */
  subscribe(listener: () => void): () => void {
    return AppConfigStore.subscribe(listener);
  }

  async update(transform: (settings: DownloadCacheSettings) => DownloadCacheSettings): Promise<void> {
    await AppConfigStore.updateAndAwait<DownloadCacheSettings>(DownloadCacheSettings.read,
      (value: DownloadCacheSettings) => value.toPrefMap(), transform);
  }
}

export class LabSettingsRepository implements LabSettingsGateway {
  /** 上游 override val currentSettings: LabSettings（getter 现算，不缓存） */
  get currentSettings(): LabSettings {
    return LabSettings.read(AppConfigStore.preferences);
  }

  /** 上游 override val settings: Flow<LabSettings> → 本端快照 + subscribe（B 类网关口径） */
  get settings(): LabSettings {
    return LabSettings.read(AppConfigStore.preferences);
  }

  /** 上游 Flow.collect 的替代：变化通知（不携带值，订阅方自己取 currentSettings） */
  subscribe(listener: () => void): () => void {
    return AppConfigStore.subscribe(listener);
  }

  async update(transform: (settings: LabSettings) => LabSettings): Promise<void> {
    AppConfigStore.update<LabSettings>(LabSettings.read,
      (value: LabSettings) => value.toPrefMap(), transform);
  }
}

export class TranslationSettingsRepository implements TranslationSettingsGateway {
  /** 上游 override val currentSettings: TranslationSettings（getter 现算，不缓存） */
  get currentSettings(): TranslationSettings {
    return TranslationSettings.read(AppConfigStore.preferences);
  }

  /** 上游 override val settings: Flow<TranslationSettings> → 本端快照 + subscribe（B 类网关口径） */
  get settings(): TranslationSettings {
    return TranslationSettings.read(AppConfigStore.preferences);
  }

  /** 上游 Flow.collect 的替代：变化通知（不携带值，订阅方自己取 currentSettings） */
  subscribe(listener: () => void): () => void {
    return AppConfigStore.subscribe(listener);
  }

  async update(transform: (settings: TranslationSettings) => TranslationSettings): Promise<void> {
    AppConfigStore.update<TranslationSettings>(TranslationSettings.read,
      (value: TranslationSettings) => value.toPrefMap(), transform);
  }
}

export class BackupSettingsRepository implements BackupSettingsGateway {
  /** 上游 override val currentSettings: BackupSettings（getter 现算，不缓存） */
  get currentSettings(): BackupSettings {
    return BackupSettings.read(AppConfigStore.preferences);
  }

  /** 上游 override val settings: Flow<BackupSettings> → 本端快照 + subscribe（B 类网关口径） */
  get settings(): BackupSettings {
    return BackupSettings.read(AppConfigStore.preferences);
  }

  /** 上游 Flow.collect 的替代：变化通知（不携带值，订阅方自己取 currentSettings） */
  subscribe(listener: () => void): () => void {
    return AppConfigStore.subscribe(listener);
  }

  async update(transform: (settings: BackupSettings) => BackupSettings): Promise<void> {
    AppConfigStore.update<BackupSettings>(BackupSettings.read,
      (value: BackupSettings) => value.toPrefMap(), transform);
  }
}
