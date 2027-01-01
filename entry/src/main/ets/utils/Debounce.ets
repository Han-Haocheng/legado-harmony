/**
 * 上游 utils/Debounce.kt（129 行）1:1 落地：防抖核心（open class Debounce<T> + debounce() 工厂）。
 *
 * 平台边界（B 档平台替身，登记见 docs/known-deviations.md）：
 *  - android.os.SystemClock.uptimeMillis() → HandlerUtils.uptimeMillis()（默认 Date.now，测试注入假时钟）；
 *  - android.os.Handler + companion lazy mainHandler → HandlerUtils.buildMainHandler()（默认 setTimeout 事件循环，
 *    测试注入假 Handler）；每个 Debounce 实例持有 buildMainHandler() 的返回值，与上游「类级共享一个主线程 Handler」
 *    行为等价（同一主循环队列），差异仅在实例身份。
 *  - operator fun invoke() → 具名方法 invoke()（ArkTS 无运算符重载）。
 */
import { MainHandler, buildMainHandler, uptimeMillis } from './HandlerUtils';

export class Debounce<T> {
  wait: number;
  maxWait: number;
  leading: boolean;
  trailing: boolean;
  private readonly func: () => T;
  private readonly handler: MainHandler;
  private lastCallTime: number = -1;
  private lastInvokeTime: number = 0;
  private result: T | null = null;
  private hasTimer: boolean = false;
  private readonly timerExpiredRunnable: () => void;

  constructor(wait: number = 0, maxWait: number = -1, leading: boolean = false, trailing: boolean = true,
    func: () => T) {
    this.wait = wait;
    this.maxWait = maxWait;
    this.leading = leading;
    this.trailing = trailing;
    this.func = func;
    this.timerExpiredRunnable = () => {
      this.timerExpired();
    };
    this.maxWait = this.maxing ? Math.max(this.maxWait, this.wait) : this.maxWait;
    this.handler = buildMainHandler();
  }

  private get maxing(): boolean {
    return this.maxWait !== -1;
  }

  private invokeFunc(time: number): T {
    this.lastInvokeTime = time;
    const value: T = this.func();
    this.result = value;
    return value;
  }

  private startTimer(wait: number): void {
    this.hasTimer = true;
    this.handler.postDelayed(this.timerExpiredRunnable, wait);
  }

  private cancelTimer(): void {
    this.handler.removeCallbacks(this.timerExpiredRunnable);
  }

  private leadingEdge(time: number): T | null {
    this.lastInvokeTime = time;
    this.startTimer(this.wait);
    return this.leading ? this.invokeFunc(time) : this.result;
  }

  private trailingEdge(time: number): T | null {
    this.hasTimer = false;
    return this.trailing ? this.invokeFunc(time) : this.result;
  }

  private remainingWait(time: number): number {
    const timeSinceLastCall: number = time - this.lastCallTime;
    const timeSinceLastInvoke: number = time - this.lastInvokeTime;
    const timeWaiting: number = this.wait - timeSinceLastCall;
    return this.maxing ? Math.min(timeWaiting, this.maxWait - timeSinceLastInvoke) : timeWaiting;
  }

  private shouldInvoke(time: number): boolean {
    const timeSinceLastCall: number = time - this.lastCallTime;
    const timeSinceLastInvoke: number = time - this.lastInvokeTime;
    return this.lastCallTime === -1
      || timeSinceLastCall >= this.wait
      || timeSinceLastCall < 0
      || (this.maxing && timeSinceLastInvoke >= this.maxWait);
  }

  private timerExpired(): void {
    const time: number = uptimeMillis();
    if (this.shouldInvoke(time)) {
      this.trailingEdge(time);
    } else {
      this.startTimer(this.remainingWait(time));
    }
  }

  cancel(): void {
    if (this.hasTimer) {
      this.cancelTimer();
    }
    this.lastInvokeTime = 0;
    this.lastCallTime = -1;
    this.hasTimer = false;
  }

  flush(): T | null {
    return this.hasTimer ? this.trailingEdge(uptimeMillis()) : this.result;
  }

  pending(): boolean {
    return this.hasTimer;
  }

  /** 上游 operator fun invoke(): T? */
  invoke(): T | null {
    const time: number = uptimeMillis();
    const isInvoking: boolean = this.shouldInvoke(time);

    this.lastCallTime = time;

    if (isInvoking) {
      if (!this.hasTimer) {
        return this.leadingEdge(this.lastCallTime);
      }
      if (this.maxing) {
        this.startTimer(this.wait);
        return this.invokeFunc(this.lastCallTime);
      }
    }

    if (!this.hasTimer) {
      this.startTimer(this.wait);
    }

    return this.result;
  }
}

/** 上游 fun <T> debounce(wait, maxWait, leading, trailing, func) = Debounce(...) */
export function debounce<T>(wait: number = 0, maxWait: number = -1, leading: boolean = false,
  trailing: boolean = true, func: () => T): Debounce<T> {
  return new Debounce<T>(wait, maxWait, leading, trailing, func);
}
