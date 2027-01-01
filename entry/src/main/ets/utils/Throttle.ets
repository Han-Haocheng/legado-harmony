/**
 * 上游 utils/Throttle.kt（16 行）1:1 落地：节流 = wait 同时作 wait/maxWait 的防抖。
 * 依赖 utils/Debounce.ets（平台替身同 Debounce）。
 */
import { Debounce } from './Debounce';

export class Throttle<T> extends Debounce<T> {
  constructor(wait: number = 0, leading: boolean = true, trailing: boolean = true, func: () => T) {
    super(wait, wait, leading, trailing, func);
  }
}

/** 上游 fun <T> throttle(wait, leading, trailing, func) = Throttle(...) */
export function throttle<T>(wait: number = 0, leading: boolean = true, trailing: boolean = true,
  func: () => T): Throttle<T> {
  return new Throttle<T>(wait, leading, trailing, func);
}
