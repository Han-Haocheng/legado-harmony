/*
 * BusSpec.ets —— 桥接总线类型与信封规格（issue #511 B0，唯一真源之一）。
 *
 * 信封 = StandardMessageCodec 的 Map，三态 kind = call / ok / err：
 *   Dart -> ArkTS（MethodChannel 'legado/bus' 的 method='call'，argument 即信封 / channel 回包）
 *     { kind: 'call', id: <int>, method: <string>, params: <Map|null> }
 *   ArkTS -> Dart（同一个 call 的回包，或是 EventChannel 的 payload）
 *     { kind: 'ok',  id: <int>, payload: <Object|null> }
 *     { kind: 'err', id: <int>, arktsCode: <string>, message: <string>, details: <Object|null> }
 *
 * 业务错误一律走 err 信封（回包仍是 success），不抛 PlatformException；arktsCode 原样带
 * ArkTS BusinessError.code（取不到时用 'ARKTS_ERROR'）。
 */

import { BusinessError } from '@kit.BasicServicesKit';

export type BusMap = Map<string, Object | null>;

/** 业务错误回调：arktsCode 原样带 ArkTS BusinessError.code */
export type BusErrorFn = (arktsCode: string, message: string, details: Object | null) => void;

/** 成功回调 */
export type BusOkFn = (payload: Object | null) => void;

export interface BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void;
}

/**
 * 注册表条目。name / params / returns 用**固定单行对象字面量**写法（字段顺序 name -> params -> returns）——
 * 这是 scripts/gen-flutter-bus.mjs 的唯一解析面，生成器只认这种写法。
 */
export interface BusMethodSpec {
  /** 方法名（注册表键；Dart 侧生成同名 typed 方法） */
  name: string;
  /** 入参声明（人类可读 schema 串，如 'bookUrl:string, index:int'） */
  params: string;
  /** 出参声明（如 'Book[]'） */
  returns: string;
  /** ArkTS 处理器（薄适配：只做类型/命名转换与调用组装，禁止在 handler 里写业务逻辑） */
  handler: BusHandler;
}

export const BUS_KIND_CALL: string = 'call';
export const BUS_KIND_OK: string = 'ok';
export const BUS_KIND_ERR: string = 'err';
export const BUS_BAD_ENVELOPE_CODE: string = 'BUS_BAD_ENVELOPE';
export const BUS_UNKNOWN_METHOD_CODE: string = 'BUS_UNKNOWN_METHOD';
export const BUS_FALLBACK_ARKTS_CODE: string = 'ARKTS_ERROR';

/** StandardMessageCodec 解码出来的 Dart Map = ArkTS Map；判不出来返回 null（不静默当空表）。 */
export function asBusMap(value: Object | undefined | null): BusMap | null {
  if (value === undefined || value === null) {
    return null;
  }
  if (value instanceof Map) {
    return value as BusMap;
  }
  return null;
}

export function paramString(params: BusMap, key: string): string | null {
  const value: Object | null | undefined = params.get(key);
  if (value === undefined || value === null) {
    return null;
  }
  return String(value);
}

export function paramBool(params: BusMap, key: string): boolean | null {
  const value: Object | null | undefined = params.get(key);
  if (value === undefined || value === null) {
    return null;
  }
  if (typeof value === 'boolean') {
    return value as boolean;
  }
  if (typeof value === 'string') {
    const text: string = value as string;
    if (text === 'true') {
      return true;
    }
    if (text === 'false') {
      return false;
    }
  }
  return null;
}

export function paramInt(params: BusMap, key: string): number | null {
  const value: Object | null | undefined = params.get(key);
  if (value === undefined || value === null) {
    return null;
  }
  if (typeof value === 'number') {
    return value as number;
  }
  if (typeof value === 'boolean') {
    return (value as boolean) ? 1 : 0;
  }
  if (typeof value === 'string') {
    const parsed: number = Number(value as string);
    return parsed !== parsed ? null : parsed;
  }
  return null;
}

export function paramStringArray(params: BusMap, key: string): string[] {
  const out: string[] = [];
  const value: Object | null | undefined = params.get(key);
  if (value === undefined || value === null) {
    return out;
  }
  if (value instanceof Array) {
    const arr: Object[] = value as Object[];
    for (let i = 0; i < arr.length; i++) {
      out.push(String(arr[i]));
    }
    return out;
  }
  out.push(String(value));
  return out;
}

/**
 * BusMap / Array 的递归纯数据化：StandardMessageCodec 到达的是 Map，实体的 fromJson 需要普通对象。
 * 只做容器转换（Map -> Record、Array 递归），标量原样返回（fail-closed 的类型检查留给各自解析器）。
 */
export function asPlainValue(value: Object | null | undefined): Object | null {
  if (value === undefined || value === null) {
    return null;
  }
  if (value instanceof Map) {
    const map: BusMap = value as BusMap;
    const out: Record<string, Object | null> = {};
    map.forEach((item: Object | null, key: string): void => {
      out[key] = asPlainValue(item);
    });
    return out;
  }
  if (value instanceof Array) {
    const array: Object[] = value as Object[];
    const out: Array<Object | null> = [];
    for (let i = 0; i < array.length; i++) {
      out.push(asPlainValue(array[i]));
    }
    return out;
  }
  return value;
}

/** patch/object 参数 -> 普通 JSON 对象（嵌套 Map/数组一并纯数据化）；非 Map 返回 null（fail-closed） */
export function asPlainJsonObject(value: Object | null | undefined): Record<string, Object> | null {
  if (!(value instanceof Map)) {
    return null;
  }
  const plain: Object | null = asPlainValue(value);
  if (plain === null) {
    return null;
  }
  return JSON.parse(JSON.stringify(plain)) as Record<string, Object>;
}

export function errorMessageOf(error: Object): string {
  if (error instanceof Error) {
    return (error as Error).message;
  }
  return String(error);
}

/** arktsCode 原样带 BusinessError.code；取不到 code 才回退 'ARKTS_ERROR' */
export function arktsCodeOf(error: Object): string {
  const be: BusinessError = error as BusinessError;
  if (be !== null && be !== undefined && be.code !== undefined && be.code !== null) {
    return String(be.code);
  }
  return BUS_FALLBACK_ARKTS_CODE;
}

export function buildOkEnvelope(id: number, payload: Object | null): BusMap {
  const envelope: BusMap = new Map<string, Object>();
  envelope.set('kind', BUS_KIND_OK);
  envelope.set('id', id);
  envelope.set('payload', payload);
  return envelope;
}

export function buildErrEnvelope(id: number, arktsCode: string, message: string,
  details: Object | null): BusMap {
  const envelope: BusMap = new Map<string, Object>();
  envelope.set('kind', BUS_KIND_ERR);
  envelope.set('id', id);
  envelope.set('arktsCode', arktsCode);
  envelope.set('message', message);
  envelope.set('details', details);
  return envelope;
}

export function buildCallEnvelope(id: number, method: string, params: BusMap): BusMap {
  const envelope: BusMap = new Map<string, Object>();
  envelope.set('kind', BUS_KIND_CALL);
  envelope.set('id', id);
  envelope.set('method', method);
  envelope.set('params', params);
  return envelope;
}
