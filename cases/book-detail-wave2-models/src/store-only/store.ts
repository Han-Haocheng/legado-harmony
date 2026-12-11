// 转写面：book-detail-wave2-models（Wave2 模型补齐四族）。
// 上游 BaseBook.kt（52 行整）+ RuleDataInterface.kt（37 行整）+ BaseSource.kt L232-278
// + BookSource.kt L246-252 + ReadRecordRepository.kt L232-239 的 ArkTS 逐方法转写。
//
// 转写约定（与 harness/Main.kt 一一对应）：
// - GSON.toJson(variableMap) → JSON.stringify(排序后的 plain object)；空 map = "{}"（上游 Gson 语义）。
// - HashMap 序 → key 排序（Kotlin HashMap 序不定，harness 与 replay 都用排序口径做确定性）。
// - CacheManager → 进程内 Map（产品 BookSource.ets 用 CacheDao + 内存层，此处只证键形与空读）。
// - Flow → 同步值：getBookCopyReadTime 上游返回 Flow<Long>，harness/产品都取单次快照。

export interface RuleDataLike {
  variableMap: Map<string, string>;
  putBigVariable(key: string, value: string | null): void;
  getBigVariable(key: string): string | null;
}

/** 上游 RuleDataInterface.kt:9-31 的 putVariable/getVariable（BaseBook 默认实现的宿主面） */
export function ruleDataPutVariable(self: RuleDataLike, key: string, value: string | null): boolean {
  const keyExist: boolean = self.variableMap.has(key);
  if (value === null) {
    self.variableMap.delete(key);
    self.putBigVariable(key, null);
    return keyExist;
  }
  if (value.length < 10000) {
    self.putBigVariable(key, null);
    self.variableMap.set(key, value);
    return true;
  }
  self.variableMap.delete(key);
  self.putBigVariable(key, value);
  return keyExist;
}

export function ruleDataGetVariable(self: RuleDataLike, key: string): string {
  const v: string | undefined = self.variableMap.get(key);
  if (v !== undefined) return v;
  const big: string | null = self.getBigVariable(key);
  return big === null ? '' : big;
}

/** 上游 BaseBook.kt:19-24 putVariable：父接口成功后回写 GSON；空 map = "{}"，null 删 absent key 不回写 */
export function baseBookPutVariable(
  self: RuleDataLike,
  key: string,
  value: string | null,
  onWrite: (json: string) => void,
): boolean {
  const mapJsonBefore: string | null = null;
  const existed = ruleDataPutVariable(self, key, value);
  // 上游 if (super.putVariable(...)) — 父接口只在小变量写入时 true；null 删除按 keyExist
  const shouldWrite: boolean = (value !== null && value.length < 10000) || (value === null && existed);
  if (shouldWrite) {
    onWrite(gsonSorted(self.variableMap));
  }
  return existed || value !== null;
}

/** GSON.toJson(HashMap) 的确定性转写：排序后 JSON；空 map = "{}" */
export function gsonSorted(map: Map<string, string>): string {
  const keys: string[] = Array.from(map.keys()).sort();
  const plain: Record<string, string> = {};
  for (const k of keys) plain[k] = map.get(k) as string;
  return JSON.stringify(plain);
}

/** 上游 BaseBook.kt:26-32 putCustomVariable/getCustomVariable */
export function baseBookPutCustomVariable(
  self: RuleDataLike, value: string | null, onWrite: (json: string) => void,
): void {
  baseBookPutVariable(self, 'custom', value, onWrite);
}

export function baseBookGetCustomVariable(self: RuleDataLike): string {
  return ruleDataGetVariable(self, 'custom');
}

/** 上游 BookSource.kt:246-252 getDisplayVariableComment（BaseSource 同文） */
export function getDisplayVariableComment(variableComment: string | null, otherComment: string): string {
  if (variableComment === null || variableComment.trim().length === 0) {
    return otherComment;
  }
  return variableComment + '\n' + otherComment;
}

/** 上游 BaseSource.kt:240-246 setVariable 的键形与 null 删除语义（CacheManager 桩面） */
export class SourceVariableCache {
  private readonly memory: Map<string, string> = new Map<string, string>();

  setVariable(sourceKey: string, variable: string | null): void {
    const key: string = 'sourceVariable_' + sourceKey;
    if (variable === null) {
      this.memory.delete(key);
    } else {
      this.memory.set(key, variable);
    }
  }

  getVariable(sourceKey: string): string {
    const v: string | undefined = this.memory.get('sourceVariable_' + sourceKey);
    return v === undefined ? '' : v;
  }
}

/** 上游 ReadRecordSession 的求和输入面（start/end 时段） */
export interface ReadTimeSession {
  startTime: number;
  endTime: number;
}

/** 上游 ReadRecordRepository.kt:232-239 getBookCopyReadTime：sessions 求和 */
export function getBookCopyReadTime(
  sessions: ReadTimeSession[],
): number {
  let total = 0;
  for (const s of sessions) total += s.endTime - s.startTime;
  return total;
}
