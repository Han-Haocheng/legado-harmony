import { AppConfigStore } from '../../help/config/AppConfigStore';
import { ConfigValue } from '../../help/config/ConfigPrefs';
import { PreferKey } from '../../constant/PreferKey';
import { ReadAloudSettings } from '../../help/config/settings/ReadAloudSettings';

/**
 * 上游 data/repository/ReadAloudSettingsRepository.kt（237 行）—— 朗读设置的读写门面。
 *
 * 上游本体 90% 是两段映射：Preferences.toReadAloudSettings() 与 ReadAloudSettings.toPrefMap()。
 * 这两段在本端已落在 help/config/settings/ReadAloudSettings.ets 的 static read(prefs) / toPrefMap() 上
 * （逐键默认值与迁移逻辑都已核对过），所以本类只做「门面 + 两个批量写」：
 *   - currentSettings     → ReadAloudSettings.read(AppConfigStore.preferences)
 *   - update(transform)   → AppConfigStore.updateAndAwait(read, toPrefMap, transform)
 *                           （对应上游 AppConfigStore.atomicUpdate(read / toPrefMap / transform)）
 *   - putCapsulePosition  → 两个分量同批写入，避免只落一个导致胶囊跳位
 *   - setContentSplit     → 划分方式 + 标点集合 + 一次性迁移标记同批写入
 *
 * TODO(缺 Flow)：上游另有 override val settings: Flow<ReadAloudSettings> 与 val preferences（同一条流）。
 *   本端无 Flow，订阅语义由调用方负责（设置页每次进入重读 currentSettings）；接入时按端口形状补
 *   （getter + AppConfigStore.subscribe 回调，或 Promise 快照 + 变更通知）。
 * TODO(缺 domain/gateway/ReadAloudSettingsGateway)：本端 gateway 层只有 BookKnowledgeGateway.ets，故不写 implements。
 */
export class ReadAloudSettingsRepository {
  /** 上游 companion const val DEFAULT_INTERFACE_CLASSIC = "classic" */
  static readonly DEFAULT_INTERFACE_CLASSIC: string = 'classic';
  /** 上游 companion const val DEFAULT_INTERFACE_PLAYER = "player" */
  static readonly DEFAULT_INTERFACE_PLAYER: string = 'player';
  /** 上游 companion val AVAILABLE_INTERFACES = setOf(CLASSIC, PLAYER) */
  static readonly AVAILABLE_INTERFACES: Set<string> = new Set<string>([
    ReadAloudSettingsRepository.DEFAULT_INTERFACE_CLASSIC,
    ReadAloudSettingsRepository.DEFAULT_INTERFACE_PLAYER,
  ]);
  /** 一次性迁移标记：把旧的「按页朗读」布尔值搬进「内容划分方式」 */
  static readonly CONTENT_SPLIT_MIGRATION_KEY: string = 'readAloudContentSplitMigrated';

  /** 上游 override val currentSettings: ReadAloudSettings（纯内存读，主线程零 IO） */
  get currentSettings(): ReadAloudSettings {
    return ReadAloudSettings.read(AppConfigStore.preferences);
  }

  /** 上游 override suspend fun update(transform)：只落盘真正变化的键（diff 语义在 AppConfigStore 内） */
  async update(transform: (current: ReadAloudSettings) => ReadAloudSettings): Promise<void> {
    await AppConfigStore.updateAndAwait(
      (prefs) => ReadAloudSettings.read(prefs),
      (value: ReadAloudSettings) => value.toPrefMap(),
      transform,
    );
  }

  /** 上游 suspend fun putCapsulePosition(x, y)：悬浮胶囊位置，两个分量同批写入 */
  async putCapsulePosition(x: number, y: number): Promise<void> {
    const values: Map<string, ConfigValue> = new Map<string, ConfigValue>();
    // 上游 ReadAloudKeys.CapsuleOffsetX/Y 是文件内 private object 里写死的字面量键（不来自 PreferKey）
    values.set('read_aloud_capsule_offset_x', x);
    values.set('read_aloud_capsule_offset_y', y);
    await AppConfigStore.putAllAndAwait(values);
  }

  /**
   * 上游 suspend fun setContentSplit(mode, symbols)：划分方式 + 标点集合 + 迁移标记同批写入。
   * 三者必须同批：迁移标记要与划分方式一起落盘，否则旧版「按页朗读」开关会在下次读取时反过来覆盖用户刚选的划分方式。
   */
  async setContentSplit(mode: string, symbols: Set<string>): Promise<void> {
    const values: Map<string, ConfigValue> = new Map<string, ConfigValue>();
    values.set(PreferKey.readAloudContentSplitMode, mode);
    values.set(PreferKey.readAloudContentSplitSymbols, Array.from(symbols));
    values.set(ReadAloudSettingsRepository.CONTENT_SPLIT_MIGRATION_KEY, true);
    await AppConfigStore.putAllAndAwait(values);
  }
}
