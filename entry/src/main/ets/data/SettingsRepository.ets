import { AppConfigStore } from '../help/config/AppConfigStore';
import { ConfigPrefStore, ConfigValue } from '../help/config/ConfigPrefs';
import { localDataStore } from './local/preferences/LocalPreferences';

/**
 * SettingsRepository —— 上游 data/repository/SettingsRepository.kt（175 行，17 个读写方法）逐项复刻。
 *
 * 上游这个类 = DataStore 实现 + 三个迁移器（LocalUiStatusMigration / mergeMissingLocalPreferences /
 * LocalUiStatusMigration.cleanUp）。本端保留的只有**设置读写方法面**：迁移器是 DataStore 时代的产物
 * （把本地 UI 状态从旧 DataStore 搬进 settings），鸿蒙端没有那段历史，迁移器不落地——
 * 上游 `context.localDataStore` 的 B 档替身落在 data/local/preferences/LocalPreferences.ets（统一快照视图，
 * 无独立 local_ui_status 文件）；键空间仍照抄上游：本地 UI 状态键在 constant/LocalPreferenceKeys.ets（48 个键），
 * 设置项键在 constant/PreferKey.ets，两者分属两个对象、不合并（上游就是两个 object）。
 *
 * 形态差异：
 *  - 上游 getXxx 返回 Flow<T>：本端没有 Flow，改为 Promise<T> 一次性快照（与全仓数据层同口径）；
 *    需要持续订阅的地方用 subscribe(listener)；
 *  - suspend fun putXxx / remove -> Promise<void>，写完即等落盘（对齐上游 edit 的语义）；
 *  - 上游 getPreference/updatePreference 的 Preferences.Key<T> 泛型对：本端键空间是 string、
 *    值类型由具体 getXxx/putXxx 决定，没有 Preferences.Key 这一层，故不保留这两个泛型方法；
 *  - 存储层不新造：写走 AppConfigStore（内存 overlay + 单次 edit 落盘），读走 AppConfigStore.preferences
 *    的生效快照，底层仍是 ConfigPrefStore（HelpConfig 那套 Preferences 端口）。
 */
export interface SettingsRepository {
  /** 上游 fun getString(key, defaultValue = ""): Flow<String> */
  getString(key: string, defaultValue?: string): Promise<string>;

  /** 上游 fun getInt(key, defaultValue = 0): Flow<Int> */
  getInt(key: string, defaultValue?: number): Promise<number>;

  /** 上游 fun getBoolean(key, defaultValue = false): Flow<Boolean> */
  getBoolean(key: string, defaultValue?: boolean): Promise<boolean>;

  /** 上游 fun getLong(key, defaultValue = 0L): Flow<Long> */
  getLong(key: string, defaultValue?: number): Promise<number>;

  /** 上游 fun getFloat(key, defaultValue = 0f): Flow<Float> */
  getFloat(key: string, defaultValue?: number): Promise<number>;

  /** 上游 fun getStringSet(key, defaultValue = emptySet()): Flow<Set<String>>（本端 string[]） */
  getStringSet(key: string, defaultValue?: string[]): Promise<string[]>;

  /** 上游 getXxx 的 Flow 替代：值变化时通知，返回退订函数 */
  subscribe(listener: () => void): () => void;

  /** 上游 suspend fun putString(key, value) */
  putString(key: string, value: string): Promise<void>;

  /** 上游 suspend fun putStrings(values: Map<String, String>)：整批一次落盘 */
  putStrings(values: Map<string, string>): Promise<void>;

  /** 上游 suspend fun putInt(key, value) */
  putInt(key: string, value: number): Promise<void>;

  /** 上游 suspend fun putBoolean(key, value) */
  putBoolean(key: string, value: boolean): Promise<void>;

  /** 上游 suspend fun putLong(key, value: Long) */
  putLong(key: string, value: number): Promise<void>;

  /** 上游 suspend fun putFloat(key, value: Float) */
  putFloat(key: string, value: number): Promise<void>;

  /** 上游 suspend fun putStringSet(key, value: Set<String>)（本端 string[]） */
  putStringSet(key: string, value: string[]): Promise<void>;

  /** 上游 suspend fun remove(key: String) */
  remove(key: string): Promise<void>;
}

/**
 * AppConfigStore 上的实现：读走生效快照（内存 overlay 叠加落盘态），写走 AppConfigStore 的
 * 排队写入并等待落盘——与上游 DataStore「写完即可被读到、且已持久化」的语义一致。
 *
 * 构造参数仍是 ConfigPrefStore：AppConfigStore 需要它做 init（loadAll）。若 AppConfigStore 尚未初始化，
 * 本类会先用它补一次 init，避免上层因为初始化顺序而读到空设置。
 */
export class ConfigPrefSettingsRepository implements SettingsRepository {
  private readonly store: ConfigPrefStore;

  constructor(store: ConfigPrefStore) {
    this.store = store;
  }

  private async ready(): Promise<void> {
    if (!AppConfigStore.initialized) {
      await AppConfigStore.init(this.store);
    }
  }

  private rawValue(key: string): ConfigValue | undefined {
    return localDataStore(AppConfigStore.preferences).get(key);
  }

  async getString(key: string, defaultValue: string = ''): Promise<string> {
    await this.ready();
    const raw: ConfigValue | undefined = this.rawValue(key);
    return typeof raw === 'string' ? raw : defaultValue;
  }

  async getInt(key: string, defaultValue: number = 0): Promise<number> {
    await this.ready();
    const raw: ConfigValue | undefined = this.rawValue(key);
    return typeof raw === 'number' ? Math.trunc(raw) : defaultValue;
  }

  async getBoolean(key: string, defaultValue: boolean = false): Promise<boolean> {
    await this.ready();
    const raw: ConfigValue | undefined = this.rawValue(key);
    return typeof raw === 'boolean' ? raw : defaultValue;
  }

  async getLong(key: string, defaultValue: number = 0): Promise<number> {
    await this.ready();
    const raw: ConfigValue | undefined = this.rawValue(key);
    return typeof raw === 'number' ? Math.trunc(raw) : defaultValue;
  }

  async getFloat(key: string, defaultValue: number = 0): Promise<number> {
    await this.ready();
    const raw: ConfigValue | undefined = this.rawValue(key);
    return typeof raw === 'number' ? raw : defaultValue;
  }

  async getStringSet(key: string, defaultValue: string[] = []): Promise<string[]> {
    await this.ready();
    const raw: ConfigValue | undefined = this.rawValue(key);
    return Array.isArray(raw) ? raw as string[] : defaultValue;
  }

  subscribe(listener: () => void): () => void {
    return AppConfigStore.subscribe(listener);
  }

  async putString(key: string, value: string): Promise<void> {
    await this.ready();
    AppConfigStore.putString(key, value);
    await AppConfigStore.awaitPendingWrites();
  }

  async putStrings(values: Map<string, string>): Promise<void> {
    await this.ready();
    const batch: Map<string, ConfigValue> = new Map<string, ConfigValue>();
    values.forEach((value: string, key: string) => {
      batch.set(key, value);
    });
    await AppConfigStore.putAllAndAwait(batch);
  }

  async putInt(key: string, value: number): Promise<void> {
    await this.ready();
    AppConfigStore.putInt(key, value);
    await AppConfigStore.awaitPendingWrites();
  }

  async putBoolean(key: string, value: boolean): Promise<void> {
    await this.ready();
    AppConfigStore.putBoolean(key, value);
    await AppConfigStore.awaitPendingWrites();
  }

  async putLong(key: string, value: number): Promise<void> {
    await this.ready();
    AppConfigStore.putLong(key, value);
    await AppConfigStore.awaitPendingWrites();
  }

  async putFloat(key: string, value: number): Promise<void> {
    await this.ready();
    AppConfigStore.putFloat(key, value);
    await AppConfigStore.awaitPendingWrites();
  }

  async putStringSet(key: string, value: string[]): Promise<void> {
    await this.ready();
    AppConfigStore.putStringSet(key, value);
    await AppConfigStore.awaitPendingWrites();
  }

  async remove(key: string): Promise<void> {
    await this.ready();
    AppConfigStore.remove(key);
    await AppConfigStore.awaitPendingWrites();
  }
}
