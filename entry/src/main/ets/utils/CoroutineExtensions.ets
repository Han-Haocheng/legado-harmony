/**
 * 上游 utils/CoroutineExtensions.kt（37 行）1:1 落地：
 *
 *   class TimeoutCancellationException(msg: String) : CancellationException(msg)
 *   suspend fun <T> withTimeoutAsync(delayMillis: Long, block: suspend CoroutineScope.() -> T): T
 *   suspend fun <T> withTimeoutOrNullAsync(delayMillis: Long, block: suspend CoroutineScope.() -> T): T?
 *
 * 平台边界（档 4 替身，koroutine → Promise/async）：
 *  - kotlinx.coroutines 取消语义 → Promise.race：超时后 reject TimeoutCancellationException，
 *    不再等待 block；不中止已经发出的异步工作（与既有 BookSourceCheckRepository 的 withTimeout 同口径）。
 *  - suspendCancellableCoroutine / Coroutine.async → 原生 Promise + setTimeout；
 *    block 在微任务中启动（对应 Coroutine.async 的调度），超时计时器在 block 完成/失败时清理。
 *  - CancellationException → TimeoutCancellationException extends Error（instanceof 可判）。
 *  - block 的协程接收者 CoroutineScope → 无参异步函数 () => Promise<T>。
 */
export class TimeoutCancellationException extends Error {
  constructor(msg: string) {
    super(msg);
    this.name = 'TimeoutCancellationException';
  }
}

/** 上游 suspend fun <T> withTimeoutAsync(delayMillis: Long, block: suspend CoroutineScope.() -> T): T */
export function withTimeoutAsync<T>(delayMillis: number, block: () => Promise<T>): Promise<T> {
  return new Promise<T>((resolve: (value: T) => void, reject: (reason: Object) => void) => {
    let settled: boolean = false;
    const timer: number = setTimeout(() => {
      if (!settled) {
        settled = true;
        reject(new TimeoutCancellationException('Timed out waiting for ' + String(delayMillis) + ' ms'));
      }
    }, delayMillis);
    Promise.resolve().then(() => block()).then((value: T) => {
      if (!settled) {
        settled = true;
        clearTimeout(timer);
        resolve(value);
      }
    }, (err: Object) => {
      if (!settled) {
        settled = true;
        clearTimeout(timer);
        reject(err);
      }
    });
  });
}

/** 上游 suspend fun <T> withTimeoutOrNullAsync(delayMillis: Long, block): T?（超时 → null） */
export async function withTimeoutOrNullAsync<T>(delayMillis: number, block: () => Promise<T>): Promise<T | null> {
  try {
    return await withTimeoutAsync(delayMillis, block);
  } catch (e) {
    if (e instanceof TimeoutCancellationException) {
      return null;
    }
    // arkts-limited-throw：catch 变量静态类型不是 Error，显式 as Error（对象不变、类型不丢）
    throw e as Error;
  }
}
