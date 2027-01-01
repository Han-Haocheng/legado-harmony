/**
 * 上游 api/controller/ReplaceRuleController.kt（99 行）1:1 落盘：#679 D1（卡 #682）。
 *
 * 平台边界（B 档替身登记见 docs/known-deviations.md）：
 *  - appDb.replaceRuleDao → AppModule.replaceRules（同名 DAO 方法，Room 同步 → Promise）；
 *  - GSON.fromJsonObject/fromJsonArray → JSON.parse + ReplaceRule 字段逐项读取；
 *  - GSON.toJson → JSON.stringify（语义等价，prettyPrint 文本形态不同，golden 按解析后结构对比）；
 *  - utils.replace(regex, replacement, timeout) → ReplaceRuleEngine.replaceAllWithGroups；
 *    timeout 仅进入 RegexDeadlineSequence 前后检查（无法打断单次 RegExp 回溯）；@js: 替换不支持；
 *  - Throwable.stackTraceStr → utils/ThrowableExtensions.ets#stackTraceStr（栈文本形态不同，不逐字对拍）。
 */
import { ReturnData } from '../ReturnData';
import { ReplaceRule, ReplaceRuleInit } from '../../data/entities/ReplaceRule';
import { AppModule } from '../../di/AppModule';
import { replaceAllWithGroups, replaceLiteralAll } from '../../utils/ReplaceRuleEngine';
import { RegexDeadlineSequence } from '../../utils/RegexDeadlineSequence';
import { stackTraceStr } from '../../utils/ThrowableExtensions';

type JsonRecord = Record<string, Object>;

function textOr(raw: JsonRecord, key: string, fallback: string): string {
  const value: Object | undefined = raw[key];
  if (value === undefined || value === null) {
    return fallback;
  }
  return String(value);
}

function nullableText(raw: JsonRecord, key: string): string | null {
  const value: Object | undefined = raw[key];
  if (value === undefined || value === null) {
    return null;
  }
  return String(value);
}

function numberOr(raw: JsonRecord, key: string, fallback: number): number {
  const value: Object | undefined = raw[key];
  if (value === undefined || value === null) {
    return fallback;
  }
  const parsed: number = Number(value);
  return Number.isFinite(parsed) ? parsed : fallback;
}

function booleanOr(raw: JsonRecord, key: string, fallback: boolean): boolean {
  const value: Object | undefined = raw[key];
  if (value === undefined || value === null) {
    return fallback;
  }
  if (typeof value === 'boolean') {
    return value as boolean;
  }
  return String(value) === 'true';
}

function isJsonRecord(value: Object | null | undefined): boolean {
  if (value === null || value === undefined) return false;
  if (typeof value !== 'object') return false;
  return !Array.isArray(value);
}

function replaceRuleFromRecord(raw: JsonRecord): ReplaceRule {
  const init: ReplaceRuleInit = {
    id: numberOr(raw, 'id', 0),
    name: textOr(raw, 'name', ''),
    group: nullableText(raw, 'group'),
    pattern: textOr(raw, 'pattern', ''),
    replacement: textOr(raw, 'replacement', ''),
    scope: nullableText(raw, 'scope'),
    scopeTitle: booleanOr(raw, 'scopeTitle', false),
    scopeContent: booleanOr(raw, 'scopeContent', true),
    excludeScope: nullableText(raw, 'excludeScope'),
    isEnabled: booleanOr(raw, 'isEnabled', true),
    isRegex: booleanOr(raw, 'isRegex', true),
    timeoutMillisecond: numberOr(raw, 'timeoutMillisecond', 3000),
    order: numberOr(raw, 'order', -2147483648),
  };
  return new ReplaceRule(init);
}

/** 上游 GSON.fromJsonObject<ReplaceRule>(text).getOrNull()：非对象/坏 JSON/null → null */
function parseReplaceRuleJson(text: string): ReplaceRule | null {
  let parsed: Object | null = null;
  try {
    parsed = JSON.parse(text) as Object | null;
  } catch (err) {
    return null;
  }
  if (!isJsonRecord(parsed)) {
    return null;
  }
  return replaceRuleFromRecord(parsed as JsonRecord);
}

export class ReplaceRuleController {
  static async allRules(): Promise<ReturnData> {
    const rules: ReplaceRule[] = await AppModule.replaceRules.getAll();
    const returnData: ReturnData = new ReturnData();
    returnData.setData(JSON.stringify(rules));
    return returnData;
  }

  static async saveRule(postData: string | null): Promise<ReturnData> {
    const returnData: ReturnData = new ReturnData();
    if (postData === null) {
      return returnData.setErrorMsg('数据不能为空');
    }
    const rule: ReplaceRule | null = parseReplaceRuleJson(postData);
    if (rule === null) {
      returnData.setErrorMsg('格式不对');
    } else {
      if (rule.order === -2147483648) {
        rule.order = (await AppModule.replaceRules.maxOrder()) + 1;
      }
      await AppModule.replaceRules.insert(rule);
      returnData.setData(rule);
    }
    return returnData;
  }

  static async delete(postData: string | null): Promise<ReturnData> {
    const returnData: ReturnData = new ReturnData();
    if (postData === null) {
      return returnData.setErrorMsg('数据不能为空');
    }
    const rule: ReplaceRule | null = parseReplaceRuleJson(postData);
    if (rule === null) {
      returnData.setErrorMsg('格式不对');
    } else {
      await AppModule.replaceRules.delete(rule.id);
      returnData.setData(rule);
    }
    return returnData;
  }

  /**
   * 传入测试数据格式：{ rule: Replace, text: "xxx" }；rule 可为对象或 JSON 字符串。
   */
  static async testRule(postData: string | null): Promise<ReturnData> {
    const returnData: ReturnData = new ReturnData();
    if (postData === null) {
      return returnData.setErrorMsg('数据不能为空');
    }
    let mapValue: Object | null = null;
    try {
      mapValue = JSON.parse(postData) as Object | null;
    } catch (err) {
      mapValue = null;
    }
    if (!isJsonRecord(mapValue)) {
      return returnData.setErrorMsg('格式不对');
    }
    const map: JsonRecord = mapValue as JsonRecord;
    let rule: ReplaceRule | null = null;
    const rawRule: Object | undefined = map['rule'];
    if (rawRule !== undefined && rawRule !== null) {
      if (typeof rawRule === 'string') {
        rule = parseReplaceRuleJson(rawRule as string);
      } else if (isJsonRecord(rawRule)) {
        rule = replaceRuleFromRecord(rawRule as JsonRecord);
      }
    }
    if (rule === null) {
      returnData.setErrorMsg('格式不对');
      return returnData;
    }
    if (rule.pattern.length === 0) {
      returnData.setErrorMsg('替换规则不能为空');
    }
    const textValue: Object | undefined = map['text'];
    const text: string = textValue as string;
    let content: string;
    try {
      if (rule.isRegex) {
        const deadline: RegexDeadlineSequence =
          new RegexDeadlineSequence(text, rule.getValidTimeoutMillisecond());
        deadline.check();
        content = replaceAllWithGroups(text, rule.pattern, rule.replacement);
        deadline.check();
      } else {
        content = replaceLiteralAll(text, rule.pattern, rule.replacement);
      }
    } catch (err) {
      content = stackTraceStr(err as Error);
    }
    returnData.setData(content);
    return returnData;
  }
}
