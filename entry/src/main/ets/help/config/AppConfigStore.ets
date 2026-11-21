/**
 * "settings" 存储的进程内内存快照层，转写上游 help/config/AppConfigStore.kt（304 行）
 * 与其中的 PendingOverlayCore 状态机。
 *
 * 上游三个职责，这里一一对应：
 * 1. snapshot：init() 时同步载入一次（对应上游 runBlocking first()），之后由写入成功回灌推进；
 * 2. pending overlay：写入先进内存立即对读侧生效，异步串行落盘，落盘确认后移除，
 *    保证"写后立即读"永远读到新值，回灌携带旧状态也不会闪烁；
 * 3. observe：订阅变化，代替 SharedPreferences 的 OnSharedPreferenceChangedListener
 *    （上游是 Flow，鸿蒙端用回调列表；UI 侧自行转 @State）。
 *
 * 不变式（与上游一致）：preferences = snapshot 叠加所有 pending 写入，pending 中的值永远优先；
 * pending 条目要等到"该 key 的落盘值已等于写入目标值"时才移除，避免读值短暂回滚。
 *
 * 平台差异：上游 DataStore 有真实的变化流（collector 回灌），鸿蒙端的持久化端口只有
 * loadAll / persist。这里在 persist 成功之后把写入值合并进 snapshot 再摘 overlay，
 * 与"collector 回灌到含新值的状态"等价（都是"已落盘且可见"），因此读值同样不会回退。
 *
 * 约束：读 API 是纯内存查找（主线程零 IO）；大 value（长 JSON、图片路径列表）不要写进
 * settings（上游同款约束）。
 */
import { Logger } from '../../utils/AppLog';
import {
  ConfigPrefStore,
  ConfigPrefs,
  ConfigSnapshot,
  ConfigValue,
} from './ConfigPrefs';
import { SettingsWriter } from './SettingsWriter';

/** 一次待落盘的写入。value 为 null 表示移除该键。 */
class PendingWrite {
  readonly value: ConfigValue;

  constructor(value: ConfigValue) {
    this.value = value;
  }
}

/** 上游 same-value 判定：Kotlin 的 != 对 Set 是元素比较，这里对数组做同样处理。 */
function configValueEquals(left: ConfigValue | undefined, right: ConfigValue | undefined): boolean {
  if (left === undefined || left === null) {
    return right === undefined || right === null;
  }
  if (right === undefined || right === null) {
    return false;
  }
  if (Array.isArray(left) && Array.isArray(right)) {
    const a: string[] = left as string[];
    const b: string[] = right as string[];
    if (a.length !== b.length) {
      return false;
    }
    for (let i: number = 0; i < a.length; i++) {
      if (a[i] !== b[i]) {
        return false;
      }
    }
    return true;
  }
  return left === right;
}

/** 上游 PendingOverlayCore 的鸿蒙实现（与 Android / DataStore 解耦，便于单测）。 */
class PendingOverlayCore {
  private snapshot: Map<string, ConfigValue>;
  private readonly pending: Map<string, PendingWrite> = new Map<string, PendingWrite>();
  private preferencesSnapshot: ConfigSnapshot;
  private readonly listeners: Array<() => void> = [];
  private readonly store: ConfigPrefStore;

  constructor(initial: Map<string, ConfigValue>, store: ConfigPrefStore) {
    this.snapshot = initial;
    this.store = store;
    this.preferencesSnapshot = new ConfigSnapshot(this.rebuildMap());
  }

  /** 当前生效的设置快照（落盘状态 + 未落盘写入叠加） */
  get preferences(): ConfigSnapshot {
    return this.preferencesSnapshot;
  }

  subscribe(listener: () => void): () => void {
    this.listeners.push(listener);
    return (): void => {
      const index: number = this.listeners.indexOf(listener);
      if (index >= 0) {
        this.listeners.splice(index, 1);
      }
    };
  }

  /** 上游 put：立即对读侧生效，异步串行落盘；value 为 null 表示移除 */
  put(key: string, value: ConfigValue): void {
    const write: PendingWrite = new PendingWrite(value);
    this.pending.set(key, write);
    this.rebuild();
    const values: Map<string, ConfigValue> = new Map<string, ConfigValue>();
    values.set(key, value);
    SettingsWriter.launchWrite(async (): Promise<void> => {
      try {
        await this.store.persist(values);
        this.onPersisted(values);
      } catch (err) {
        const failedWrite: Map<string, PendingWrite> = new Map<string, PendingWrite>();
        failedWrite.set(key, write);
        this.onPersistFailed(failedWrite, values,
          '保存设置失败: key=' + key + ', value=' + String(value));
        throw err as Error;
      }
    });
  }

  /** 上游 putAll：整批立即对读侧生效，单次 edit 落盘 */
  putAll(values: Map<string, ConfigValue>): void {
    if (values.size === 0) {
      return;
    }
    const writes: Map<string, PendingWrite> = new Map<string, PendingWrite>();
    values.forEach((value: ConfigValue, key: string) => {
      const write: PendingWrite = new PendingWrite(value);
      writes.set(key, write);
      this.pending.set(key, write);
    });
    this.rebuild();
    SettingsWriter.launchWrite(async (): Promise<void> => {
      try {
        await this.store.persist(values);
        this.onPersisted(values);
      } catch (err) {
        this.onPersistFailed(writes, values, '批量保存设置失败: keys=' + describeKeys(values));
        throw err as Error;
      }
    });
  }

  /** 上游 putAllAndAwait：批量写入并等待落盘完成；失败会回滚 overlay 并向调用方抛出。 */
  async putAllAndAwait(values: Map<string, ConfigValue>): Promise<void> {
    if (values.size === 0) {
      return;
    }
    const writes: Map<string, PendingWrite> = new Map<string, PendingWrite>();
    values.forEach((value: ConfigValue, key: string) => {
      const write: PendingWrite = new PendingWrite(value);
      writes.set(key, write);
      this.pending.set(key, write);
    });
    this.rebuild();
    await SettingsWriter.launchWrite(async (): Promise<void> => {
      try {
        await this.store.persist(values);
        this.onPersisted(values);
      } catch (err) {
        this.onPersistFailed(writes, values, '批量保存设置失败: keys=' + describeKeys(values));
        throw err as Error;
      }
    });
  }

  /**
   * 上游 atomicUpdate：读 overlay、算 transform、求差量入队都在同一临界区完成。
   * transform 必须是纯计算、快速且不挂起（上游同款约束）。
   */
  update<T>(
    read: (prefs: ConfigPrefs) => T,
    toPrefMap: (value: T) => Map<string, ConfigValue>,
    transform: (current: T) => T,
  ): void {
    const values: Map<string, ConfigValue> = this.diff(read, toPrefMap, transform);
    if (values.size > 0) {
      this.putAll(values);
    }
  }

  /** 上游 atomicUpdateAndAwait */
  async updateAndAwait<T>(
    read: (prefs: ConfigPrefs) => T,
    toPrefMap: (value: T) => Map<string, ConfigValue>,
    transform: (current: T) => T,
  ): Promise<void> {
    const values: Map<string, ConfigValue> = this.diff(read, toPrefMap, transform);
    if (values.size === 0) {
      return;
    }
    await this.putAllAndAwait(values);
  }

  private diff<T>(
    read: (prefs: ConfigPrefs) => T,
    toPrefMap: (value: T) => Map<string, ConfigValue>,
    transform: (current: T) => T,
  ): Map<string, ConfigValue> {
    const current: T = read(this.preferences);
    const previous: Map<string, ConfigValue> = toPrefMap(current);
    const next: Map<string, ConfigValue> = toPrefMap(transform(current));
    const changed: Map<string, ConfigValue> = new Map<string, ConfigValue>();
    next.forEach((value: ConfigValue, key: string) => {
      if (!configValueEquals(previous.get(key), value)) {
        changed.set(key, value);
      }
    });
    return changed;
  }

  /**
   * 落盘成功：把写入值并进 snapshot，再摘掉"目标值已与 snapshot 相同"的 pending 条目。
   * 上游由 collector 回灌完成这一步（onEmission），语义等价。
   */
  private onPersisted(values: Map<string, ConfigValue>): void {
    values.forEach((value: ConfigValue, key: string) => {
      if (value === null) {
        this.snapshot.delete(key);
      } else {
        this.snapshot.set(key, value);
      }
    });
    const removable: string[] = [];
    this.pending.forEach((write: PendingWrite, key: string) => {
      if (configValueEquals(this.snapshot.get(key), write.value)) {
        removable.push(key);
      }
    });
    for (const key of removable) {
      this.pending.delete(key);
    }
    this.rebuild();
  }

  /**
   * 落盘失败：移除对应 pending 实现回滚，读取回退到已落盘状态（上游同款）。
   * 同 key 已有更新的写入时保留新条目，只记日志。
   */
  private onPersistFailed(
    writes: Map<string, PendingWrite>,
    values: Map<string, ConfigValue>,
    message: string,
  ): void {
    let removed: boolean = false;
    writes.forEach((write: PendingWrite, key: string) => {
      if (this.pending.get(key) === write) {
        this.pending.delete(key);
        removed = true;
      }
    });
    if (removed) {
      this.rebuild();
    }
    Logger.error('AppConfigStore: ' + message + ' (' + describeError(values) + ')');
  }

  /** 上游 rebuild：pending 为空直接用 snapshot，否则叠加后生成新快照。 */
  private rebuild(): void {
    this.preferencesSnapshot = new ConfigSnapshot(this.rebuildMap());
    for (const listener of this.listeners) {
      listener();
    }
  }

  private rebuildMap(): Map<string, ConfigValue> {
    const map: Map<string, ConfigValue> = new Map<string, ConfigValue>();
    this.snapshot.forEach((value: ConfigValue, key: string) => {
      map.set(key, value);
    });
    this.pending.forEach((write: PendingWrite, key: string) => {
      if (write.value === null) {
        map.delete(key);
      } else {
        map.set(key, write.value);
      }
    });
    return map;
  }
}

function describeKeys(values: Map<string, ConfigValue>): string {
  const keys: string[] = [];
  values.forEach((_value: ConfigValue, key: string) => {
    keys.push(key);
  });
  return keys.join(',');
}

function describeError(values: Map<string, ConfigValue>): string {
  return 'keys=' + describeKeys(values);
}

/**
 * 设置读取 / 写入的唯一同步入口（上游 object AppConfigStore）。
 *
 * 未 init 时任何读写都会抛错，与上游 checkNotNull("AppConfigStore 未初始化，
 * 应在 App.onCreate 首行调用 init()") 一致：装配点必须先 init。
 */
export class AppConfigStore {
  private static core: PendingOverlayCore | null = null;

  /**
   * 上游 init(context)：应用启动首行调用，先于一切设置读取。
   * 鸿蒙端把"DataStore 实例"换成 ConfigPrefStore 端口（data/AppConfigStoreDao 实现）。
   */
  static async init(store: ConfigPrefStore): Promise<void> {
    if (AppConfigStore.core !== null) {
      return;
    }
    const initial: Map<string, ConfigValue> = await store.loadAll();
    AppConfigStore.core = new PendingOverlayCore(initial, store);
  }

  /** 测试 / 重装配用：清空进程内状态（上游没有，仅测试便利）。 */
  static reset(): void {
    AppConfigStore.core = null;
  }

  static get initialized(): boolean {
    return AppConfigStore.core !== null;
  }

  private static requireCore(): PendingOverlayCore {
    const core: PendingOverlayCore | null = AppConfigStore.core;
    if (core === null) {
      throw new Error('AppConfigStore 未初始化，应在 EntryAbility.onCreate 首行调用 init()');
    }
    return core;
  }

  /** 当前生效的设置快照（落盘状态 + 未落盘写入叠加） */
  static get preferences(): ConfigSnapshot {
    return AppConfigStore.requireCore().preferences;
  }

  /** 订阅设置变化；返回取消订阅函数（上游是 preferencesFlow）。 */
  static subscribe(listener: () => void): () => void {
    return AppConfigStore.requireCore().subscribe(listener);
  }

  // ---- 写入：立即对读侧生效，异步串行落盘；null 表示移除 ----
  static putString(key: string, value: string | null): void {
    AppConfigStore.requireCore().put(key, value);
  }

  static putInt(key: string, value: number): void {
    AppConfigStore.requireCore().put(key, value);
  }

  static putBoolean(key: string, value: boolean): void {
    AppConfigStore.requireCore().put(key, value);
  }

  static putLong(key: string, value: number): void {
    AppConfigStore.requireCore().put(key, value);
  }

  static putFloat(key: string, value: number): void {
    AppConfigStore.requireCore().put(key, value);
  }

  static putStringSet(key: string, value: string[]): void {
    AppConfigStore.requireCore().put(key, value);
  }

  static remove(key: string): void {
    AppConfigStore.requireCore().put(key, null);
  }

  /** 上游 putAll：批量写入（备份恢复等），整批立即生效、单次 edit 落盘。 */
  static putAll(values: Map<string, ConfigValue>): void {
    AppConfigStore.requireCore().putAll(values);
  }

  /** 上游 putAllAndAwait：批量写入并等待落盘完成。 */
  static async putAllAndAwait(values: Map<string, ConfigValue>): Promise<void> {
    await AppConfigStore.requireCore().putAllAndAwait(values);
  }

  /**
   * 上游 atomicUpdate：基于当前生效快照原子更新设置。
   * transform 必须是纯计算、快速且不挂起，不得在其中执行 IO 或回调外部状态。
   * 只把与旧值不同的键入队（上游 atomicDiffLocked），因此"全量写"不会产生多余落盘。
   */
  static update<T>(
    read: (prefs: ConfigPrefs) => T,
    toPrefMap: (value: T) => Map<string, ConfigValue>,
    transform: (current: T) => T,
  ): void {
    AppConfigStore.requireCore().update(read, toPrefMap, transform);
  }

  /** 上游 atomicUpdateAndAwait */
  static async updateAndAwait<T>(
    read: (prefs: ConfigPrefs) => T,
    toPrefMap: (value: T) => Map<string, ConfigValue>,
    transform: (current: T) => T,
  ): Promise<void> {
    await AppConfigStore.requireCore().updateAndAwait(read, toPrefMap, transform);
  }

  /** 上游 SettingsWriter.awaitPendingWrites 的入口（重启前确保落盘）。 */
  static async awaitPendingWrites(timeoutMs: number = 3000): Promise<void> {
    await SettingsWriter.awaitPendingWrites(timeoutMs);
  }
}

/**
 * 单个设置实体的读写门面，对应上游 data/repository 里的 XxxSettingsRepository +
 * domain/gateway/XxxSettingsGateway 两层（读 currentSettings / settings，写 update{}）。
 *
 * 上游每个实体一个 Repository 类和一个 Gateway 接口；鸿蒙端只需要"实体 + 读写函数"这一对，
 * 所以用泛型门面收敛，避免 15 份逐字重复的样板：
 *
 *   const readStore = new ConfigGateway<ReadSettings>(ReadSettings.read, (v) => v.toPrefMap());
 *   readStore.currentSettings            // 上游 currentSettings
 *   readStore.update(cur => next)        // 上游 update { current -> current.copy(...) }
 *
 * 注意：transform 收到的是当前快照实例，**不要原地改它**；上游 data class 不可变，
 * 迁移代码应写成 cur => { const next = cur.clone(); next.x = ...; return next; }。
 */
export class ConfigGateway<T> {
  private readonly read: (prefs: ConfigPrefs) => T;
  private readonly toPrefMap: (value: T) => Map<string, ConfigValue>;

  constructor(
    read: (prefs: ConfigPrefs) => T,
    toPrefMap: (value: T) => Map<string, ConfigValue>,
  ) {
    this.read = read;
    this.toPrefMap = toPrefMap;
  }

  /** 上游 currentSettings：当前设置（纯内存读，主线程零 IO） */
  get currentSettings(): T {
    return this.read(AppConfigStore.preferences);
  }

  /** 上游 update(transform)：只落盘真正变化的键 */
  update(transform: (current: T) => T): void {
    AppConfigStore.update(this.read, this.toPrefMap, transform);
  }

  /** 上游 update(transform) 的等待落盘版本（DownloadCache 等上游用 atomicUpdateAndAwait） */
  async updateAndAwait(transform: (current: T) => T): Promise<void> {
    await AppConfigStore.updateAndAwait(this.read, this.toPrefMap, transform);
  }
}
