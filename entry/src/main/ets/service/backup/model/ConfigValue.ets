/**
 * 配置值：上游 `Map<String, Any?>` 的值只能是 String / Int / Long / Float / Boolean
 * （DataStore 的键类型）。ArkTS 没有装箱类型，这里用 kind 判别 + 三个 typed 字段承载，
 * 语义与上游的 `when (value) { is String -> ... }` 分支一一对应。
 *
 * kind 取值与 Main.kt 的 renderValue 标签一致：s / i / l / f / d / b。
 */
export class ConfigKind {
  static readonly String: string = 's';
  static readonly Int: string = 'i';
  static readonly Long: string = 'l';
  static readonly Float: string = 'f';
  static readonly Double: string = 'd';
  static readonly Boolean: string = 'b';
}

export class ConfigValue {
  readonly kind: string;
  readonly text: string;
  readonly num: number;
  readonly flag: boolean;

  constructor(kind: string, text: string, num: number, flag: boolean) {
    this.kind = kind;
    this.text = text;
    this.num = num;
    this.flag = flag;
  }

  static ofString(value: string): ConfigValue {
    return new ConfigValue(ConfigKind.String, value, 0, false);
  }

  static ofInt(value: number): ConfigValue {
    return new ConfigValue(ConfigKind.Int, '', value, false);
  }

  static ofLong(value: number): ConfigValue {
    return new ConfigValue(ConfigKind.Long, '', value, false);
  }

  /** Float 用 float32 值承载（= Kotlin 的 `value.toFloat()`） */
  static ofFloat(value: number): ConfigValue {
    return new ConfigValue(ConfigKind.Float, '', Math.fround(value), false);
  }

  static ofDouble(value: number): ConfigValue {
    return new ConfigValue(ConfigKind.Double, '', value, false);
  }

  static ofBoolean(value: boolean): ConfigValue {
    return new ConfigValue(ConfigKind.Boolean, '', 0, value);
  }

  /** 上游 `value.toString()`：String 原样，其余是十进制/布尔字面量 */
  plain(): string {
    if (this.kind === ConfigKind.String) {
      return this.text;
    }
    if (this.kind === ConfigKind.Boolean) {
      return this.flag ? 'true' : 'false';
    }
    return this.num.toString();
  }

  /** 归一化渲染（与 Main.kt 的 renderValue 对齐）：kind + ":" + 值 */
  render(): string {
    return this.kind + ':' + this.plain();
  }
}

/** 配置里的一项（上游 `Map.Entry<String, Any?>`） */
export class ConfigEntry {
  readonly key: string;
  readonly value: ConfigValue;

  constructor(key: string, value: ConfigValue) {
    this.key = key;
    this.value = value;
  }
}

/** 有序表的渲染（与 Main.kt 的 renderMap 对齐）：`key=kind:value` 用 | 连接，空表为 "-" */
export function renderConfigEntries(entries: ConfigEntry[]): string {
  if (entries.length === 0) {
    return '-';
  }
  const parts: string[] = [];
  for (const entry of entries) {
    parts.push(entry.key + '=' + entry.value.render());
  }
  return parts.join('|');
}
