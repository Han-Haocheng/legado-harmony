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
 * L3 interface only: records the ArkTS callbacks object for `name` and keeps it alive.
 * The JS->NAPI trampoline is not wired yet, so JS cannot call it in this batch.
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
