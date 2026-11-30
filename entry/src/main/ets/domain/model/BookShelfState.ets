/**
 * BookShelfState —— 上游 domain/model/BookShelfState.kt（7 行）逐项复刻。
 *
 * enum class 三个值、顺序与名字照抄（本仓枚举用 ArkTS enum，见 common/Constants.ets 的 BookOrigin）。
 */
export enum BookShelfState {
  IN_SHELF = 'IN_SHELF',
  SAME_NAME_AUTHOR = 'SAME_NAME_AUTHOR',
  NOT_IN_SHELF = 'NOT_IN_SHELF'
}
