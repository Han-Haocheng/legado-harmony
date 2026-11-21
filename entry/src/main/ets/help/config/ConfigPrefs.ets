/**
 * 设置值的类型兼容读写层，转写上游 help/config/PreferencesDsCompat.kt（108 行）。
 *
 * 上游用 DataStore 的 Preferences 做两层：rawPrefValue 取"同名键的原始存储值"，
 * compatDsXxx 再按实际存储类型转换到目标类型。这里把 Preferences 换成只读的
 * ConfigPrefs（键 -> ConfigValue），转换规则逐条对齐上游：
 *
 * - compatDsString：String 原样；Number / Boolean -> toString()；其它 -> null
 * - compatDsInt：Number -> toInt()（向零截断）；整数形态的 String；其它 -> null
 * - compatDsBoolean：Boolean 原样；"true"/"false"（严格大小写）或 "1"/"0"；
 *   Number 仅 1/0；其它 -> null
 * - compatDsLong：同 compatDsInt，但不截断（JS 只有 number）
 * - compatDsFloat：Number 原样；浮点形态的 String；其它 -> null
 * - compatDsStringSet：只认 string[]
 *
 * compatDsValue(Keys.X, default) 的上游语义是"按默认值的运行时类型选上面某个 getter，
 * 读不到就回退 default"，因此这里直接提供 compatDsString(prefs, key, default) 这类
 * "带回退值"的重载形态：读不到 / 类型漂移不可转换时返回 default，与上游等价。
 *
 * 边界：上游 rawPrefValue 走 DataStore 的 Preferences.Key，Key 按 name 判等，
 * 所以"同名不同类型会互相覆盖"。我们的 Map 键空间天然按 name 判等，行为一致；
 * 但上游还有一层 SharedPreferences 历史值回退（PREF_LEGACY 映射），鸿蒙端没有
 * 旧版 SP 文件，该分支不适用（新安装的键空间里本来就不存在那些值）。
 */

/** 一条设置的原始存储值。与上游 setPrefValue 能写入的类型集合一致。 */
export type ConfigValue = string | number | boolean | string[] | null;

/** 只读设置快照。实现见 ConfigSnapshot / AppConfigStore.preferences。 */
export interface ConfigPrefs {
  /** 取同名键的原始存储值；不存在返回 undefined（对应上游 Preferences 无该 key）。 */
  get(key: string): ConfigValue | undefined;

  /** 键是否存在（对应上游 preferences.contains）。 */
  has(key: string): boolean;

  /** 全部键名，用于备份 / 恢复时遍历（对应上游 preferences.asMap().keys）。 */
  keys(): string[];
}

/** 内存快照实现。AppConfigStore 的当前生效值就是一份 ConfigSnapshot。 */
export class ConfigSnapshot implements ConfigPrefs {
  private readonly values: Map<string, ConfigValue>;

  constructor(values: Map<string, ConfigValue>) {
    this.values = values;
  }

  get(key: string): ConfigValue | undefined {
    return this.values.get(key);
  }

  has(key: string): boolean {
    return this.values.has(key);
  }

  keys(): string[] {
    const result: string[] = [];
    this.values.forEach((_value: ConfigValue, key: string) => {
      result.push(key);
    });
    return result;
  }

  /** 浅拷贝一份可变副本，供 AppConfigStore 叠加 pending overlay 用。 */
  toMutableMap(): Map<string, ConfigValue> {
    const copy: Map<string, ConfigValue> = new Map<string, ConfigValue>();
    this.values.forEach((value: ConfigValue, key: string) => {
      copy.set(key, value);
    });
    return copy;
  }

  static empty(): ConfigSnapshot {
    return new ConfigSnapshot(new Map<string, ConfigValue>());
  }
}

/**
 * 上游 Preferences.rawPrefValue：
 * 不做类型断言，按 name 取原始值。上游注释强调"不能用 asMap() 实现"（热路径会整表复制），
 * 这里同样是 O(1) 单键查找。
 */
export function rawPrefValue(prefs: ConfigPrefs, key: string): ConfigValue | undefined {
  return prefs.get(key);
}

/** 严格整数串判定，对应 Kotlin String.toIntOrNull / toLongOrNull 的接受范围。 */
function isIntegerString(raw: string): boolean {
  if (raw.length === 0) {
    return false;
  }
  let index: number = 0;
  const first: string = raw.charAt(0);
  if (first === '+' || first === '-') {
    index = 1;
    if (raw.length === 1) {
      return false;
    }
  }
  for (let i: number = index; i < raw.length; i++) {
    const ch: string = raw.charAt(i);
    if (ch < '0' || ch > '9') {
      return false;
    }
  }
  return true;
}

/** 严格浮点串判定，对应 Kotlin String.toFloatOrNull 的常见可接受范围。 */
function isFloatString(raw: string): boolean {
  if (raw.length === 0) {
    return false;
  }
  let start: number = 0;
  const first: string = raw.charAt(0);
  if (first === '+' || first === '-') {
    start = 1;
  }
  let digits: number = 0;
  let dots: number = 0;
  let i: number = start;
  while (i < raw.length) {
    const ch: string = raw.charAt(i);
    if (ch >= '0' && ch <= '9') {
      digits++;
    } else if (ch === '.') {
      dots++;
    } else {
      break;
    }
    i++;
  }
  if (digits === 0 || dots > 1) {
    return false;
  }
  if (i === raw.length) {
    return true;
  }
  const exp: string = raw.charAt(i);
  if (exp !== 'e' && exp !== 'E') {
    return false;
  }
  let j: number = i + 1;
  if (j < raw.length) {
    const sign: string = raw.charAt(j);
    if (sign === '+' || sign === '-') {
      j++;
    }
  }
  if (j >= raw.length) {
    return false;
  }
  for (; j < raw.length; j++) {
    const ch: string = raw.charAt(j);
    if (ch < '0' || ch > '9') {
      return false;
    }
  }
  return true;
}

/** 上游 Preferences.compatDsString */
export function compatDsStringOrNull(prefs: ConfigPrefs, key: string): string | null {
  const raw: ConfigValue | undefined = rawPrefValue(prefs, key);
  if (typeof raw === 'string') {
    return raw;
  }
  if (typeof raw === 'number' || typeof raw === 'boolean') {
    return String(raw);
  }
  return null;
}

/** compatDsString + 上游调用点的 "?: default" 合并形态 */
export function compatDsString(prefs: ConfigPrefs, key: string, defaultValue: string): string {
  const value: string | null = compatDsStringOrNull(prefs, key);
  return value === null ? defaultValue : value;
}

/** 上游 Preferences.compatDsInt（+ 调用点回退值） */
export function compatDsInt(prefs: ConfigPrefs, key: string, defaultValue: number): number {
  const raw: ConfigValue | undefined = rawPrefValue(prefs, key);
  if (typeof raw === 'number') {
    return Math.trunc(raw);
  }
  if (typeof raw === 'string' && isIntegerString(raw)) {
    return Math.trunc(Number(raw));
  }
  return defaultValue;
}

/** 上游 Preferences.compatDsLong（+ 调用点回退值） */
export function compatDsLong(prefs: ConfigPrefs, key: string, defaultValue: number): number {
  const raw: ConfigValue | undefined = rawPrefValue(prefs, key);
  if (typeof raw === 'number') {
    return Math.trunc(raw);
  }
  if (typeof raw === 'string' && isIntegerString(raw)) {
    return Math.trunc(Number(raw));
  }
  return defaultValue;
}

/** 上游 Preferences.compatDsFloat（+ 调用点回退值） */
export function compatDsFloat(prefs: ConfigPrefs, key: string, defaultValue: number): number {
  const raw: ConfigValue | undefined = rawPrefValue(prefs, key);
  if (typeof raw === 'number') {
    return raw;
  }
  if (typeof raw === 'string' && isFloatString(raw)) {
    return Number(raw);
  }
  return defaultValue;
}

/** 上游 Preferences.compatDsBoolean（+ 调用点回退值） */
export function compatDsBoolean(prefs: ConfigPrefs, key: string, defaultValue: boolean): boolean {
  const raw: ConfigValue | undefined = rawPrefValue(prefs, key);
  if (typeof raw === 'boolean') {
    return raw;
  }
  if (typeof raw === 'string') {
    if (raw === 'true') {
      return true;
    }
    if (raw === 'false') {
      return false;
    }
    if (raw === '1') {
      return true;
    }
    if (raw === '0') {
      return false;
    }
    return defaultValue;
  }
  if (typeof raw === 'number') {
    const intValue: number = Math.trunc(raw);
    if (intValue === 1) {
      return true;
    }
    if (intValue === 0) {
      return false;
    }
    return defaultValue;
  }
  return defaultValue;
}

/** 上游 Preferences.compatDsStringSet（+ 调用点回退值） */
export function compatDsStringSet(
  prefs: ConfigPrefs,
  key: string,
  defaultValue: string[],
): string[] {
  const raw: ConfigValue | undefined = rawPrefValue(prefs, key);
  if (raw !== undefined && raw !== null && Array.isArray(raw)) {
    return raw as string[];
  }
  return defaultValue;
}

/**
 * 上游 MutablePreferences.setPrefValue：按 value 的运行时类型写入。
 * value 为 null 表示移除（上游 remove(stringPreferencesKey(key))，同 name 的旧类型条目一起清掉）。
 */
export function setPrefValue(
  values: Map<string, ConfigValue>,
  key: string,
  value: ConfigValue,
): void {
  if (value === null) {
    values.delete(key);
    return;
  }
  values.set(key, value);
}

/**
 * 持久化端口。上游是 DataStore（data/repository 里的 dataStore 扩展）；
 * 鸿蒙端由 data/AppConfigStoreDao 的实现提供（data/** 归数据层，本文件只声明契约）。
 */
export interface ConfigPrefStore {
  /** 全量载入（对应上游 AppConfigStore.init 的 runBlocking first()）。 */
  loadAll(): Promise<Map<string, ConfigValue>>;

  /** 批量写盘（对应上游 dataStore.edit 一次提交，含 putAll 与 atomicUpdate 的差量）。 */
  persist(values: Map<string, ConfigValue>): Promise<void>;
}
