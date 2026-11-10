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
