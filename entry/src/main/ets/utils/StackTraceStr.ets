/**
 * 上游 utils/ThrowableExtensions.kt L5 `val Throwable.stackTraceStr: String`：
 *
 *   val stackTrace = stackTraceToString()
 *   val lMsg = this.localizedMessage ?: "noErrorMsg"
 *   if (stackTrace.isNotEmpty()) stackTrace else lMsg
 *
 * 平台差异（C 类）：
 *  - Kotlin 的 stackTraceToString() 是「类名: message + 每个栈帧」；ArkTS/JS 的 Error.stack 已是同等形态的字符串，
 *    直接取用（V8/ArkTS 引擎保证有 stack 时为「Name: message\n  at ...」形态）；
 *  - localizedMessage → message；两者都缺时回落上游字面量 "noErrorMsg"（照抄，不换文案）。
 */
export function stackTraceStr(error: Error): string {
  const stack: string | undefined = error.stack;
  if (stack !== undefined && stack.length > 0) {
    return stack;
  }
  const message: string = error.message;
  return message.length > 0 ? message : 'noErrorMsg';
}

/** 上游 `it.stackTraceStr` 也用于非 Error 的 Throwable；本端把未知值归一成 Error 再取 */
export function stackTraceStrOf(value: Object): string {
  if (value instanceof Error) {
    return stackTraceStr(value as Error);
  }
  return String(value);
}
