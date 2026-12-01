/**
 * MangaAiRetryBudget —— 上游 MangaAiRetryBudget.kt（29 行）逐项复刻。
 * 同一次逻辑 AI 请求内，传输重试与响应纠正共用一个预算。
 *
 * 形态差异与依赖：
 *  - suspend fun -> Promise<void>；delay -> sleep（setTimeout 包装）；
 *  - 协程取消/超时：约定取消 = { name: 'CancellationError' | 'AbortError' }，超时 = { name: 'TimeoutError' }，
 *    有正式取消封装后只替换 isCancellation / isTimeout 两处；
 *  - IOException / SSLException：ArkTS 无此类型，用 isNetworkFailure / isSslFailure 按 error.code 判定，http 栈落地时改指真实 code；
 *  - AiHttpException（domain/model 尚未落地）-> MangaAiHttpFailureLike 鸭子契约，按 statusCode 判定；正式类型落地后改 import。
 */

export class MangaAiEmptyResponseException extends Error {
  constructor(message: string) {
    super(message);
    this.name = 'MangaAiEmptyResponseException';
  }
}

export interface MangaAiHttpFailureLike {
  readonly statusCode: number;
}

interface MangaErrorCodeLike {
  code?: string;
}

function isCancellation(error: Object): boolean {
  const name = (error as Error).name;
  return name === 'CancellationError' || name === 'AbortError';
}

function isTimeout(error: Object): boolean {
  return (error as Error).name === 'TimeoutError';
}

function isNetworkFailure(error: Object): boolean {
  const code = (error as MangaErrorCodeLike).code;
  if (typeof code !== 'string') {
    return false;
  }
  return code.indexOf('NETWORK') >= 0 || code.indexOf('ECONN') >= 0 || code.indexOf('ETIMEDOUT') >= 0 ||
    code.indexOf('EAI_') >= 0;
}

function isSslFailure(error: Object): boolean {
  const code = (error as MangaErrorCodeLike).code;
  if (typeof code !== 'string') {
    return false;
  }
  return code.indexOf('SSL') >= 0 || code.indexOf('CERT') >= 0;
}

function statusCodeOf(error: Object): number {
  const status = (error as MangaAiHttpFailureLike).statusCode;
  return typeof status === 'number' ? status : -1;
}

function sleep(millis: number): Promise<void> {
  return new Promise<void>((resolve: () => void) => {
    setTimeout(resolve, millis);
  });
}

export class MangaAiRetryBudget {
  private readonly maximum: number;
  private used: number = 0;

  constructor(maximum: number) {
    if (!(maximum >= 0 && maximum <= 10)) {
      throw new Error('Invalid retry budget');
    }
    this.maximum = maximum;
  }

  async retry(error: Object, invalidResponse: boolean = false): Promise<void> {
    // 上游 currentCoroutineContext().ensureActive()：取消优先于重试判定
    const timeout = isTimeout(error);
    if (isCancellation(error) && !timeout) {
      throw error as Error;
    }
    const status = statusCodeOf(error);
    const transient = error instanceof MangaAiEmptyResponseException ||
      (isNetworkFailure(error) && !isSslFailure(error)) ||
      (status === 408 || status === 429 || (status >= 500 && status <= 599));
    if (this.used >= this.maximum || (!invalidResponse && !transient && !timeout)) {
      throw error as Error;
    }
    this.used++;
    // 上游 delay(minOf(8000L, 500L shl (used-1).coerceAtMost(4)))：500/1000/2000/4000/8000ms 封顶
    const shift = Math.min(this.used - 1, 4);
    await sleep(Math.min(8000, 500 * Math.pow(2, shift)));
  }
}
