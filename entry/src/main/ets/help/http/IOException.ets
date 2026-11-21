/**
 * java.io.IOException 的等价物：上游全网络层用 IOException 做失败信号（OkHttpExceptionInterceptor、
 * Call.await 的 resumeWithException、CookieManager 的 runCatching）。ArkTS 没有 IOException，
 * 用这个类做类型判别点（instanceof），保证「网络错误」与「业务错误」分得开。
 */
export class IOException extends Error {
  constructor(message: string) {
    super(message);
    this.name = 'IOException';
  }

  static of(cause: Object): IOException {
    let text: string = '';
    try {
      text = JSON.stringify(cause);
    } catch (e) {
      text = String(cause);
    }
    const error = new IOException(text);
    return error;
  }
}

/** Java 的 InterruptedIOException / SocketTimeoutException 等价物（callTimeout 用） */
export class SocketTimeoutException extends IOException {
  constructor(message: string) {
    super(message);
    this.name = 'SocketTimeoutException';
  }
}
