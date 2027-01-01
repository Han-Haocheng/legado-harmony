/**
 * 上游 utils/HandlerUtils.kt（49 行）1:1 落地：主线程调度面。
 *
 * 上游形态 → ArkTS 对应（B 档平台替身，可证/失效范围见 docs/known-deviations.md）：
 *  - android.os.Looper/Handler/Thread：`buildMainHandler()` 默认返回基于 `setTimeout` 的主事件循环
 *    Handler（post/postDelayed/removeCallbacks），`isMainThread` 默认 true（ArkTS UI 线程；worker/taskpool
 *    各自独立模块实例）；测试经 `registerMainHandlerProvider` / `registerMainThreadProvider` 注入。
 *  - Handler.createAsync / Handler(Looper, Callback, Boolean)：异步消息屏障在 ArkTS 无对应 API，
 *    以 `postDelayed` 直接入主事件循环；失效范围：不保证同步屏障语义。
 *  - kotlinx.coroutines.Dispatchers.IO：`runOnIO` 的 IO 调度经 `registerIoExecutor` 注入，未注册时
 *    退化为 `setTimeout(task, 0)`（事件循环上执行，不是真正的 IO 线程）；上游 `CoroutineScope` 接收者
 *    去掉（ArkTS 无协程）。
 *  - android.os.SystemClock.uptimeMillis：`uptimeMillis()` 默认 `Date.now()`（非单调），测试经
 *    `registerUptimeMillisProvider` 注入假时钟（Debounce 用）。
 *  - io.legado.app.help.globalExecutor：`executeGlobal(task)` 经 `registerGlobalExecutor` 注入，
 *    未注册时退化为 `setTimeout(task, 0)`（AsyncFileHandler / LogUtils 清理用）。
 */

/** 主线程 Handler 替身抽象（对应 android.os.Handler 的 post/postDelayed/removeCallbacks 子集）。 */
export abstract class MainHandler {
  abstract post(runnable: () => void): void;
  abstract postDelayed(runnable: () => void, delayMillis: number): void;
  abstract removeCallbacks(runnable: () => void): void;
}

/** 默认主事件循环 Handler：setTimeout 入队，removeCallbacks 取消同一 runnable 的待触发定时器。 */
class TimeoutMainHandler extends MainHandler {
  private readonly timers: Map<() => void, number> = new Map<() => void, number>();

  post(runnable: () => void): void {
    this.postDelayed(runnable, 0);
  }

  postDelayed(runnable: () => void, delayMillis: number): void {
    const old: number | undefined = this.timers.get(runnable);
    if (old !== undefined) {
      clearTimeout(old);
    }
    const id: number = setTimeout(() => {
      this.timers.delete(runnable);
      runnable();
    }, delayMillis);
    this.timers.set(runnable, id);
  }

  removeCallbacks(runnable: () => void): void {
    const id: number | undefined = this.timers.get(runnable);
    if (id !== undefined) {
      clearTimeout(id);
      this.timers.delete(runnable);
    }
  }
}

let mainHandlerInstance: MainHandler | null = null;
let mainHandlerProvider: (() => MainHandler) | null = null;
let mainThreadProvider: (() => boolean) | null = null;
let uptimeProvider: (() => number) | null = null;
let ioExecutor: ((task: () => void) => void) | null = null;
let globalExecutor: ((task: () => void) => void) | null = null;

/** 测试/宿主注入主 Handler；null 还原默认实现。 */
export function registerMainHandlerProvider(provider: (() => MainHandler) | null): void {
  mainHandlerProvider = provider;
  mainHandlerInstance = null;
}

/** 测试/宿主注入主线程判定；null 还原默认 true。 */
export function registerMainThreadProvider(provider: (() => boolean) | null): void {
  mainThreadProvider = provider;
}

/** 测试/宿主注入单调时钟（对应 SystemClock.uptimeMillis）；null 还原 Date.now。 */
export function registerUptimeMillisProvider(provider: (() => number) | null): void {
  uptimeProvider = provider;
}

/** 宿主注入 IO 调度器（对应 Dispatchers.IO）；null 还原 setTimeout(task, 0)。 */
export function registerIoExecutor(executor: ((task: () => void) => void) | null): void {
  ioExecutor = executor;
}

/** 宿主注入全局线程池调度器（对应 help/globalExecutor）；null 还原 setTimeout(task, 0)。 */
export function registerGlobalExecutor(executor: ((task: () => void) => void) | null): void {
  globalExecutor = executor;
}

/** 上游 val isMainThread: Boolean get()：当前是否主线程。 */
export function isMainThread(): boolean {
  return mainThreadProvider !== null ? mainThreadProvider() : true;
}

/** 上游 SystemClock.uptimeMillis() 的替身时钟（Debounce 用）。 */
export function uptimeMillis(): number {
  return uptimeProvider !== null ? uptimeProvider() : Date.now();
}

/** 上游 fun buildMainHandler(): Handler。 */
export function buildMainHandler(): MainHandler {
  if (mainHandlerProvider !== null) {
    return mainHandlerProvider();
  }
  if (mainHandlerInstance === null) {
    mainHandlerInstance = new TimeoutMainHandler();
  }
  return mainHandlerInstance;
}

/** 上游 fun runOnUI(function: () -> Unit)。 */
export function runOnUI(fn: () => void): void {
  if (isMainThread()) {
    fn();
  } else {
    buildMainHandler().post(fn);
  }
}

/** 执行一次 IO 任务（Dispatchers.IO / 注入的调度器）。 */
export function executeIo(task: () => void): void {
  if (ioExecutor !== null) {
    ioExecutor(task);
  } else {
    setTimeout(task, 0);
  }
}

/** 上游 suspend fun CoroutineScope.runOnIO(function: () -> Unit)：主线程 → 派 IO，否则直接执行。 */
export function runOnIO(fn: () => void): void {
  if (isMainThread()) {
    executeIo(fn);
  } else {
    fn();
  }
}

/** 派发全局线程池任务（上游 io.legado.app.help.globalExecutor.execute）。 */
export function executeGlobal(task: () => void): void {
  if (globalExecutor !== null) {
    globalExecutor(task);
  } else {
    setTimeout(task, 0);
  }
}
