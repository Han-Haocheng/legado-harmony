/**
 * SSE / JSON 工具：上游 `data/repository/ai/AiSseUtils.kt`（121 行）的等价切片。
 *
 * 上游内部行为（readSseData + pumpSse）已由 help/http/SseClient.ets 承担（平台流式 API），
 * 本文件只保留纯函数部分：
 *  - 流式增量 JSON 的容错取字段（上游 toJsonObject/getString/extractApiErrorMessage）；
 *  - 能力位判定（hasReasoningCapability）；
 *  - ArkTS 侧补充的 JsonWriter：ArkTS 禁 untyped object literal，请求体统一用字符串拼装，
 *    保证与上游 GSON 序列化出来的 JSON 形状一致（键顺序按写入顺序，null 不写）。
 */
import { AiCapability } from '../../../domain/model/AiModels';

/** JSON 文本拼装（不依赖对象字面量，符合 ArkTS 严格模式） */
export class JsonWriter {
  static str(value: string): string {
    return JSON.stringify(value);
  }

  static num(value: number): string {
    return Number.isFinite(value) ? value.toString() : '0';
  }

  static bool(value: boolean): string {
    return value ? 'true' : 'false';
  }

  static nullValue(): string {
    return 'null';
  }

  /** fields 是已序列化好的 "key":value 片段 */
  static obj(fields: string[]): string {
    return '{' + fields.join(',') + '}';
  }

  static arr(items: string[]): string {
    return '[' + items.join(',') + ']';
  }

  static field(key: string, serializedValue: string): string {
    return JsonWriter.str(key) + ':' + serializedValue;
  }
}

/** 上游 String.toJsonObject()：坏 JSON 返回 null（不抛） */
export function parseJsonObject(text: string): Record<string, Object> | null {
  if (text.trim().length === 0) {
    return null;
  }
  try {
    const parsed: Object = JSON.parse(text) as Object;
    if (parsed === null || Array.isArray(parsed)) {
      return null;
    }
    return parsed as Record<string, Object>;
  } catch (err) {
    return null;
  }
}

export function parseJsonArray(text: string): Object[] | null {
  try {
    const parsed: Object = JSON.parse(text) as Object;
    if (parsed === null || !Array.isArray(parsed)) {
      return null;
    }
    return parsed as Object[];
  } catch (err) {
    return null;
  }
}

/** 上游 JsonObject.getString(name)：null 值当缺失 */
export function jsonString(obj: Record<string, Object> | null, name: string): string | null {
  if (obj === null) {
    return null;
  }
  const value: Object | undefined = obj[name];
  if (value === undefined || value === null) {
    return null;
  }
  if (typeof value === 'string') {
    return value as string;
  }
  if (typeof value === 'number' || typeof value === 'boolean') {
    return String(value);
  }
  return null;
}

export function jsonObject(obj: Record<string, Object> | null,
  name: string): Record<string, Object> | null {
  if (obj === null) {
    return null;
  }
  const value: Object | undefined = obj[name];
  if (value === undefined || value === null || Array.isArray(value)) {
    return null;
  }
  try {
    return value as Record<string, Object>;
  } catch (err) {
    return null;
  }
}

export function jsonArray(obj: Record<string, Object> | null, name: string): Object[] | null {
  if (obj === null) {
    return null;
  }
  const value: Object | undefined = obj[name];
  if (value === undefined || value === null || !Array.isArray(value)) {
    return null;
  }
  return value as Object[];
}

export function jsonNumber(obj: Record<string, Object> | null, name: string): number | null {
  if (obj === null) {
    return null;
  }
  const value: Object | undefined = obj[name];
  if (value === undefined || value === null || typeof value !== 'number') {
    return null;
  }
  return value as number;
}

/** 上游 extractApiErrorMessage：{"error":{"message":..}} -> message/code */
export function extractApiErrorMessage(body: string): string | null {
  const obj: Record<string, Object> | null = parseJsonObject(body);
  const error: Record<string, Object> | null = jsonObject(obj, 'error');
  if (error === null) {
    return null;
  }
  const message: string | null = jsonString(error, 'message');
  if (message !== null && message.length > 0) {
    return message;
  }
  const code: string | null = jsonString(error, 'code');
  if (code !== null && code.length > 0) {
    return code;
  }
  return 'AI provider returned an error';
}

/** 上游 hasReasoningCapability(capabilities) */
export function hasReasoningCapability(capabilities: string[]): boolean {
  return capabilities.indexOf(AiCapability.REASONING) >= 0;
}

/** 上游 internal const AI_SESSION_HEADER（见 AiHandlerSupport.kt） */
export const AI_SESSION_HEADER: string = 'x-opencode-session';

/** 上游 httpErrorMessage 的 body 截断长度 */
export const MAX_ERROR_BODY_LENGTH: number = 600;
