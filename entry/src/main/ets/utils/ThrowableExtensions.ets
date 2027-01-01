/**
 * 上游 utils/ThrowableExtensions.kt（18 行）1:1 落地：
 *
 *   val Throwable.stackTraceStr: String
 *       get() {
 *           val stackTrace = stackTraceToString()
 *           val lMsg = this.localizedMessage ?: "noErrorMsg"
 *           return when { stackTrace.isNotEmpty() -> stackTrace; else -> lMsg }
 *       }
 *
 *   fun Throwable.asIOException(): IOException {
 *       val newException = IOException(this.message)
 *       newException.initCause(this)
 *       return newException
 *   }
 *
 * 平台边界：
 *  - stackTraceToString() → Error.stack（V8/ArkTS 引擎的栈文本；空或缺失时回落 message）；
 *  - localizedMessage → Error.message；JVM 的 null message 在 JS 里表现为空串，
 *    因此空串与 null 统一回落字面量 "noErrorMsg"（照抄上游文案）。
 *  - IOException 复用 help/http/IOException.ets 的 canonical 类，cause 以
 *    (this as { cause?: Object }).cause = error 写入（与仓内异常类同写法）。
 * 本文件是 stackTraceStr / asIOException 的唯一 canonical 出口（旧 utils/StackTraceStr.ets 已删除）。
 */
import { IOException } from '../help/http/IOException';

export function stackTraceStr(error: Error): string {
  const stack: string | undefined = error.stack;
  if (stack !== undefined && stack.length > 0) {
    return stack;
  }
  const message: string = error.message;
  return message.length > 0 ? message : 'noErrorMsg';
}

/** 本地上游调用点对非 Error Throwable 的归一入口（保留导出；非 Error 值直接 String()）。 */
export function stackTraceStrOf(value: Object): string {
  if (value instanceof Error) {
    return stackTraceStr(value as Error);
  }
  return String(value);
}

interface IOExceptionWithCause {
  cause?: Object;
}

export function asIOException(error: Error): IOException {
  const newException: IOException = new IOException(error.message);
  (newException as IOExceptionWithCause).cause = error;
  return newException;
}
