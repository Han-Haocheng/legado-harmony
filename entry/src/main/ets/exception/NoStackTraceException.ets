/**
 * 不记录错误堆栈的报错基类（逻辑层 1:1）。上游：
 * app/src/main/java/io/legado/app/exception/NoStackTraceException.kt（16 行），
 * pin 2e2c63c3a7d2786719919fd0b11a197af9cf29bd。
 *
 * 上游：open class NoStackTraceException(msg: String) : Exception(msg)，重写 fillInStackTrace()
 * 把 stackTrace 置为 emptyArray 并返回 this。
 *
 * 平台边界（平台替身，档 4）：ArkTS 无 Throwable.fillInStackTrace 覆写点，基类改 Error；
 * 以空 stack 复现「不收集栈」（先例 help/coroutine/ActivelyCancelException.ets），并保留同名
 * fillInStackTrace() 返回 this（返回类型 Error，对应 Kotlin Throwable）。可证范围：构造后与调用
 * fillInStackTrace() 后 stack === ''（对应上游 stackTrace.size === 0）；失效范围：JS 引擎在 Error
 * 构造时先采集再清空，不承诺原生栈帧对象与 JVM stackTrace 数组逐项等价。
 *
 * 同 PR 收口：service/localBook/import/Models.ets 内联副本删除，全仓改引本文件。
 */
export class NoStackTraceException extends Error {
  constructor(msg: string) {
    super(msg);
    this.name = 'NoStackTraceException';
    this.stack = '';
  }

  /** 上游：override fun fillInStackTrace(): Throwable { stackTrace = emptyStackTrace; return this } */
  fillInStackTrace(): Error {
    this.stack = '';
    return this;
  }
}
