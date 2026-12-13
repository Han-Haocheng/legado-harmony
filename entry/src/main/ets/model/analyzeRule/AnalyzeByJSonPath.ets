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

export class AnalyzeByJSonPath {
  private readonly root: Object | null;

  constructor(json: Object) {
    if (typeof json === 'string') {
      try {
        this.root = JSON.parse(json as string) as Object;
      } catch (e) {
        this.root = null;
      }
    } else {
      this.root = json;
    }
  }

  /** P2（Goal #183）：$.a.b[0] 级最小解析（纯函数；递归下降/通配/问号过滤不支持——保持显式报错）。 */
  private resolve(rule: string): Object | null {
    const trimmed: string = rule.trim();
    if (trimmed.indexOf('..') >= 0 || trimmed.indexOf('*') >= 0 || trimmed.indexOf('?') >= 0) {
      throw new JsonPathUnsupportedError(rule);
    }
    if (!trimmed.startsWith('$')) {
      throw new JsonPathUnsupportedError(rule);
    }
    let current: Object | null = this.root;
    const rest: string = trimmed.substring(1);
    // 分词：.key / ['key'] / [0]；键里不允许 . 与 ]（最小子集）。
    const tokens: string[] = [];
    let i: number = 0;
    while (i < rest.length) {
      const c: string = rest.charAt(i);
      if (c === '.') {
        let key: string = '';
        i++;
        while (i < rest.length && rest.charAt(i) !== '.' && rest.charAt(i) !== '[') {
          key += rest.charAt(i);
          i++;
        }
        if (key.length > 0) {
          tokens.push(key);
        }
      } else if (c === '[') {
        const close: number = rest.indexOf(']', i);
        if (close < 0) {
          throw new JsonPathUnsupportedError(rule);
        }
        const inner: string = rest.substring(i + 1, close);
        if ((inner.startsWith("'") && inner.endsWith("'")) || (inner.startsWith('"') && inner.endsWith('"'))) {
          tokens.push(inner.substring(1, inner.length - 1));
        } else {
          const idx: number = parseInt(inner, 10);
          if (isNaN(idx)) {
            throw new JsonPathUnsupportedError(rule);
          }
          tokens.push('[' + String(idx) + ']');
        }
        i = close + 1;
      } else {
        throw new JsonPathUnsupportedError(rule);
      }
    }
    for (const token of tokens) {
      if (current === null || current === undefined) {
        return null;
      }
      if (token.startsWith('[')) {
        const idx: number = parseInt(token.substring(1, token.length - 1), 10);
        if (!Array.isArray(current)) {
          throw new JsonPathUnsupportedError(rule);
        }
        const arr: Object[] = current as Object[];
        if (idx < 0 || idx >= arr.length) {
          return null;
        }
        current = arr[idx];
      } else {
        const obj: Record<string, Object> = current as Record<string, Object>;
        const v: Object | null = obj[token] === undefined ? null : obj[token];
        current = v;
      }
    }
    return current;
  }

  getString(rule: string): string | null {
    const v: Object | null = this.resolve(rule);
    if (v === null || v === undefined) {
      return null;
    }
    if (typeof v === 'string') {
      return v as string;
    }
    return String(v);
  }

  getStringList(rule: string): string[] {
    const v: Object | null = this.resolve(rule);
    if (v === null || v === undefined) {
      return [];
    }
    if (!Array.isArray(v)) {
      throw new JsonPathUnsupportedError(rule);
    }
    const arr: Object[] = v as Object[];
    const out: string[] = [];
    for (const item of arr) {
      out.push(typeof item === 'string' ? item as string : JSON.stringify(item));
    }
    return out;
  }

  getObject(rule: string): Object {
    const v: Object | null = this.resolve(rule);
    if (v !== null && v !== undefined && typeof v === 'object' && !Array.isArray(v)) {
      return v;
    }
    throw new JsonPathUnsupportedError(rule);
  }

  getList(rule: string): Object[] {
    const v: Object | null = this.resolve(rule);
    if (v !== null && v !== undefined && Array.isArray(v)) {
      return v as Object[];
    }
    throw new JsonPathUnsupportedError(rule);
  }
}
