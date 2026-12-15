/**
 * J2：常驻 QuickJS runtime 的 Worker 主体。
 *
 * 生命周期：Worker 线程内第一次收到请求时 createRuntime，之后所有求值复用同一个
 * JSRuntime/JSContext（J0 实测新建 runtime 约 0.2ms，但常驻能保住规则间的全局变量，
 * 与上游 Rhino 的 topScope 行为一致，也省掉每次的 GC 抖动）。
 *
 * 同步回包：结果 JSON 写进 SharedArrayBuffer，写长度 → 置状态位 → Atomics.notify。
 * 主线程在 Atomics.wait 上醒来后直接读，不需要异步回调。
 *
 * 平台约束：ArkTS 只把 `entry/src/main/ets/workers/**` 下的文件编译成 worker 模块
 * （modules.abc 里才有 entry/ets/... 记录）。所以真正的 worker 入口是
 * entry/src/main/ets/workers/JsEngineWorker.ets，它只做一件事：调用本文件的
 * startJsEngineWorker()。把逻辑留在 service/jsengine 里是为了让引擎的全部代码在同一目录。
 */
import { worker, MessageEvents, ThreadWorkerGlobalScope } from '@kit.ArkTS';
import { util } from '@kit.ArkTS';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { createRuntime, resetRuntime, evalInRuntime, setHostObject, hostObjectNames,
  runtimeStats, currentTid, JsEvalResult, JsRuntimeStats } from '@legado/jsengine';
import { JsWorkerRequest, JsWorkerReply, JsRuntimeOptions, JsWorkerRequestKind,
  JS_SAB_STATE_INDEX, JS_SAB_LENGTH_INDEX, JS_SAB_PAYLOAD_OFFSET } from './JsEngineProtocol';
import { JsHostBridge } from './JsHostBridge';
import { JsNetBridge } from './JsNetBridge';
import { installSyncHttpClient } from './JsSyncHttpClient';
import { JS_PURE_PRELUDE } from './JsPurePrelude';

const DOMAIN: number = 0x4a33;
const TAG: string = 'JsEngineWorker';

/**
 * Worker 侧的宿主分发器（L3）。必须在**本线程**实例化：JS 引擎的 NAPI env 是线程
 * 绑定的，跨线程调用捕获的 env 会直接 abort 进程（真机实测）。
 */
const hostBridge: JsHostBridge = new JsHostBridge();

/**
 * currentTid 探针结果（P0-b 补充）：tid = 0 表示 native facade 不可用，error 为可透传原因。
 */
class JsTidProbe {
  tid: number = 0;
  error: string = '';
}

export function startJsEngineWorker(): void {
  const port: ThreadWorkerGlobalScope = worker.workerPort;
  const encoder: util.TextEncoder = new util.TextEncoder();
  let handle: number = 0;
  let options: JsRuntimeOptions = new JsRuntimeOptions();
  let i32: Int32Array | null = null;
  let bytes: Uint8Array | null = null;

  /**
   * currentTid 探针（P0-b 补充）。native facade 缺失时（dlopen 失败 → 默认导出 jsbridge 为
   * undefined），对 @legado/jsengine 的任何裸调都会抛 TypeError；裸调 currentTid() 会穿透
   * port.onmessage 直接打死 Worker 进程（@js 书源在模拟器打开即崩，jscrash 栈见 issue #452），
   * 宿主拿不到 JsEngineUnavailableError 降级机会。此探针是 currentTid 的唯一入口：失败只回落
   * tid 缺省值 0，并把原因交调用点透传，不静默吞。
   */
  const probeCurrentTid = (): JsTidProbe => {
    const probe: JsTidProbe = new JsTidProbe();
    try {
      probe.tid = currentTid();
    } catch (ex) {
      probe.error = 'currentTid threw: ' + String(ex);
    }
    return probe;
  };

  /** 填回包公共字段（seq / handle / tid）并返回 currentTid 探针。 */
  const fillHeader = (out: JsWorkerReply, seq: number): JsTidProbe => {
    const probe: JsTidProbe = probeCurrentTid();
    out.seq = seq;
    out.handle = handle;
    out.tid = probe.tid;
    return probe;
  };

  /** facade 不可用时把原因透传给宿主，并把这条回复判为不可用（宿主据此 dropWorker / 降级）。 */
  const failOnTidError = (out: JsWorkerReply, probe: JsTidProbe): void => {
    if (probe.error.length > 0) {
      if (out.errorMessage.length === 0) {
        out.errorMessage = probe.error;
      } else {
        out.errorMessage = out.errorMessage + ' | ' + probe.error;
      }
      out.ok = false;
      out.errorName = 'JsEngineUnavailableError';
    }
  };

  const buildReply = (seq: number, r: JsEvalResult | null, err: string): JsWorkerReply => {
    const out = new JsWorkerReply();
    const tidProbe: JsTidProbe = fillHeader(out, seq);
    if (r !== null) {
      out.ok = r.ok;
      out.value = r.value;
      out.valueKind = r.valueKind;
      out.valueJson = r.valueJson;
      out.interrupted = r.interrupted;
      out.elapsedMs = r.elapsedMs;
      out.overrunMs = r.overrunMs;
      out.interruptCount = r.interruptCount;
      out.errorName = r.errorName;
      out.errorMessage = r.errorMessage;
      out.errorStack = r.errorStack;
      out.logsJson = r.logsJson;
      out.memoryUsedBytes = r.memoryUsedBytes;
    } else {
      out.ok = false;
      out.errorName = 'JsEngineUnavailableError';
      out.errorMessage = err;
      out.errorStack = '';
    }
    failOnTidError(out, tidProbe);
    return out;
  };

  const send = (out: JsWorkerReply): void => {
    const view = i32;
    const buf = bytes;
    if (view === null || buf === null) {
      return;
    }
    const text: string = JSON.stringify(out);
    const encoded: Uint8Array = encoder.encodeInto(text);
    const room: number = buf.length - JS_SAB_PAYLOAD_OFFSET;
    const len: number = encoded.length <= room ? encoded.length : room;
    for (let i = 0; i < len; i++) {
      buf[JS_SAB_PAYLOAD_OFFSET + i] = encoded[i];
    }
    Atomics.store(view, JS_SAB_LENGTH_INDEX, len);
    Atomics.store(view, JS_SAB_STATE_INDEX, 1);
    Atomics.notify(view, JS_SAB_STATE_INDEX);
  };

  const ensureRuntime = (): string => {
    if (handle > 0) {
      return '';
    }
    // 纯计算 prelude 必须每次随 runtime 一起装：resetRuntime 会重建 JSContext，
    // prelude 由 createRuntime/resetRuntime 重新执行（见 bridge.c engine_bootstrap）。
    const h: number = createRuntime(options.memoryLimitMb, options.maxStackKb,
      options.prelude + '\n' + JS_PURE_PRELUDE);
    if (h <= 0) {
      return 'createRuntime failed';
    }
    handle = h;
    // 立刻绑定宿主对象：否则规则里第一次 java.xxx 会拿到 'host not bound'。
    if (!setHostObject(handle, 'java', hostBridge)) {
      hilog.warn(DOMAIN, TAG, '%{public}s', 'setHostObject failed; java.* will throw');
    }
    // P1（Goal #183）：同步网络后端接线（本线程内创建 net 子 Worker + Atomics 桥；官方多级 Worker）。
    installSyncHttpClient(new JsNetBridge());
    return '';
  };

  port.onmessage = (e: MessageEvents): void => {
    const req: JsWorkerRequest = e.data as JsWorkerRequest;
    if (req.sab !== null && req.sab !== undefined) {
      i32 = new Int32Array(req.sab);
      bytes = new Uint8Array(req.sab);
    }
    if (req.options !== null && req.options !== undefined) {
      options = req.options;
    }
    if (req.kind === JsWorkerRequestKind.INIT) {
      // P0-b（Goal #183）：init 异常必须被 worker 捕获回宿主（jscrash-2054/2055：createRuntime of
      // undefined 自 :95 ensureRuntime 炸穿 INIT 分支 → 进程死）。回 JsEngineUnavailableError 后
      // 主线程走既有 dropWorker/重建路径。
      let err: string = '';
      try {
        err = ensureRuntime();
      } catch (ex) {
        err = 'createRuntime threw: ' + String(ex);
        hilog.error(DOMAIN, TAG, '%{public}s', err);
      }
      const out = new JsWorkerReply();
      const tidProbe: JsTidProbe = fillHeader(out, req.seq);
      out.ok = err.length === 0;
      if (!out.ok) {
        out.errorName = 'JsEngineUnavailableError';
        out.errorMessage = err;
      }
      failOnTidError(out, tidProbe);
      send(out);
      return;
    }
    if (req.kind === JsWorkerRequestKind.EVAL) {
      let out: JsWorkerReply;
      // P0-b：ensureRuntime 同样在 try 内（lazy init 的 lazy init 异常与 INIT 分支同因同果）。
      let err: string = '';
      try {
        err = ensureRuntime();
      } catch (ex) {
        err = 'createRuntime threw: ' + String(ex);
        hilog.error(DOMAIN, TAG, '%{public}s', err);
      }
      if (err.length > 0) {
        out = buildReply(req.seq, null, err);
      } else {
        try {
          // #276：bindings.sourceCtx → JsHostBridge（prelude source 宿主面的 Worker 侧上下文；
          // 无该键时置 null，保证不残留上一条求值的上下文）。
          JsHostBridge.setSourceContext(JsHostBridge.parseSourceCtx(req.bindingsJson));
          const r: JsEvalResult = evalInRuntime(handle, req.source, req.bindingsJson, req.timeoutMs, req.filename);
          out = buildReply(req.seq, r, '');
        } catch (ex) {
          out = buildReply(req.seq, null, 'worker eval threw: ' + JSON.stringify(ex));
        }
      }
      send(out);
      return;
    }
    if (req.kind === JsWorkerRequestKind.RESET) {
      let ok: boolean = false;
      try {
        ok = handle > 0 ? resetRuntime(handle) : false;
      } catch (ex) {
        ok = false;
      }
      const out = new JsWorkerReply();
      const tidProbe: JsTidProbe = fillHeader(out, req.seq);
      out.ok = ok;
      out.flag = ok;
      failOnTidError(out, tidProbe);
      send(out);
      return;
    }
    if (req.kind === JsWorkerRequestKind.HOST) {
      let ok: boolean = false;
      try {
        const err: string = ensureRuntime();
        if (err.length === 0) {
          ok = setHostObject(handle, req.hostName, hostBridge);
        }
      } catch (ex) {
        ok = false;
      }
      const out = new JsWorkerReply();
      const tidProbe: JsTidProbe = fillHeader(out, req.seq);
      out.ok = ok;
      out.flag = ok;
      failOnTidError(out, tidProbe);
      send(out);
      return;
    }
    if (req.kind === JsWorkerRequestKind.STATS) {
      const out = new JsWorkerReply();
      const tidProbe: JsTidProbe = fillHeader(out, req.seq);
      try {
        const st: JsRuntimeStats = runtimeStats(handle);
        out.ok = true;
        out.valueJson = JSON.stringify(st);
        out.value = JSON.stringify(hostObjectNames(handle));
      } catch (ex) {
        out.ok = false;
        out.errorName = 'JsEngineUnavailableError';
        out.errorMessage = JSON.stringify(ex);
      }
      failOnTidError(out, tidProbe);
      send(out);
      return;
    }
    send(buildReply(req.seq, null, 'unknown request kind: ' + req.kind));
  };

  port.onmessageerror = (): void => {
    hilog.error(DOMAIN, TAG, '%{public}s', 'worker message error');
  };
}
