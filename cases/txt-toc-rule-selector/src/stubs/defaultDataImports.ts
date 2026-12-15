// case 替身：help/DefaultData.ts 的 import 面（issue #329）。
// 本 case 只断言 DefaultData.txtTocRules()：纯字面量构造，不触 readConfigs / dictRules / 版本门控 / 落库。
// 因此这里只要求「导出名在场、模块可加载」；所有替身方法都是空实现，且不被任何被测断言调用。
// 口径登记见 cases/txt-toc-rule-selector/README.md「证据边界」。

export class ReadBookConfig {
  static normalize(raw: unknown): unknown { return raw; }
}

export class DictRule {}

export class DictRuleDao {}

export class DictRuleDaoImpl {}

export class TxtTocRuleDao {}

export class TxtTocRuleDaoImpl {}

export class AppDatabase {
  static async init(_context: unknown): Promise<void> {}
  static getStore(): Record<string, unknown> { return {}; }
}

export const AppConfigStore: Record<string, unknown> = {
  preferences: {},
  putInt: (_key: string, _value: number): void => {},
};

export const compatDsInt = (_prefs: unknown, _key: string, fallback: number): number => fallback;

export const Logger: Record<string, (message: string) => void> = {
  error: (_message: string): void => {},
  info: (_message: string): void => {},
  warn: (_message: string): void => {},
};

export const common: Record<string, unknown> = {};

export const util: Record<string, unknown> = {};
