/**
 * 上游：app/src/main/java/io/legado/app/help/coroutine/ActivelyCancelException.kt（12 行）
 *
 * 主动取消异常：fillInStackTrace 清空栈。
 *
 * 平台边界（平台替身，档 4）：上游基类是 kotlin.coroutines.cancellation.CancellationException
 * （JVM 上即 java.util.concurrent.CancellationException）；ArkTS 无该类型，基类改 Error，
 * 并以空 stack 复现「不收集栈」。本仓目前没有共享的 CancellationException 基类可继承
 * （data/repository/SearchContentRepository.ets 的同名类是文件内声明，未共享）。
 */
export class ActivelyCancelException extends Error {
  constructor() {
    super();
    this.name = 'ActivelyCancelException';
    this.stack = '';
  }

  /** 上游：override fun fillInStackTrace(): Throwable { stackTrace = emptyArray(); return this } */
  fillInStackTrace(): Error {
    this.stack = '';
    return this;
  }
}
