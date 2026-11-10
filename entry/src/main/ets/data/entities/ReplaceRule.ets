import { compileRuleRegex } from '../../utils/JavaRegexCompat';
// Kotlin 源: .refs/replace-exp/src/ReplaceRule.kt（已去 Parcelable / Room / R.string 的纯逻辑版）
//
// 对照约定：
//   1. Kotlin 的 `var 字段 = 默认值` 逐项对应同名同类型字段和默认值（order 的 Int.MIN_VALUE -> -2147483648）。
//   2. Kotlin 的 `val regex by lazy { pattern.toRegex() }` 在这里不缓存：JS 侧全局替换要带 g 标志的
//      RegExp，由 ReplaceRuleEngine.replaceAllWithGroups 每次现构造；lazy 只影响性能，不影响结果。
//   3. 构造参数抽成显式 interface ReplaceRuleInit（ArkTS 不接受内联对象字面量类型，也不接受 Partial<>）。
//   4. 本 .ets 与 .refs/replace-exp/ts/ReplaceRule.ts 逐字相同，仅 import 后缀与文件名不同。

/** ReplaceRule 的构造参数，等价于 Kotlin data class 的默认参数（不传即为 Kotlin 默认值）。 */
export interface ReplaceRuleInit {
  id?: number;
  name?: string;
  group?: string | null;
  pattern?: string;
  replacement?: string;
  scope?: string | null;
  scopeTitle?: boolean;
  scopeContent?: boolean;
  excludeScope?: string | null;
  isEnabled?: boolean;
  isRegex?: boolean;
  timeoutMillisecond?: number;
  order?: number;
}

/**
 * 替换净化规则。字段名、类型、默认值与 Kotlin 版一致；Kotlin 里是 var 的这里也是可写字段。
 */
export class ReplaceRule {
  id: number;
  name: string;
  group: string | null;
  pattern: string;
  replacement: string;
  scope: string | null;
  scopeTitle: boolean;
  scopeContent: boolean;
  excludeScope: string | null;
  isEnabled: boolean;
  isRegex: boolean;
  timeoutMillisecond: number;
  /** Kotlin: Int.MIN_VALUE */
  order: number;

  constructor(init: ReplaceRuleInit) {
    this.id = init.id !== undefined ? init.id : 0;
    this.name = init.name !== undefined ? init.name : "";
    this.group = init.group !== undefined ? init.group : null;
    this.pattern = init.pattern !== undefined ? init.pattern : "";
    this.replacement = init.replacement !== undefined ? init.replacement : "";
    this.scope = init.scope !== undefined ? init.scope : null;
    this.scopeTitle = init.scopeTitle !== undefined ? init.scopeTitle : false;
    this.scopeContent = init.scopeContent !== undefined ? init.scopeContent : true;
    this.excludeScope = init.excludeScope !== undefined ? init.excludeScope : null;
    this.isEnabled = init.isEnabled !== undefined ? init.isEnabled : true;
    this.isRegex = init.isRegex !== undefined ? init.isRegex : true;
    this.timeoutMillisecond = init.timeoutMillisecond !== undefined ? init.timeoutMillisecond : 3000;
    this.order = init.order !== undefined ? init.order : -2147483648;
  }

  /** Kotlin: fun isValid(): Boolean */
  isValid(): boolean {
    if (this.pattern.length === 0) return false;
    if (this.isRegex) {
      // 用方言兼容编译判断，避免 Java 内联标志导致规则被判为无效
      if (compileRuleRegex(this.pattern) === null) {
        return false;
      }
      // Kotlin: if (pattern.endsWith('|') && !pattern.endsWith("\\|")) return false
      if (this.pattern.endsWith("|") && !this.pattern.endsWith("\\|")) return false;
    }
    return true;
  }

  /** Kotlin: fun getValidTimeoutMillisecond(): Long = if (timeoutMillisecond <= 0) 3000L else timeoutMillisecond */
  getValidTimeoutMillisecond(): number {
    return this.timeoutMillisecond <= 0 ? 3000 : this.timeoutMillisecond;
  }
}
