/**
 * 上游 utils/JsonExtensions.kt（68 行）1:1 落地（B 档平台替身：com.jayway.jsonpath + Gson JsonObject → 本地 JSON）。
 *
 * 逐项对应：
 *  - val jsonPath: ParseContext by lazy（Configuration SUPPRESS_EXCEPTIONS）→ 本端同形类 + 常量。
 *  - ReadContext.readString/readBool/readInt/readLong → ReadContext 的同名方法。
 *  - JsonObject.getString/getInt/getFloat/getBoolean（带默认值）→ 本文件同名自由函数，
 *    首个参数是 JSON 对象（Record<string, Object | null>）。
 *
 * 平台边界（known-deviations 四档「平台替身」）：
 *  - com.jayway.jsonpath 在鸿蒙不可用 → 本文件实现最小 JSONPath 子集（$ / $.a.b / $['k'] / $[n]），
 *    只覆盖 ReadContext.readX 用到的路径形态；未支持的路径在 SUPPRESS_EXCEPTIONS 下返回 null。
 *  - SUPPRESS_EXCEPTIONS 语义：缺失/null 路径 → null；非法 JSON/空串 parse 抛错；类型转换失败
 *    （非数字字符串转 Int/Long、非布尔转 Boolean）按真实 Jayway 抛 MappingException（不被 suppress）。
 *  - readString 非标量（对象/数组）→ null（与真实 Jayway read(path, String.class) 实测一致）。
 *  - readBool 非布尔值：真实 Jayway 走 asm 映射返回原始值/异常（依赖实现细节），本端统一抛错；
 *    矩阵只覆盖布尔/缺失/null（调用方 HttpTTS 等仅此用法）。
 *  - readLong 与 readInt 在 ArkTS IEEE-754 number 下同值（安全整数范围内等价；>2^53 精度丢失）。
 *  - getFloat 按 float32（Math.fround）复刻 Gson JsonPrimitive.asNumber.toFloat()。
 *  - Gson JsonObject 的 isJsonNull 语义：缺失 / JSON null / undefined 一律回落 default。
 */
export type JsonObject = Record<string, Object | null>;

export class Option {
  static readonly SUPPRESS_EXCEPTIONS: string = 'SUPPRESS_EXCEPTIONS';
}

export class Configuration {
  private readonly options: Set<string>;

  private constructor(options: Set<string>) {
    this.options = options;
  }

  /** 供 ConfigurationBuilder.build() 直接拼装（ArkTS 私有构造器仅类内可见 → 类内静态工厂）。 */
  static ofOptions(options: Set<string>): Configuration {
    return new Configuration(options);
  }

  static builder(): ConfigurationBuilder {
    return new ConfigurationBuilder();
  }

  hasOption(option: string): boolean {
    return this.options.has(option);
  }
}

export class ConfigurationBuilder {
  private readonly optionSet: Set<string> = new Set<string>();

  options(option: string): ConfigurationBuilder {
    this.optionSet.add(option);
    return this;
  }

  build(): Configuration {
    return Configuration.ofOptions(this.optionSet);
  }
}

export class ReadContext {
  private readonly root: Object | null;
  private readonly suppressed: boolean;

  constructor(root: Object | null, suppressed: boolean) {
    this.root = root;
    this.suppressed = suppressed;
  }

  private fail(message: string): Object | null {
    if (this.suppressed) {
      return null;
    }
    throw new Error(message);
  }

  private childOf(current: Object | null, key: string): Object | null {
    if (current === null || current === undefined) {
      return null;
    }
    if (Array.isArray(current) || typeof current !== 'object') {
      return this.fail('InvalidPathException: not an object');
    }
    const record: Record<string, Object | null> = current as Record<string, Object | null>;
    const value: Object | null = record[key];
    return value === undefined ? null : value;
  }

  /** 最小 JSONPath 子集求值：$ / $.a.b / $['k'] / $[n]（缺失 → null）。 */
  private resolve(path: string): Object | null {
    if (path === null || path === undefined || path.length === 0 || path.charAt(0) !== '$') {
      return this.fail('InvalidPathException: ' + path);
    }
    let current: Object | null = this.root;
    let i: number = 1;
    while (i < path.length) {
      if (current === null || current === undefined) {
        return null;
      }
      const c: string = path.charAt(i);
      if (c === '.') {
        i++;
        const start: number = i;
        while (i < path.length && path.charAt(i) !== '.' && path.charAt(i) !== '[') {
          i++;
        }
        const key: string = path.substring(start, i);
        if (key.length === 0) {
          return this.fail('InvalidPathException: ' + path);
        }
        current = this.childOf(current, key);
      } else if (c === '[') {
        const close: number = path.indexOf(']', i);
        if (close < 0) {
          return this.fail('InvalidPathException: ' + path);
        }
        const inner: string = path.substring(i + 1, close);
        i = close + 1;
        if ((inner.startsWith("'") && inner.endsWith("'"))
          || (inner.startsWith('"') && inner.endsWith('"'))) {
          const key: string = inner.substring(1, inner.length - 1);
          current = this.childOf(current, key);
        } else if (/^-?[0-9]+$/.test(inner)) {
          if (!Array.isArray(current)) {
            current = this.fail('InvalidPathException: not an array');
          } else {
            const arr: Object[] = current as Object[];
            const idx: number = parseInt(inner, 10);
            current = (idx >= 0 && idx < arr.length) ? arr[idx] : null;
          }
        } else {
          return this.fail('InvalidPathException: ' + path);
        }
      } else {
        return this.fail('InvalidPathException: ' + path);
      }
    }
    return current;
  }

  private mappingError(value: Object | null, typeName: string): Error {
    return new Error('MappingException: can not map ' + (value === null ? 'null' : typeof value)
      + ' to ' + typeName);
  }

  private stringOfValue(value: Object | null): string | null {
    if (value === null || value === undefined) {
      return null;
    }
    if (typeof value === 'string') {
      return value as string;
    }
    if (typeof value === 'number' || typeof value === 'boolean') {
      return String(value);
    }
    return null;
  }

  readString(path: string): string | null {
    return this.stringOfValue(this.resolve(path));
  }

  readBool(path: string): boolean | null {
    const value: Object | null = this.resolve(path);
    if (value === null || value === undefined) {
      return null;
    }
    if (typeof value === 'boolean') {
      return value as boolean;
    }
    throw this.mappingError(value, 'Boolean');
  }

  readInt(path: string): number | null {
    const value: Object | null = this.resolve(path);
    if (value === null || value === undefined) {
      return null;
    }
    if (typeof value === 'number') {
      return Math.trunc(value as number);
    }
    if (typeof value === 'string') {
      const text: string = value as string;
      if (!/^[+-]?[0-9]+$/.test(text)) {
        throw new Error('MappingException: java.lang.NumberFormatException: For input string: "' + text + '"');
      }
      return parseInt(text, 10);
    }
    throw this.mappingError(value, 'Integer');
  }

  readLong(path: string): number | null {
    return this.readInt(path);
  }

  jsonString(): string {
    if (this.root === null || this.root === undefined) {
      return 'null';
    }
    return JSON.stringify(this.root);
  }
}

export class ParseContext {
  private readonly suppressed: boolean;

  constructor(config: Configuration) {
    this.suppressed = config.hasOption(Option.SUPPRESS_EXCEPTIONS);
  }

  /** 上游 ParseContext.parse(String)。非法 JSON / 空串与真实 Jayway 一样抛错（不受 SUPPRESS 影响）。 */
  parse(json: string): ReadContext {
    if (json === null || json === undefined || json.length === 0) {
      throw new Error('IllegalArgumentException: json string can not be null or empty');
    }
    let root: Object | null = null;
    try {
      root = JSON.parse(json) as Object | null;
    } catch (e) {
      throw new Error('InvalidJsonException: ' + String(e));
    }
    return new ReadContext(root, this.suppressed);
  }

  /** 上游 ParseContext.parse(Object)（ArkTS 无重载 → 拆名）。 */
  parseObject(json: Object | null): ReadContext {
    return new ReadContext(json, this.suppressed);
  }
}

export class JsonPath {
  static using(config: Configuration): ParseContext {
    return new ParseContext(config);
  }
}

/** 上游 val jsonPath: ParseContext by lazy —— 本端顶层常量（同配置 SUPPRESS_EXCEPTIONS）。 */
export const jsonPath: ParseContext =
  JsonPath.using(Configuration.builder().options(Option.SUPPRESS_EXCEPTIONS).build());

function elementOf(obj: JsonObject | null, name: string): Object | null {
  if (obj === null || obj === undefined) {
    return null;
  }
  const value: Object | null = obj[name];
  return value === undefined ? null : value;
}

/** 上游 JsonObject.getString(name, default = null)：primitive 为 string/number 时 asString，其余 default。 */
export function getString(obj: JsonObject | null, name: string, defaultValue: string | null = null): string | null {
  const elem: Object | null = elementOf(obj, name);
  if (elem === null) {
    return defaultValue;
  }
  if (typeof elem === 'string') {
    return elem as string;
  }
  if (typeof elem === 'number') {
    return String(elem);
  }
  return defaultValue;
}

/** 上游 JsonObject.getInt(name, default = 0)：仅 number primitive（toInt 截断），其余 default。 */
export function getInt(obj: JsonObject | null, name: string, defaultValue: number = 0): number {
  const elem: Object | null = elementOf(obj, name);
  if (elem !== null && typeof elem === 'number') {
    return Math.trunc(elem as number);
  }
  return defaultValue;
}

/** 上游 JsonObject.getFloat(name, default = 0f)：仅 number primitive（toFloat=float32），其余 default。 */
export function getFloat(obj: JsonObject | null, name: string, defaultValue: number = 0): number {
  const elem: Object | null = elementOf(obj, name);
  if (elem !== null && typeof elem === 'number') {
    return Math.fround(elem as number);
  }
  return defaultValue;
}

/** 上游 JsonObject.getBoolean(name, default = false)：仅 boolean primitive，其余 default。 */
export function getBoolean(obj: JsonObject | null, name: string, defaultValue: boolean = false): boolean {
  const elem: Object | null = elementOf(obj, name);
  if (elem !== null && typeof elem === 'boolean') {
    return elem as boolean;
  }
  return defaultValue;
}
