/**
 * 上游 utils/InfoMap.kt（55 行）1:1 落地（B 档平台替身：Gson ↔ 本文件 GsonExtensions/JSON）。
 *
 * 上游语义：
 *  - class InfoMap(val sourceUrl: String) : MutableMap<String, String>
 *  - 构造时 CacheManager.get("infoMap_$sourceUrl") → GSON.fromJsonObject<MutableMap<String, String>>(cache)
 *    .getOrNull() ?: mutableMapOf()。
 *  - save(time = 0, need = true)：记 needSave/saveTime；saveNow()：GSON.toJson(actualMap) 写回
 *    CacheManager.put("infoMap_$sourceUrl", json, saveTime)，needSave = false。
 *  - get()/set(value)/get(key)/put/remove/putAll/containsKey/containsValue/size/entries/keys/values/
 *    isEmpty/clear。
 *
 * 平台边界（known-deviations 四档「平台替身」）：
 *  - ArkTS 无 MutableMap 接口实现与重载：无参 get() 改名 getMap()，有参 get(key) 保留原名；
 *    entries()/keys()/values() 返回数组快照（上游返回 Set/Collection 视图）。
 *  - CacheManager 注入键值缓存（产品 help/CacheManager.ets；golden/replay 走同形记录桩）。
 *  - 上游 Map<String,String> 可含 Gson 反序列化出的 null 值：本端 actualMap 用 Map<string, string | null> 承载；
 *    saveNow 的 GSON.toJson 跳过 null 值（Gson 默认 serializeNulls=false）。
 */
import { CacheManager } from '../help/CacheManager';
import { GSON, StringJsonDeserializer } from './GsonExtensions';
import type { GsonResult } from './GsonExtensions';

export class InfoMapEntry {
  key: string;
  value: string | null;

  constructor(key: string, value: string | null) {
    this.key = key;
    this.value = value;
  }
}

export class InfoMap {
  readonly sourceUrl: string;
  private actualMap: Map<string, string | null>;
  needSave: boolean = false;
  private saveTime: number = 0;

  constructor(sourceUrl: string) {
    this.sourceUrl = sourceUrl;
    const cache: string | null = CacheManager.get('infoMap_' + sourceUrl);
    this.actualMap = InfoMap.parseCache(cache);
  }

  /** 上游 GSON.fromJsonObject<MutableMap<String, String>>(cache).getOrNull() ?: mutableMapOf()。 */
  private static parseCache(cache: string | null): Map<string, string | null> {
    const out: Map<string, string | null> = new Map<string, string | null>();
    if (cache === null) {
      return out;
    }
    const result: GsonResult = GSON.fromJsonObject(cache);
    const raw: Object | null = result.getOrNull();
    const parsed: Record<string, Object | null> | null =
      raw === null ? null : raw as Record<string, Object | null>;
    if (parsed === null || parsed === undefined || typeof parsed !== 'object' || Array.isArray(parsed)) {
      return out;
    }
    const deserializer: StringJsonDeserializer = new StringJsonDeserializer();
    const keys: string[] = Object.keys(parsed);
    for (let i = 0; i < keys.length; i++) {
      out.set(keys[i], deserializer.deserialize(parsed[keys[i]]));
    }
    return out;
  }

  /** 上游 fun save(time: Int = 0, need: Boolean = true)（time 单位秒）。 */
  save(time: number = 0, need: boolean = true): void {
    this.needSave = need;
    this.saveTime = time;
  }

  /** 上游 fun saveNow()：GSON.toJson(actualMap) 后 CacheManager.put(key, json, saveTime)。 */
  saveNow(): void {
    const json: string = GSON.toJson(this.actualMap);
    CacheManager.put('infoMap_' + this.sourceUrl, json, this.saveTime);
    this.needSave = false;
  }

  /** 上游 fun get(): MutableMap<String, String>（ArkTS 无重载 → 拆名 getMap）。 */
  getMap(): Map<string, string | null> {
    return this.actualMap;
  }

  /** 上游 fun set(value: Map<String, String>)：value.toMutableMap()（复制一份）。 */
  set(value: Map<string, string>): void {
    const copy: Map<string, string | null> = new Map<string, string | null>();
    value.forEach((v: string, k: string) => {
      copy.set(k, v);
    });
    this.actualMap = copy;
  }

  get(key: string): string | null {
    const value: string | null | undefined = this.actualMap.get(key);
    return value === undefined ? null : value;
  }

  put(key: string, value: string): string | null {
    const old: string | null | undefined = this.actualMap.get(key);
    this.actualMap.set(key, value);
    return old === undefined ? null : old;
  }

  remove(key: string): string | null {
    const old: string | null | undefined = this.actualMap.get(key);
    this.actualMap.delete(key);
    return old === undefined ? null : old;
  }

  putAll(from: Map<string, string>): void {
    from.forEach((v: string, k: string) => {
      this.actualMap.set(k, v);
    });
  }

  containsKey(key: string): boolean {
    return this.actualMap.has(key);
  }

  containsValue(value: string): boolean {
    let found: boolean = false;
    this.actualMap.forEach((v: string | null) => {
      if (v === value) {
        found = true;
      }
    });
    return found;
  }

  size(): number {
    return this.actualMap.size;
  }

  entries(): InfoMapEntry[] {
    const out: InfoMapEntry[] = [];
    this.actualMap.forEach((v: string | null, k: string) => {
      out.push(new InfoMapEntry(k, v));
    });
    return out;
  }

  keys(): string[] {
    const out: string[] = [];
    this.actualMap.forEach((v: string | null, k: string) => {
      void v;
      out.push(k);
    });
    return out;
  }

  values(): Array<string | null> {
    const out: Array<string | null> = [];
    this.actualMap.forEach((v: string | null) => {
      out.push(v);
    });
    return out;
  }

  isEmpty(): boolean {
    return this.actualMap.size === 0;
  }

  clear(): void {
    this.actualMap.clear();
  }
}
