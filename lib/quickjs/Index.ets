/**
 * J1 HAR facade over libquickjsbridge.so.
 *
 * The facade stays deliberately thin: everything here is a synchronous NAPI call on
 * the calling thread, so this module must only be used from the thread that owns the
 * runtime handle (see service/jsengine/JsEngineWorker.ets — the worker owns it and the
 * UI thread never touches a handle directly).
 *
 * The interfaces are re-declared here instead of imported from the .d.ts: ArkTS
 * resolves the native module's types through the `types` field of
 * src/main/cpp/types/libquickjsbridge/oh-package.json5, but re-exporting them through
 * a HAR boundary is not supported.
 */
import jsbridge from 'libquickjsbridge.so';

export interface JsEvalResult {
  ok: boolean;
  handle: number;
  value: string;
  valueKind: string;
  valueJson: string;
  interrupted: boolean;
  elapsedMs: number;
  overrunMs: number;
  interruptCount: number;
  errorName: string;
  errorMessage: string;
  errorStack: string;
  logsJson: string;
  memoryUsedBytes: number;
}

export interface JsRuntimeStats {
  error?: string;
  handle: number;
  memoryLimitBytes: number;
  maxStackBytes: number;
  mallocSizeBytes: number;
  memoryUsedBytes: number;
  mallocCount: number;
  objCount: number;
  strCount: number;
  shapeCount: number;
  hostObjectCount: number;
}

export interface JsBuildInfo {
  quickjsVersion: string;
  buildDate: string;
  pointerSize: number;
}

/** L3 hook: the ArkTS object JS will be able to reach once the trampoline lands. */
export interface JsHostCallbacks {
  invoke(method: string, argsJson: string): string;
}

export function buildInfo(): JsBuildInfo {
  return jsbridge.buildInfo() as JsBuildInfo;
}

/** OS thread id of the calling thread (used to prove JS runs off the UI thread). */
export function currentTid(): number {
  return jsbridge.currentTid();
}

/** Creates a long-lived runtime; returns a handle > 0, or 0 on failure. */
export function createRuntime(memoryLimitMb: number, maxStackKb: number, prelude: string): number {
  return jsbridge.createRuntime(memoryLimitMb, maxStackKb, prelude);
}

export function destroyRuntime(handle: number): boolean {
  return jsbridge.destroyRuntime(handle);
}

/** Drops and rebuilds the JSContext of a live runtime (post-interrupt recovery). */
export function resetRuntime(handle: number): boolean {
  return jsbridge.resetRuntime(handle);
}

/**
 * Synchronously evaluates `source` on `handle`.
 * bindingsJson is a JSON object whose properties become JS globals for the duration
 * of the call (restored afterwards).
 */
export function evalInRuntime(handle: number, source: string, bindingsJson: string,
  timeoutMs: number, filename: string): JsEvalResult {
  return jsbridge.evalInRuntime(handle, source, bindingsJson, timeoutMs, filename) as JsEvalResult;
}

/** One-shot convenience: fresh runtime per call, returns the result object. */
export function evaluate(source: string, timeoutMs: number): JsEvalResult {
  return jsbridge.evaluate(source, timeoutMs) as JsEvalResult;
}

/**
 * L3：把 ArkTS 的 invoke(method, argsJson) 绑成 JS 的 `__hostCall`，JS 侧 prelude
 * （见 entry/src/main/ets/service/jsengine/JsPurePrelude.ets）把它包成 globalThis.java。
 *
 * 线程：env 只能在本线程用。必须和 createRuntime 同一个线程调用；跨线程绑定会返回
 * false（真机实测：跨线程 napi_call_function 直接 abort 进程）。
 *
 * 单次 payload 上限 8MB（参数/结果各自），超限抛 HostBridgeError，不静默截断。
 */
export function setHostObject(handle: number, name: string, callbacks: JsHostCallbacks): boolean {
  return jsbridge.setHostObject(handle, name, callbacks);
}

export function hostObjectNames(handle: number): string[] {
  return jsbridge.hostObjectNames(handle) as string[];
}

export function runtimeStats(handle: number): JsRuntimeStats {
  return jsbridge.runtimeStats(handle) as JsRuntimeStats;
}

/* ------------------------------------------------------------------ L3 probe */

/**
 * Feature flag for the L3 host-callback probe (B).
 * false = the probe wrappers throw and nothing reaches the native code, so the
 * shipped app behaves exactly as before. The native half is additionally
 * compiled out with -DBRIDGE_HOST_PROBE=0 in native/build-native.sh.
 */
export const HOST_PROBE_ENABLED: boolean = true;

export interface HostProbeResult {
  handle: number;
  ok: boolean;
  tid: number;
  initTid: number;
  lastInitTid: number;
  initEnvMatch: boolean;
  envIsLastInit: boolean;
  cbCount: number;
  getrefStatus: number;
  argStatus: number;
  callStatus: number;
  cbArg: string;
  cbArgLen: number;
  cbResult: string;
  cbResultLen: number;
  probeError: string;
  value: string;
  valueKind: string;
  interrupted: boolean;
  elapsedMs: number;
  interruptCount: number;
  errorName: string;
  errorMessage: string;
  errorStack: string;
}

export interface HostProbeInfo {
  tid: number;
  initTid: number;
  lastInitTid: number;
  initEnvMatch: boolean;
  envIsLastInit: boolean;
  hasModuleEnv: boolean;
}

export interface HostProbeCrossResult {
  currentTid: number;
  capturedTid: number;
  envIsCurrent: boolean;
  armed: boolean;
  ok: boolean;
  cbCount: number;
  getrefStatus: number;
  cbResult: string;
  probeError: string;
  value: string;
  errorName: string;
  errorMessage: string;
}

/**
 * Arms `fn` (an ArkTS function) as the JS-visible __arktsCall(x) and evaluates
 * `source` on `handle`. Any __arktsCall(...) inside the script re-enters ArkTS
 * on the same thread through napi_call_function.
 */
export function hostProbeEval(handle: number, fn: (x: string) => string, source: string,
  timeoutMs: number): HostProbeResult {
  if (!HOST_PROBE_ENABLED) {
    throw new Error('host probe disabled');
  }
  return jsbridge.hostProbeEval(handle, fn, source, timeoutMs) as HostProbeResult;
}

export function hostProbeInfo(): HostProbeInfo {
  return jsbridge.hostProbeInfo() as HostProbeInfo;
}

/** Saves (env, fn) of the calling thread for the deliberate cross-thread misuse test. */
export function hostProbeCaptureEnv(fn: (x: string) => string): boolean {
  return jsbridge.hostProbeCaptureEnv(fn);
}

/** Calls the captured ArkTS function with its own env from the current thread. */
export function hostProbeCrossEnv(handle: number, source: string): HostProbeCrossResult {
  return jsbridge.hostProbeCrossEnv(handle, source) as HostProbeCrossResult;
}

