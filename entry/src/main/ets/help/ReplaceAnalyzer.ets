import { ReplaceRule } from '../data/entities/ReplaceRule';
import { NoStackTraceException } from '../exception/NoStackTraceException';
import { jsonPath } from '../utils/JsonExtensions';
import type { ReadContext } from '../utils/JsonExtensions';

/**
 * 上游：app/src/main/java/io/legado/app/help/ReplaceAnalyzer.kt（46 行）
 *
 * 替换规则 JSON 解析（新格式 GSON 字段；旧格式 id/regex/replaceSummary/replacement/isRegex/useTo/enable/serialNumber）。
 *
 * 平台边界：
 *  - Result<T>（runCatching）+ getOrThrow() → 本端直接返回 T、失败抛错（与上游调用点 getOrThrow 的最终行为一致；
 *    需要 getOrNull 语义的调用方自行 try/catch，见 docs/known-deviations.md「API 映射约定」Result<T> 行）；
 *  - GSON.fromJsonObject<ReplaceRule>(json.trim()) → 本端 JSON.parse + 逐字段绑定（缺字段取 Kotlin 默认值，
 *    见 cases/help-h1-basics/README.md 的 Gson 替身边界）；失败（非对象 / 坏 JSON / 原始类型字段为 null）→ null 走旧格式；
 *  - jsonPath.parse(item).jsonString() → jsonPath.parseObject(item).jsonString()（ArkTS 无重载，拆名）。
 *  - id 字段缺省：Kotlin ReplaceRule() 的默认 id 是 System.currentTimeMillis()，本端 ReplaceRuleInit 默认 0；缺省时
 *    降级路径按 Date.now() 对齐，新格式缺省 id 的数值差异不进入契约（调用方/store 以自增主键落库）。
 */
function isJsonObject(value: Object | null): boolean {
  return value !== null && value !== undefined && typeof value === 'object' && !Array.isArray(value);
}

function gsonString(value: Object): string {
  if (typeof value === 'string') {
    return value as string;
  }
  if (typeof value === 'number' || typeof value === 'boolean') {
    return String(value);
  }
  return JSON.stringify(value);
}

function gsonLong(value: Object): number {
  if (typeof value === 'number') {
    return Math.trunc(value as number);
  }
  return Number(value);
}

function gsonInt(value: Object): number {
  return gsonLong(value);
}

function gsonBoolean(value: Object): boolean {
  if (typeof value === 'boolean') {
    return value as boolean;
  }
  return String(value) === 'true';
}

/**
 * 上游 GSON.fromJsonObject<ReplaceRule>(json).getOrNull()：
 * 非对象 / 坏 JSON / 字段绑定抛错 → null；成功 → ReplaceRule（缺字段取 Kotlin 默认值）。
 */
function gsonReplaceRule(json: string): ReplaceRule | null {
  let parsed: Object | null = null;
  try {
    parsed = JSON.parse(json) as Object | null;
  } catch (e) {
    return null;
  }
  if (!isJsonObject(parsed)) {
    return null;
  }
  const record: Record<string, Object | null> = parsed as Record<string, Object | null>;
  const rule: ReplaceRule = new ReplaceRule({});
  try {
    const id: Object | null | undefined = record['id'];
    if (id !== undefined) {
      if (id === null) {
        return null;
      }
      rule.id = gsonLong(id as Object);
    }
    const name: Object | null | undefined = record['name'];
    if (name !== undefined) {
      if (name === null) {
        return null;
      }
      rule.name = gsonString(name as Object);
    }
    const group: Object | null | undefined = record['group'];
    if (group !== undefined) {
      rule.group = group === null ? null : gsonString(group as Object);
    }
    const pattern: Object | null | undefined = record['pattern'];
    if (pattern !== undefined) {
      if (pattern === null) {
        return null;
      }
      rule.pattern = gsonString(pattern as Object);
    }
    const replacement: Object | null | undefined = record['replacement'];
    if (replacement !== undefined) {
      if (replacement === null) {
        return null;
      }
      rule.replacement = gsonString(replacement as Object);
    }
    const scope: Object | null | undefined = record['scope'];
    if (scope !== undefined) {
      rule.scope = scope === null ? null : gsonString(scope as Object);
    }
    const scopeTitle: Object | null | undefined = record['scopeTitle'];
    if (scopeTitle !== undefined) {
      if (scopeTitle === null) {
        return null;
      }
      rule.scopeTitle = gsonBoolean(scopeTitle as Object);
    }
    const scopeContent: Object | null | undefined = record['scopeContent'];
    if (scopeContent !== undefined) {
      if (scopeContent === null) {
        return null;
      }
      rule.scopeContent = gsonBoolean(scopeContent as Object);
    }
    const excludeScope: Object | null | undefined = record['excludeScope'];
    if (excludeScope !== undefined) {
      rule.excludeScope = excludeScope === null ? null : gsonString(excludeScope as Object);
    }
    const isEnabled: Object | null | undefined = record['isEnabled'];
    if (isEnabled !== undefined) {
      if (isEnabled === null) {
        return null;
      }
      rule.isEnabled = gsonBoolean(isEnabled as Object);
    }
    const isRegex: Object | null | undefined = record['isRegex'];
    if (isRegex !== undefined) {
      if (isRegex === null) {
        return null;
      }
      rule.isRegex = gsonBoolean(isRegex as Object);
    }
    const timeoutMillisecond: Object | null | undefined = record['timeoutMillisecond'];
    if (timeoutMillisecond !== undefined) {
      if (timeoutMillisecond === null) {
        return null;
      }
      rule.timeoutMillisecond = gsonLong(timeoutMillisecond as Object);
    }
    const order: Object | null | undefined = record['order'];
    if (order !== undefined) {
      if (order === null) {
        return null;
      }
      rule.order = gsonInt(order as Object);
    }
  } catch (e) {
    return null;
  }
  return rule;
}

export class ReplaceAnalyzer {
  /** 上游 fun jsonToReplaceRules(json: String): Result<MutableList<ReplaceRule>>（失败抛错） */
  static jsonToReplaceRules(json: string): ReplaceRule[] {
    const replaceRules: ReplaceRule[] = [];
    const rootContext: ReadContext = jsonPath.parse(json);
    const parsedItems: Object | null = JSON.parse(rootContext.jsonString()) as Object | null;
    if (!Array.isArray(parsedItems)) {
      throw new Error('ClassCastException: root is not a List');
    }
    const items: Object[] = parsedItems as Object[];
    for (let i: number = 0; i < items.length; i++) {
      const jsonItem: ReadContext = jsonPath.parseObject(items[i]);
      const rule: ReplaceRule = ReplaceAnalyzer.jsonToReplaceRule(jsonItem.jsonString());
      if (rule.isValid()) {
        replaceRules.push(rule);
      }
    }
    return replaceRules;
  }

  /** 上游 fun jsonToReplaceRule(json: String): Result<ReplaceRule>（失败抛错） */
  static jsonToReplaceRule(json: string): ReplaceRule {
    const trimmed: string = json.trim();
    const replaceRule: ReplaceRule | null = gsonReplaceRule(trimmed);
    if (replaceRule === null || replaceRule.pattern.length === 0) {
      const jsonItem: ReadContext = jsonPath.parse(trimmed);
      const rule: ReplaceRule = new ReplaceRule({});
      const id: number | null = jsonItem.readLong('$.id');
      rule.id = id !== null ? id : Date.now();
      const pattern: string | null = jsonItem.readString('$.regex');
      rule.pattern = pattern !== null ? pattern : '';
      if (rule.pattern.length === 0) {
        throw new NoStackTraceException('格式不对');
      }
      const name: string | null = jsonItem.readString('$.replaceSummary');
      rule.name = name !== null ? name : '';
      const replacement: string | null = jsonItem.readString('$.replacement');
      rule.replacement = replacement !== null ? replacement : '';
      const isRegex: boolean | null = jsonItem.readBool('$.isRegex');
      rule.isRegex = isRegex === true;
      rule.scope = jsonItem.readString('$.useTo');
      const isEnabled: boolean | null = jsonItem.readBool('$.enable');
      rule.isEnabled = isEnabled === true;
      const order: number | null = jsonItem.readInt('$.serialNumber');
      rule.order = order !== null ? order : 0;
      return rule;
    }
    return replaceRule;
  }
}
