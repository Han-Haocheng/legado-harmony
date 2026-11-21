/**
 * Type surface of libquickjsbridge.so (J1).
 * Keep in sync with native/bridge.c and with the re-declared interfaces in Index.ets.
 */

/** Result of one evaluation. All strings are UTF-8. */
export interface JsEvalResult {
  /** false when the script threw or the runtime was unusable. */
  ok: boolean;
  /** Runtime handle the evaluation ran on (0 for the one-shot evaluate()). */
  handle: number;
  /** JS String(result): Array.prototype.toString for arrays, "[object Object]" for objects. */
  value: string;
  /** undefined|null|string|number|boolean|array|object|function|unknown */
  valueKind: string;
  /** JSON.stringify(result); empty when the value is not JSON serialisable. */
  valueJson: string;
  /** true when JS_SetInterruptHandler aborted the script at the deadline. */
  interrupted: boolean;
  elapsedMs: number;
  /** Interrupt trip time minus deadline; -1 when the deadline was not hit. */
  overrunMs: number;
  interruptCount: number;
  errorName: string;
  errorMessage: string;
  errorStack: string;
  /** JSON array of console.* lines captured during this evaluation. */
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

export interface JsHostCallbacks {
  invoke(method: string, argsJson: string): string;
}

export const buildInfo: () => JsBuildInfo;
/** OS thread id of the calling thread. */
export const currentTid: () => number;
export const createRuntime: (memoryLimitMb: number, maxStackKb: number, prelude: string) => number;
export const destroyRuntime: (handle: number) => boolean;
export const resetRuntime: (handle: number) => boolean;
export const evalInRuntime: (
  handle: number, source: string, bindingsJson: string, timeoutMs: number, filename: string
) => JsEvalResult;
export const evaluate: (source: string, timeoutMs: number) => JsEvalResult;
export const setHostObject: (handle: number, name: string, callbacks: JsHostCallbacks) => boolean;
export const hostObjectNames: (handle: number) => string[];
export const runtimeStats: (handle: number) => JsRuntimeStats;
/**
 * L3 host-callback probe (B). Compiled out when BRIDGE_HOST_PROBE=0.
 * Arms `fn` as an ArkTS callback reachable from JS as __arktsCall(x); every
 * invocation re-enters ArkTS through napi_call_function on the calling thread.
 */
export interface HostProbeResult {
  handle: number;
  ok: boolean;
  /** OS thread id that ran the eval and therefore the ArkTS callback. */
  tid: number;
  /** Thread id that ran napi module Init for this ArkTS runtime. */
  initTid: number;
  lastInitTid: number;
  /** env captured by the NAPI call equals the env from Init on this thread. */
  initEnvMatch: boolean;
  /** env equals the most recent module Init in the process (any thread). */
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

export const hostProbeEval: (
  handle: number, fn: (x: string) => string, source: string, timeoutMs: number
) => HostProbeResult;
export const hostProbeInfo: () => HostProbeInfo;
export const hostProbeCaptureEnv: (fn: (x: string) => string) => boolean;
export const hostProbeCrossEnv: (handle: number, source: string) => HostProbeCrossResult;

