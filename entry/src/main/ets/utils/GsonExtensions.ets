/**
 * 上游 utils/GsonExtensions.kt（233 行）1:1 落地（B 档平台替身：Gson 反射 → 内置 JSON 编解码）。
 *
 * 逐项对应：
 *  - INITIAL_GSON / GSON / GSONStrict：GsonBuilder 组合（Map/Int/String 适配器、LONG_OR_DOUBLE、
 *    disableHtmlEscaping、prettyPrinting；GSON 追加 6 个规则实体 jsonDeserializer；GSONStrict=STRICT）。
 *  - genericType<T>() / fromJsonObject<T> / fromJsonArray<T>（String 与 InputStream 两种入口）
 *    → GsonResult<T>（Kotlin Result 的最小等价：isSuccess/isFailure/getOrNull/getOrThrow）。
 *  - Gson.writeToOutputStream(out, any)。
 *  - StringJsonDeserializer / IntJsonDeserializer / MapDeserializerDoubleAsIntFix。
 *
 * 平台边界（known-deviations 四档「平台替身」）：
 *  - com.google.gson 在鸿蒙不可用 → 本文件用 JSON.parse / 手写 pretty 序列化 + 本地反序列化类替身；
 *    ArkTS 无反射/TypeToken，fromJsonObject<T>/fromJsonArray<T> 只做 JSON 树解析 + Map 数值修复
 *    （MapDeserializerDoubleAsIntFix.read），不按 T 派发字段级适配器（调用方按实体静态 fromJson 解析）。
 *  - GSON 注册的 6 个规则实体 jsonDeserializer 由各实体 static fromJson/parse 承载，本文件不反射调用。
 *  - GSONStrict（Gson Strictness.STRICT）与 GSON（LEGACY_STRICT）在本端都走 JSON.parse（严格 JSON）；
 *    LEGACY_STRICT 对 NaN/Infinity 等历史宽容点不保留。
 *  - 数值：ArkTS 仅 IEEE-754 number（无 Long/Double 之分）；MapDeserializerDoubleAsIntFix.read 的
 *    「负小数被截断为 Long」上游行为按 Kotlin 逐字保留（见 case README）。
 *  - java.io.InputStream → utils/InputStreamExtensions 的结构化 InputStream；OutputStream → 本文件
 *    OutputStream 接口（write(bytes)/close()）。
 *  - 重载改名：InputStream 入口 → fromJsonObjectFromStream / fromJsonArrayFromStream。
 */
import type { InputStream } from './InputStreamExtensions';
import { forName, utf8Encode } from './Charsets';

/** Kotlin Result<T> 的最小对应（fromJsonObject/fromJsonArray 返回值）。 */
export class GsonResult {
  private readonly ok: boolean;
  private readonly value: Object | null;
  private readonly message: string;

  private constructor(ok: boolean, value: Object | null, message: string) {
    this.ok = ok;
    this.value = value;
    this.message = message;
  }

  static success(value: Object | null): GsonResult {
    return new GsonResult(true, value, '');
  }

  static failure(message: string): GsonResult {
    return new GsonResult(false, null, message);
  }

  isSuccess(): boolean {
    return this.ok;
  }

  isFailure(): boolean {
    return !this.ok;
  }

  getOrNull(): Object | null {
    return this.ok ? this.value : null;
  }

  getOrThrow(): Object {
    if (!this.ok) {
      throw new Error(this.message);
    }
    const value: Object | null = this.value;
    if (value === null) {
      throw new Error('NullPointerException: result value is null');
    }
    return value;
  }

  /** 失败原因（上游 Result.exceptionOrNull()?.message 的最小等价，供 golden 对拍错误类别）。 */
  errorMessage(): string {
    return this.ok ? '' : this.message;
  }
}

/** java.io.OutputStream 的最小替身：write(bytes) + close()。 */
export interface OutputStream {
  write(bytes: Uint8Array): void;
  close(): void;
}

/** StringJsonDeserializer：primitive → asString；null → null；对象/数组 → toString（紧凑 JSON）。 */
export class StringJsonDeserializer {
  deserialize(json: Object | null | undefined): string | null {
    if (json === null || json === undefined) {
      return null;
    }
    if (typeof json === 'string') {
      return json as string;
    }
    if (typeof json === 'number' || typeof json === 'boolean') {
      return String(json);
    }
    return JSON.stringify(json);
  }
}

/** IntJsonDeserializer：仅 number primitive 转 Int（Kotlin Number.toInt：向零截断 + 饱和），其余 null。 */
export class IntJsonDeserializer {
  deserialize(json: Object | null | undefined): number | null {
    if (typeof json !== 'number') {
      return null;
    }
    const value: number = json as number;
    if (isNaN(value)) {
      return null;
    }
    const truncated: number = Math.trunc(value);
    if (truncated > 2147483647) {
      return 2147483647;
    }
    if (truncated < -2147483648) {
      return -2147483648;
    }
    return truncated;
  }
}

/** 修复 Int 变为 Double 的问题（上游 read 递归规则逐字对应）。 */
export class MapDeserializerDoubleAsIntFix {
  deserialize(jsonElement: Object | null | undefined): Object | null {
    const value: Object | null = this.read(jsonElement);
    if (value !== null && typeof value === 'object' && !Array.isArray(value)) {
      return value;
    }
    return null;
  }

  read(json: Object | null | undefined): Object | null {
    if (json === null || json === undefined) {
      return null;
    }
    if (Array.isArray(json)) {
      const arr: Object[] = json as Object[];
      const list: Array<Object | null> = [];
      for (let i = 0; i < arr.length; i++) {
        list.push(this.read(arr[i]));
      }
      return list;
    }
    if (typeof json === 'object') {
      const source: Record<string, Object | null> = json as Record<string, Object | null>;
      const out: Record<string, Object | null> = {};
      const keys: string[] = Object.keys(source);
      for (let i = 0; i < keys.length; i++) {
        out[keys[i]] = this.read(source[keys[i]]);
      }
      return out;
    }
    if (typeof json === 'number') {
      const value: number = json as number;
      if (!Number.isFinite(value)) {
        return value;
      }
      // 上游：ceil(num.toDouble()) == num.toLong().toDouble() ? num.toLong() : num.toDouble()
      if (Math.ceil(value) === Math.trunc(value)) {
        return Math.trunc(value);
      }
      return value;
    }
    return json;
  }
}

export class Gson {
  private readonly prettyPrinting: boolean;
  private readonly htmlEscaping: boolean;
  private readonly strict: boolean;
  private readonly mapFix: boolean;

  constructor(prettyPrinting: boolean = false, htmlEscaping: boolean = true, strict: boolean = false,
    mapFix: boolean = false) {
    this.prettyPrinting = prettyPrinting;
    this.htmlEscaping = htmlEscaping;
    this.strict = strict;
    this.mapFix = mapFix;
  }

  newBuilder(): GsonBuilder {
    return new GsonBuilder(this.prettyPrinting, this.htmlEscaping, this.strict, this.mapFix);
  }

  /** 上游 Gson.toJson(value)（GSON/INITIAL_GSON 带 prettyPrinting + disableHtmlEscaping）。 */
  toJson(value: Object | null): string {
    return Gson.formatValue(value, this.prettyPrinting, 0, this.htmlEscaping);
  }

  /** 上游 fromJsonObject<T>(json: String?)：null → failure("解析字符串为空")；坏 JSON → failure。 */
  fromJsonObject(json: string | null): GsonResult {
    if (json === null) {
      return GsonResult.failure('解析字符串为空');
    }
    try {
      const parsed: Object | null = JSON.parse(json) as Object | null;
      if (parsed === null || parsed === undefined) {
        throw new Error('NullPointerException: null cannot be cast to non-null type T');
      }
      const normalized: Object | null = this.mapFix ? new MapDeserializerDoubleAsIntFix().read(parsed) : parsed;
      return GsonResult.success(normalized);
    } catch (e) {
      return GsonResult.failure(String(e));
    }
  }

  /** 上游 fromJsonArray<T>(json: String?)：坏 JSON / 非数组 → failure；null 元素过滤掉。 */
  fromJsonArray(json: string | null): GsonResult {
    if (json === null) {
      return GsonResult.failure('解析字符串为空');
    }
    try {
      const parsed: Object | null = JSON.parse(json) as Object | null;
      if (!Array.isArray(parsed)) {
        return GsonResult.failure('Expected BEGIN_ARRAY');
      }
      const arr: Object[] = parsed as Object[];
      const out: Object[] = [];
      for (let i = 0; i < arr.length; i++) {
        const item: Object | null = arr[i];
        if (item === null || item === undefined) {
          continue;
        }
        const normalized: Object | null = this.mapFix ? new MapDeserializerDoubleAsIntFix().read(item) : item;
        if (normalized !== null) {
          out.push(normalized);
        }
      }
      return GsonResult.success(out);
    } catch (e) {
      return GsonResult.failure(String(e));
    }
  }

  /** 上游 fromJsonObject<T>(inputStream: InputStream?)（ArkTS 无重载 → 拆名）。 */
  fromJsonObjectFromStream(input: InputStream | null): GsonResult {
    if (input === null) {
      return GsonResult.failure('解析流为空');
    }
    try {
      return this.fromJsonObject(Gson.readStreamText(input));
    } catch (e) {
      return GsonResult.failure(String(e));
    }
  }

  /** 上游 fromJsonArray<T>(inputStream: InputStream?)（ArkTS 无重载 → 拆名）。 */
  fromJsonArrayFromStream(input: InputStream | null): GsonResult {
    if (input === null) {
      return GsonResult.failure('解析流为空');
    }
    try {
      return this.fromJsonArray(Gson.readStreamText(input));
    } catch (e) {
      return GsonResult.failure(String(e));
    }
  }

  /**
   * 上游 Gson.writeToOutputStream(out, any)：JsonWriter(OutputStreamWriter(out, "UTF-8")) + setIndent("  ")；
   * 顶层 List 逐个非 null 元素 toJson，其余整体 toJson；最后 close()。
   */
  writeToOutputStream(out: OutputStream, any: Object | null): void {
    let text: string;
    if (Array.isArray(any)) {
      const arr: Object[] = any as Object[];
      const filtered: Object[] = [];
      for (let i = 0; i < arr.length; i++) {
        if (arr[i] !== null && arr[i] !== undefined) {
          filtered.push(arr[i]);
        }
      }
      text = Gson.formatValue(filtered, true, 0, this.htmlEscaping);
    } else {
      text = Gson.formatValue(any, true, 0, this.htmlEscaping);
    }
    out.write(utf8Encode(text));
    out.close();
  }

  private static readStreamText(input: InputStream): string {
    const chunks: Uint8Array[] = [];
    let total: number = 0;
    const buffer: Uint8Array = new Uint8Array(8192);
    try {
      while (true) {
        const n: number = input.read(buffer, 0, buffer.length);
        if (n < 0) {
          break;
        }
        if (n === 0) {
          continue;
        }
        const copy: Uint8Array = new Uint8Array(n);
        copy.set(buffer.subarray(0, n));
        chunks.push(copy);
        total += n;
      }
    } finally {
      input.close();
    }
    const all: Uint8Array = new Uint8Array(total);
    let offset: number = 0;
    for (let i = 0; i < chunks.length; i++) {
      all.set(chunks[i], offset);
      offset += chunks[i].length;
    }
    return forName('UTF-8').decode(all);
  }

  private static hex4(code: number): string {
    const h: string = code.toString(16);
    return '0000'.substring(h.length) + h;
  }

  private static quoteString(value: string, htmlEscape: boolean): string {
    let out: string = '"';
    for (let i: number = 0; i < value.length; i++) {
      const c: number = value.charCodeAt(i);
      if (c === 0x22) {
        out += '\\"';
      } else if (c === 0x5c) {
        out += '\\\\';
      } else if (c === 0x08) {
        out += '\\b';
      } else if (c === 0x0c) {
        out += '\\f';
      } else if (c === 0x0a) {
        out += '\\n';
      } else if (c === 0x0d) {
        out += '\\r';
      } else if (c === 0x09) {
        out += '\\t';
      } else if (c < 0x20) {
        out += '\\u' + Gson.hex4(c);
      } else if (htmlEscape && (c === 0x3c || c === 0x3e || c === 0x26 || c === 0x3d || c === 0x27)) {
        out += '\\u' + Gson.hex4(c);
      } else if (c === 0x2028 || c === 0x2029) {
        out += '\\u' + Gson.hex4(c);
      } else {
        out += value.charAt(i);
      }
    }
    return out + '"';
  }

  private static formatValue(value: Object | null | undefined, pretty: boolean, depth: number,
    htmlEscape: boolean): string {
    if (value === null || value === undefined) {
      return 'null';
    }
    if (typeof value === 'string') {
      return Gson.quoteString(value as string, htmlEscape);
    }
    if (typeof value === 'boolean') {
      return value ? 'true' : 'false';
    }
    if (typeof value === 'number') {
      return String(value);
    }
    if (Array.isArray(value)) {
      const arr: Object[] = value as Object[];
      const kept: Array<Object | null> = [];
      for (let i = 0; i < arr.length; i++) {
        kept.push(arr[i] === undefined ? null : arr[i]);
      }
      if (kept.length === 0) {
        return '[]';
      }
      if (!pretty) {
        const parts: string[] = [];
        for (let i = 0; i < kept.length; i++) {
          parts.push(Gson.formatValue(kept[i], false, depth + 1, htmlEscape));
        }
        return '[' + parts.join(',') + ']';
      }
      const pad: string = '  '.repeat(depth + 1);
      const parts: string[] = [];
      for (let i = 0; i < kept.length; i++) {
        parts.push(pad + Gson.formatValue(kept[i], true, depth + 1, htmlEscape));
      }
      return '[\n' + parts.join(',\n') + '\n' + '  '.repeat(depth) + ']';
    }
    if (value instanceof Map) {
      const map: Map<string, Object | null> = value as Map<string, Object | null>;
      const keys: string[] = [];
      const vals: Object[] = [];
      map.forEach((v: Object | null, k: string) => {
        if (v !== null && v !== undefined) {
          keys.push(k);
          vals.push(v);
        }
      });
      return Gson.formatObject(keys, vals, pretty, depth, htmlEscape);
    }
    if (typeof value === 'object') {
      const record: Record<string, Object | null> = value as Record<string, Object | null>;
      const allKeys: string[] = Object.keys(record);
      const keys: string[] = [];
      const vals: Object[] = [];
      for (let i = 0; i < allKeys.length; i++) {
        const v: Object | null = record[allKeys[i]];
        if (v !== null && v !== undefined) {
          keys.push(allKeys[i]);
          vals.push(v);
        }
      }
      return Gson.formatObject(keys, vals, pretty, depth, htmlEscape);
    }
    return 'null';
  }

  private static formatObject(keys: string[], vals: Object[], pretty: boolean, depth: number,
    htmlEscape: boolean): string {
    if (keys.length === 0) {
      return '{}';
    }
    if (!pretty) {
      const parts: string[] = [];
      for (let i = 0; i < keys.length; i++) {
        parts.push(Gson.quoteString(keys[i], htmlEscape) + ':'
          + Gson.formatValue(vals[i], false, depth + 1, htmlEscape));
      }
      return '{' + parts.join(',') + '}';
    }
    const pad: string = '  '.repeat(depth + 1);
    const parts: string[] = [];
    for (let i = 0; i < keys.length; i++) {
      parts.push(pad + Gson.quoteString(keys[i], htmlEscape) + ': '
        + Gson.formatValue(vals[i], true, depth + 1, htmlEscape));
    }
    return '{\n' + parts.join(',\n') + '\n' + '  '.repeat(depth) + '}';
  }
}

export class GsonBuilder {
  private prettyPrinting: boolean = false;
  private htmlEscaping: boolean = true;
  private strict: boolean = false;
  private mapFix: boolean = false;

  constructor(prettyPrinting: boolean = false, htmlEscaping: boolean = true, strict: boolean = false,
    mapFix: boolean = false) {
    this.prettyPrinting = prettyPrinting;
    this.htmlEscaping = htmlEscaping;
    this.strict = strict;
    this.mapFix = mapFix;
  }

  /** 上游 registerTypeAdapter(Type, Object)：本端只识别 Map 开关（字段级适配器由调用方处理）。 */
  registerTypeAdapter(typeName: string, adapter: Object): GsonBuilder {
    if (typeName === 'Map' || typeName === 'LinkedTreeMap') {
      this.mapFix = true;
    }
    void adapter;
    return this;
  }

  setObjectToNumberStrategy(policy: string): GsonBuilder {
    void policy;
    return this;
  }

  disableHtmlEscaping(): GsonBuilder {
    this.htmlEscaping = false;
    return this;
  }

  setPrettyPrinting(): GsonBuilder {
    this.prettyPrinting = true;
    return this;
  }

  setStrictness(strictness: string): GsonBuilder {
    if (strictness === 'STRICT') {
      this.strict = true;
    }
    return this;
  }

  create(): Gson {
    return new Gson(this.prettyPrinting, this.htmlEscaping, this.strict, this.mapFix);
  }
}

export const INITIAL_GSON: Gson = new GsonBuilder()
  .registerTypeAdapter('Map', new MapDeserializerDoubleAsIntFix())
  .registerTypeAdapter('Int', new IntJsonDeserializer())
  .registerTypeAdapter('String', new StringJsonDeserializer())
  .setObjectToNumberStrategy('LONG_OR_DOUBLE')
  .disableHtmlEscaping()
  .setPrettyPrinting()
  .create();

export const GSON: Gson = INITIAL_GSON.newBuilder().create();

export const GSONStrict: Gson = GSON.newBuilder().setStrictness('STRICT').create();
