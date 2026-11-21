/**
 * 上游 `data/repository/ai/AiHandlerSupport.kt`（61 行）逐行转写。
 *
 * 三件事：
 *  1. 会话头：OpenCode Go 网关缺 `x-opencode-session` 会 400（上游按 id/name/baseUrl 命中，
 *     所以用户手配同 baseUrl 的 profile 也生效）；
 *  2. 头合并顺序：provider headers -> 会话头 -> 用户自定义头（覆盖）-> 协议头（覆盖）；
 *  3. HTTP 错误文本：HTTP/2 下 okhttp 的 message 常常为空，必须带响应体，否则只剩 "HTTP 400"。
 */
import { AiProviderConfig } from '../../../domain/model/AiModels';
import { AI_SESSION_HEADER, MAX_ERROR_BODY_LENGTH } from './AiSseUtils';

/** 上游 requiresSessionHeader() */
export function requiresSessionHeader(provider: AiProviderConfig): boolean {
  const identity: string = (provider.id + ' ' + provider.name + ' ' + provider.baseUrl).toLowerCase();
  return identity.indexOf('opencode') >= 0;
}

/** 上游 sessionHeaders(sessionId)：会话 id 优先，没有就用 provider id（列表模型/后台任务） */
export function sessionHeaders(provider: AiProviderConfig,
  sessionId: string | null): Map<string, string> {
  const headers: Map<string, string> = new Map<string, string>();
  if (!requiresSessionHeader(provider)) {
    return headers;
  }
  let value: string = '';
  if (sessionId !== null && sessionId.trim().length > 0) {
    value = sessionId;
  } else if (provider.id.trim().length > 0) {
    value = provider.id;
  }
  if (value.length > 0) {
    headers.set(AI_SESSION_HEADER, value);
  }
  return headers;
}

/** 上游 aiRequestHeaders(sessionId, protocolHeaders) 的合并顺序 */
export function aiRequestHeaders(provider: AiProviderConfig, sessionId: string | null,
  protocolHeaders: Map<string, string>): Map<string, string> {
  const merged: Map<string, string> = new Map<string, string>();
  copyInto(merged, provider.headers);
  copyInto(merged, sessionHeaders(provider, sessionId));
  copyInto(merged, provider.customHeaders);
  copyInto(merged, protocolHeaders);
  return merged;
}

function copyInto(target: Map<string, string>, source: Map<string, string>): void {
  const keys: string[] = Array.from(source.keys());
  for (const key of keys) {
    const value: string | undefined = source.get(key);
    if (value !== undefined) {
      target.set(key, value);
    }
  }
}

/** 上游 httpErrorMessage()："HTTP <code>: <body 截断>" */
export function httpErrorMessage(code: number, message: string, body: string | null): string {
  let detail: string = '';
  const trimmedBody: string = body === null ? '' : body.trim();
  if (trimmedBody.length > 0) {
    detail = trimmedBody.length > MAX_ERROR_BODY_LENGTH
      ? trimmedBody.substring(0, MAX_ERROR_BODY_LENGTH) + '…' : trimmedBody;
  } else {
    detail = message.trim();
  }
  return detail.length === 0 ? 'HTTP ' + code.toString()
    : 'HTTP ' + code.toString() + ': ' + detail;
}
