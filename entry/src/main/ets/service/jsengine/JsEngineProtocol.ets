/**
 * 主线程 ⇄ JS Worker 的协议定义（J2）。
 *
 * 同步语义：主线程把请求 postMessage 给 Worker，然后阻塞在 Atomics.wait 上；
 * Worker 求值完把 JSON 结果写进 SharedArrayBuffer 并 Atomics.notify。
 * 请求/响应本体走 SAB 的字节区（UTF-8 JSON），postMessage 只传小对象，
 * 避免大字符串在两条线程间反复拷贝。
 */

/**
 * Worker 入口（相对 entry/src/main 的 ets 路径）。
 * 注意：真正的 new worker.ThreadWorker(...) 必须写这个字面量本身（见 JsEngineClient），
 * ArkTS 不会从常量里推导 worker 模块。这里只作为文档/自检用。
 */
export const JS_WORKER_PATH: string = 'entry/ets/workers/JsEngineWorker.ets';

/** 共享缓冲大小：要能装下一条规则的结果（书源正文规则最大可能到数百 KB）。 */
export const JS_SAB_BYTES: number = 8 * 1024 * 1024;

/** int32 视图下标：0=状态位（0 未完成 / 1 已完成），1=结果字节长度。 */
export const JS_SAB_STATE_INDEX: number = 0;
export const JS_SAB_LENGTH_INDEX: number = 1;

/** 结果 JSON 在 SAB 里的起始字节偏移（前 64 字节留给头部，按 int32 对齐）。 */
export const JS_SAB_PAYLOAD_OFFSET: number = 64;

/** 单次同步等待在 Atomics.wait 之上的额外预算（worker 调度 + 结果解码）。 */
export const JS_WAIT_MARGIN_MS: number = 1200;

/**
 * 主线程单次阻塞的硬上限。HarmonyOS 的 AppFreeze THREAD_BLOCK_3S 在 3s 触发，
 * 留 400ms 余量。规则 JS 的 interrupt 延迟是 0.02ms 级，正常永远走不到这里。
 */
export const JS_MAX_BLOCK_MS: number = 2600;

/** 规则 JS 默认超时。 */
export const JS_DEFAULT_TIMEOUT_MS: number = 1000;

/**
 * L3 宿主对象的占位实现：任何属性访问都抛 "L3 未实现"。
 *
 * 上游 Rhino 的 bindings 里有 java/cookie/cache/source/book/chapter/... ；
 * L2 只接纯 JS，所以把这些名字注册成"一碰就抛"的 Proxy，
 * 而不是让规则拿到 undefined 后在 `java.get(...)` 上抛无信息的 TypeError。
 */
export const JS_L3_PRELUDE: string =
  '(function(){' +
  '  var stub = function(name){' +
  '    return new Proxy({}, { get: function(t, p){' +
  '      throw new Error("L3 未实现: " + name + "." + String(p));' +
  '    } });' +
  '  };' +
  '  globalThis.java = stub("java");' +
  '  globalThis.Packages = stub("Packages");' +
  '  globalThis.cookie = stub("cookie");' +
  '  globalThis.cache = stub("cache");' +
  '})();';

/** createRuntime 的参数。 */
export class JsRuntimeOptions {
  memoryLimitMb: number = 64;
  maxStackKb: number = 512;
  prelude: string = JS_L3_PRELUDE;
}

/** 请求种类。 */
export class JsWorkerRequestKind {
  static readonly INIT: string = 'init';
  static readonly EVAL: string = 'eval';
  static readonly RESET: string = 'reset';
  static readonly HOST: string = 'host';
  static readonly STATS: string = 'stats';
}

/** 主线程 → Worker。 */
export class JsWorkerRequest {
  kind: string = JsWorkerRequestKind.EVAL;
  sab: SharedArrayBuffer | null = null;
  seq: number = 0;
  source: string = '';
  bindingsJson: string = '';
  timeoutMs: number = JS_DEFAULT_TIMEOUT_MS;
  filename: string = '<rule>';
  hostName: string = '';
  options: JsRuntimeOptions | null = null;
}

/** Worker → 主线程（写进 SAB 的 JSON）。 */
export class JsWorkerReply {
  seq: number = 0;
  ok: boolean = false;
  handle: number = 0;
  value: string = '';
  valueKind: string = '';
  valueJson: string = '';
  interrupted: boolean = false;
  elapsedMs: number = 0;
  overrunMs: number = -1;
  interruptCount: number = 0;
  errorName: string = '';
  errorMessage: string = '';
  errorStack: string = '';
  logsJson: string = '';
  memoryUsedBytes: number = -1;
  /** kind=host 时回 true/false；kind=stats 时把 stats JSON 放在 valueJson。 */
  flag: boolean = false;
  /** Worker 线程的 OS tid（自检用：应不等于主线程 tid）。 */
  tid: number = 0;
}
