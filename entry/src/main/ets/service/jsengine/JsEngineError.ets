/**
 * JS 引擎错误类型。
 *
 * 上游（Rhino）把 ScriptException 直接抛出 AnalyzeRule 的调用方，书源侧按异常判定规则失败。
 * 这里保持同样的契约：所有错误都是 Error 子类，调用方可以 `instanceof` 区分可恢复/不可恢复。
 */

/** 规则 JS 执行抛异常（语法错误、运行时错误、超时之外的 InternalError 等）。 */
export class JsEvalError extends Error {
  /** JS 侧 error.name（TypeError / ReferenceError / SyntaxError / ...）。 */
  readonly jsName: string;
  /** JS 侧 error.stack（QuickJS 会带上 at f (file:line:col) 帧）。 */
  readonly jsStack: string;

  constructor(jsName: string, jsMessage: string, jsStack: string) {
    super(jsMessage.length > 0 ? jsMessage : jsName);
    this.name = 'JsEvalError';
    this.jsName = jsName;
    this.jsStack = jsStack;
  }
}

/** 规则 JS 超过 timeoutMs，被 JS_SetInterruptHandler 打断。 */
export class JsTimeoutError extends Error {
  readonly timeoutMs: number;
  readonly overrunMs: number;

  constructor(timeoutMs: number, overrunMs: number) {
    super('rule js exceeded ' + timeoutMs + ' ms and was interrupted');
    this.name = 'JsTimeoutError';
    this.timeoutMs = timeoutMs;
    this.overrunMs = overrunMs;
  }
}

/**
 * 规则用到了宿主对象（java.* / Packages.* / cookie / cache），属于 L3 范围，本批不实现。
 * 消息固定以 "L3 未实现" 开头，便于上层统计"这条规则需要 L3"。
 */
export class JsL3UnsupportedError extends Error {
  /** 被访问的宿主 API，例如 "java.put" / "Packages.cn"。 */
  readonly api: string;

  constructor(message: string) {
    super(message);
    this.name = 'JsL3UnsupportedError';
    this.api = message;
  }
}

/** 引擎/Worker 本身不可用（worker 起不来、同步等待超时、handle 失效）。 */
export class JsEngineUnavailableError extends Error {
  constructor(message: string) {
    super(message);
    this.name = 'JsEngineUnavailableError';
  }
}
