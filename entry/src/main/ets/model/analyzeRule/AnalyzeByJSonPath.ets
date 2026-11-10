import { RuleAnalyzer } from './RuleAnalyzer';

/**
 * ArkTS 侧的 JSONPath 求解器（L1a 缺口，见 README「还缺什么」）。
 *
 * TS 转写版（ts/jsonPath.ts + ts/analyzeByJsonPath.ts）已经在 golden 上验收
 * （syn-10 的 9 条 JSONPath 断言全部一致）；ArkTS 侧还需要把 JSON 值建模成
 * ArkTS 可表达的类型（没有 any），本次先显式抛错而不是静默返回空串。
 * 影响面：28 个真实源全部是 CSS 模式，@json: 只在 L1b 的接口类书源里出现。
 */
export class JsonPathUnsupportedError extends Error {
  readonly rule: string;
  constructor(rule: string) {
    super('jsonpath is not supported in the ArkTS port yet: ' + rule.substring(0, 120));
    this.name = 'JsonPathUnsupportedError';
    this.rule = rule;
  }
}

export class AnalyzeByJsonPath {
  constructor(json: Object) {
  }

  getString(rule: string): string | null {
    throw new JsonPathUnsupportedError(rule);
  }

  getStringList(rule: string): string[] {
    throw new JsonPathUnsupportedError(rule);
  }

  getObject(rule: string): Object {
    throw new JsonPathUnsupportedError(rule);
  }

  getList(rule: string): Object[] {
    throw new JsonPathUnsupportedError(rule);
  }
}
