/**
 * LocalPreferences —— 上游 data/local/preferences/LocalPreferences.kt 的文件级承载。
 *
 * 上游两个顶层声明：
 *  1. `val Context.localDataStore: DataStore<Preferences> by preferencesDataStore(name = "local_ui_status")`；
 *  2. `object LocalPreferencesKeys`（48 个 Preferences.Key），本端落点为 constant/LocalPreferenceKeys.ets。
 *
 * 本文件承载 (1) 的 B 档替身：
 *  - 鸿蒙端没有 AndroidX DataStore/Context 扩展，持久层统一为 AppConfigStore（底层 ConfigPrefStore 端口）；
 *  - 上游把 local_ui_status 的键迁移进 settings 后本地 UI 状态键与设置键同处一个键空间，本端同样只有一份
 *    统一存储，因此 DataStore 视图不新建第二个 Preferences 文件，只保留命名 + 快照读取；
 *  - `LocalDataStore.snapshot()` 对应上游 `localDataStore.data` 的一次性读取（Flow.first 的替身），
 *    `get(key)` 对应 `Preferences[key]` 的按 name 读取。
 *
 * 证据边界见 docs/known-deviations.md「data 层批 D3 四档登记」。
 */
import type { ConfigPrefs, ConfigValue } from '../../../help/config/ConfigPrefs';
import { rawPrefValue } from '../../../help/config/ConfigPrefs';

/** 上游 preferencesDataStore(name = "local_ui_status") 的存储名。 */
export const LOCAL_UI_STATUS_DATASTORE_NAME: string = 'local_ui_status';

export class LocalDataStore {
  readonly name: string = LOCAL_UI_STATUS_DATASTORE_NAME;
  private readonly prefs: ConfigPrefs;

  constructor(prefs: ConfigPrefs) {
    this.prefs = prefs;
  }

  /** 上游 `DataStore<Preferences>.data` 的一次性快照（Flow.first 替身）。 */
  snapshot(): ConfigPrefs {
    return this.prefs;
  }

  /** 上游 `Preferences[key]`：按 name 取原始值，缺失返回 undefined。 */
  get(key: string): ConfigValue | undefined {
    return rawPrefValue(this.prefs, key);
  }
}

/** 上游 `Context.localDataStore` 的替身入口：返回绑定当前生效快照的本地 UI 状态 DataStore 视图。 */
export function localDataStore(prefs: ConfigPrefs): LocalDataStore {
  return new LocalDataStore(prefs);
}
