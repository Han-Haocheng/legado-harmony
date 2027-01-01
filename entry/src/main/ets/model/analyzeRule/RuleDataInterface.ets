/**
 * RuleDataInterface —— 上游 model/analyzeRule/RuleDataInterface.kt（37 行）的 ArkTS 映射。
 *
 * 上游是带默认实现的 Kotlin 接口（putVariable / getVariable 默认体）。ArkTS 接口不能带方法体，
 * 本端把两个默认体原样落成同文件的导出函数 ruleDataPutVariable / ruleDataGetVariable，
 * 由实现类委托；接口本身只保留签名（variableMap / putVariable / putBigVariable / getVariable / getBigVariable）。
 */
export interface RuleDataInterface {
  variableMap: Map<string, string>;

  putVariable(key: string, value: string | null): boolean;

  putBigVariable(key: string, value: string | null): void;

  getVariable(key: string): string;

  getBigVariable(key: string): string | null;
}

/**
 * 上游 RuleDataInterface.putVariable 的默认实现（L9-26）：
 * value==null → 删除 variableMap 与 big 并返回 key 是否曾存在；
 * value.length < 10000 → 清 big 后写入 variableMap 返回 true；
 * 否则 → 删 variableMap、写 big，返回 key 是否曾存在。
 */
export function ruleDataPutVariable(target: RuleDataInterface, key: string, value: string | null): boolean {
  const keyExist: boolean = target.variableMap.has(key);
  if (value === null) {
    target.variableMap.delete(key);
    target.putBigVariable(key, null);
    return keyExist;
  }
  if (value.length < 10000) {
    target.putBigVariable(key, null);
    target.variableMap.set(key, value);
    return true;
  }
  target.variableMap.delete(key);
  target.putBigVariable(key, value);
  return keyExist;
}

/**
 * 上游 RuleDataInterface.getVariable 的默认实现（L28-30）：
 * variableMap 命中返回值，否则回落 getBigVariable，仍缺失返回空串。
 */
export function ruleDataGetVariable(target: RuleDataInterface, key: string): string {
  const value: string | undefined = target.variableMap.get(key);
  if (value !== undefined) {
    return value;
  }
  const big: string | null = target.getBigVariable(key);
  return big === null ? '' : big;
}
