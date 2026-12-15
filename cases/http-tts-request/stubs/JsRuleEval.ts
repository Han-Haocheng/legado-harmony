// 重放替身（不是产品代码）：只把 evalRaw 换成 node:vm 同步求值，语义与 Worker 里
// 「createRuntime(prelude + JS_PURE_PRELUDE) 后 eval(prelude + '(' + script + ')')」同形；
// 求值失败返回 ok=false（产品侧据此走「JS 求值失败」分支）。
// 出处：service/jsengine/JsEngineClient.evalSync + JsEngineWorkerMain.ensureRuntime。
import vm from 'node:vm';

export class JsRuleEval {
  static evalRaw(source: string, _bindingsJson: string, _timeoutMs: number): any {
    const sandbox: Record<string, unknown> = {
      console: { log: () => undefined },
      JSON,
      String,
      Number,
      Boolean,
      Date,
      isFinite,
      Array,
      Object,
      RegExp,
      Math,
    };
    const ctx = vm.createContext(sandbox);
    try {
      const v: unknown = vm.runInContext(source, ctx, { timeout: 1000 });
      if (v === null) {
        return { ok: true, value: '', valueKind: 'null', errorName: '', errorMessage: '' };
      }
      if (v === undefined) {
        return { ok: true, value: '', valueKind: 'undefined', errorName: '', errorMessage: '' };
      }
      return { ok: true, value: String(v), valueKind: typeof v, errorName: '', errorMessage: '' };
    } catch (e) {
      const err = e as Error;
      return { ok: false, value: '', valueKind: '', errorName: err.name, errorMessage: err.message };
    }
  }
}
