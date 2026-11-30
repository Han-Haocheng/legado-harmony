/**
 * MatchMode —— 上游 domain/model/MatchMode.kt（10 行）逐项复刻。
 *
 * 形态差异：上游是「带 value 的 enum + companion of()」，ArkTS 的 enum 不能挂方法，
 * 所以用本仓既有写法（同 domain/model/AiModels.ets 的 AiCapability）：类 + 静态常量，
 * 这样 MatchMode.DEFAULT / MatchMode.EXACT 与 MatchMode.of(v) 的调用形态与上游一致。
 * 注意：常量本身就是 int 值，上游的 .value 访问在本端不再需要。
 */
export class MatchMode {
  static readonly DEFAULT: number = 0;
  static readonly EXACT: number = 1;

  /** 上游 companion object { fun of(value: Int) = entries.getOrElse(value) { DEFAULT } } */
  static of(value: number): number {
    if (value === MatchMode.EXACT) {
      return MatchMode.EXACT;
    }
    return MatchMode.DEFAULT;
  }
}
