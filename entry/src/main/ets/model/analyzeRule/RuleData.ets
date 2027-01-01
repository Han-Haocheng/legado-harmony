/**
 * RuleData —— 上游 model/analyzeRule/RuleData.kt（29 行）的 1:1 迁移。
 *
 * 与上游的形态映射：
 * - Kotlin 无参重载 getVariable(): String?（GSON.toJson(variableMap)，空表 null）在 ArkTS 不能与
 *   getVariable(key: String): String 同名重载，沿用本仓既有异名 getVariableJson()（调用面同步）。
 * - GSON.toJson(HashMap) → JSON.stringify；JSON 对象无序，语义同形（键序按链插入顺序）。
 */
import { RuleDataInterface, ruleDataGetVariable, ruleDataPutVariable } from './RuleDataInterface';

export class RuleData implements RuleDataInterface {
  variableMap: Map<string, string> = new Map<string, string>();

  putBigVariable(key: string, value: string | null): void {
    if (value === null) {
      this.variableMap.delete(key);
    } else {
      this.variableMap.set(key, value);
    }
  }

  getBigVariable(key: string): string | null {
    return null;
  }

  putVariable(key: string, value: string | null): boolean {
    return ruleDataPutVariable(this, key, value);
  }

  getVariable(key: string): string {
    return ruleDataGetVariable(this, key);
  }

  /** 上游 RuleData.getVariable(): String?（无参重载）；空 variableMap 返回 null。 */
  getVariableJson(): string | null {
    if (this.variableMap.size === 0) {
      return null;
    }
    const obj: Record<string, string> = {};
    this.variableMap.forEach((value: string, key: string) => {
      obj[key] = value;
    });
    return JSON.stringify(obj);
  }
}
