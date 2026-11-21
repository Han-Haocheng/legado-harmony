/**
 * 上游 `data/repository/ai/AiRetryUtils.kt`（90 行）的等价实现。
 *
 * 语义（与上游一致）：
 *  - 只重试「可重试失败」：网络层 IOException、HTTP 429/500/502/503/504、以及空响应；
 *  - 指数退避 baseDelay * 2^attempt，上限 maxDelay；带抖动（上游加了 jitter 避免并发同拍）；
 *  - 4xx（除 429）不重试；取消（本端 cancel 标记）不重试。
 *
 * ArkTS：没有协程取消，用 `isCancelled` 回调判断；没有 suspend lambda，传函数。
 */
import { AiHttpException } from '../../../domain/model/AiModels';
import { IOException } from '../../../help/http/IOException';
import { Logger } from '../../../utils/AppLog';

export class AiRetryUtils {
  static readonly DEFAULT_MAX_ATTEMPTS: number = 3;
  static readonly BASE_DELAY_MS: number = 800;
  static readonly MAX_DELAY_MS: number = 8000;

  static isRetryable(error: Object): boolean {
    if (error instanceof AiHttpException) {
      const status: number = (error as AiHttpException).statusCode;
      return status === 429 || status === 500 || status === 502 || status === 503
        || status === 504;
    }
    return error instanceof IOException;
  }

  static delayFor(attempt: number): number {
    const base: number = AiRetryUtils.BASE_DELAY_MS * Math.pow(2, attempt);
    const capped: number = base > AiRetryUtils.MAX_DELAY_MS ? AiRetryUtils.MAX_DELAY_MS : base;
    // 抖动 0..25%：并发请求不同拍重试
    const jitter: number = Math.floor(Math.random() * (capped * 0.25));
    return capped + jitter;
  }

  /**
   * 执行一次可重试操作。maxAttempts 含首次尝试（上游 retryCount=2 表示最多 3 次）。
   * isCancelled 为 true 时立即抛出最后一次错误，不再等待。
   */
  static async run<T>(operation: () => Promise<T>, maxAttempts: number,
    isCancelled: () => boolean): Promise<T> {
    const attempts: number = maxAttempts < 1 ? 1 : maxAttempts;
    let lastError: Object = new Error('AI retry: no attempt');
    for (let attempt = 0; attempt < attempts; attempt++) {
      try {
        return await operation();
      } catch (err) {
        lastError = err;
        const retryable: boolean = AiRetryUtils.isRetryable(err);
        const isLast: boolean = attempt >= attempts - 1;
        if (!retryable || isLast || isCancelled()) {
          throw AiRetryUtils.toError(err);
        }
        const delay: number = AiRetryUtils.delayFor(attempt);
        Logger.warn('AI request failed (attempt ' + (attempt + 1).toString() + '/'
          + attempts.toString() + '), retry in ' + delay.toString() + 'ms: '
          + (err instanceof Error ? (err as Error).message : String(err)));
        await AiRetryUtils.sleep(delay);
      }
    }
    throw AiRetryUtils.toError(lastError);
  }

  /** ArkTS 只允许 throw Error 子类（arkts-limited-throw）：把任意异常折成 Error 保留原文 */
  static toError(err: Object): Error {
    if (err instanceof Error) {
      return err as Error;
    }
    return new Error(String(err));
  }

  static sleep(millis: number): Promise<void> {
    return new Promise<void>((resolve: () => void) => {
      setTimeout(resolve, millis);
    });
  }
}
