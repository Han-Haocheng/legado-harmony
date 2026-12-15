// case 替身：data/entities/BookSource.ts 的 import 面（issue #329）。
// 本 case 只断言 TocRule.parse —— 它只用本文件内的 TocRule/fromJson/nullableTextOf，
// 不触 Cache/CacheManager/SourceScope*/ExploreKind。替身只需「导出名在场、模块可加载」。
// 口径登记见 cases/txt-toc-rule-selector/README.md「证据边界」。

export class ExploreKind {}

export class FlexChildStyle {}

export class Cache {}

export class CacheManager {}

export class SourceScopeEvaluator {}

export class CacheDao {}

export const exploreKindsKey = 'exploreKinds';

export const extractExploreJsStr = (_value: string): string => '';

export const Logger: Record<string, (message: string) => void> = {
  error: (_message: string): void => {},
  info: (_message: string): void => {},
  warn: (_message: string): void => {},
};
