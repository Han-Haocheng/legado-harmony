import { MangaSettingsGateway } from '../../domain/gateway/MangaSettingsGateway';
import { MangaSettings } from '../../help/config/settings/MangaSettings';
import { AppConfigStore } from '../../help/config/AppConfigStore';
import { ConfigPrefs, ConfigValue } from '../../help/config/ConfigPrefs';

/**
 * 漫画设置仓储。上游：`app/src/main/java/io/legado/app/data/repository/MangaSettingsRepository.kt`（130 行，
 * 其中 90+ 行是 46 个键的 Preferences 扩展；映射已由 `MangaSettings.read(prefs)` / `toPrefMap()` 承载）。
 *
 * 1:1：三个面（当前值 / 快照 / 原子更新）与上游一致，本类只做聚合，不重复维护键表。
 * 形态差异：上游 `val currentSettings` + `Flow<MangaSettings>` → 本端两个 Promise 方法
 * （`currentSettings()` / `settings()`，网关签名如此）；Flow 无去重（上游有 distinctUntilChanged）。
 *
 * 写域说明：本文件只占 `data/repository/MangaSettingsRepository.ets` 一个路径；
 * `manga/` 子树（阅读器/翻译/OCR 等）归 tool-issue，本类不碰。
 */
export class MangaSettingsRepository implements MangaSettingsGateway {

  /** 上游 override val currentSettings: MangaSettings */
  async currentSettings(): Promise<MangaSettings> {
    return MangaSettings.read(AppConfigStore.preferences);
  }

  /** 上游 override val settings: Flow<MangaSettings>（本端一次性快照） */
  async settings(): Promise<MangaSettings> {
    return MangaSettings.read(AppConfigStore.preferences);
  }

  /** 上游 override suspend fun update(transform) */
  async update(transform: (value: MangaSettings) => MangaSettings): Promise<void> {
    // 上游 atomicUpdate(read, toPrefMap, transform)：读改写 + 只入队有变化的键 + 单次落盘
    await AppConfigStore.updateAndAwait<MangaSettings>(
      (prefs: ConfigPrefs): MangaSettings => MangaSettings.read(prefs),
      (value: MangaSettings): Map<string, ConfigValue> => value.toPrefMap(),
      transform
    );
  }

  /** Flow 的订阅替代：配置变化时回调最新设置；返回退订函数 */
  subscribe(listener: (value: MangaSettings) => void): () => void {
    return AppConfigStore.subscribe(() => {
      listener(MangaSettings.read(AppConfigStore.preferences));
    });
  }
}
