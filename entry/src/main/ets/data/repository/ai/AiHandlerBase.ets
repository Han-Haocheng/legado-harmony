/**
 * 三个协议 handler 的公共底座（上游没有这个文件，逻辑分散在 AiHandlerSupport + 各 handler 里；
 * 这里抽出「URL 拼接 / 认证头 / 非流式 POST / 列模型」四件纯样板，行为与上游逐个调用点一致）。
 *
 * 非流式 POST 走上游同一条链：help/http 的 OkHttpClient + OkHttpUtils.newCallResponse。
 * 4xx/5xx 不会抛，统一折成 AiHttpException（statusCode 结构化，message 带响应体，见 AiHandlerSupport）。
 */
import { OkHttpClient } from '../../../help/http/OkHttpClient';
import { Request, RequestBuilder } from '../../../help/http/Request';
import { Response } from '../../../help/http/Response';
import { RequestBody } from '../../../help/http/RequestBody';
import { MediaType } from '../../../help/http/MediaType';
import { newCallResponse, text } from '../../../help/http/OkHttpUtils';
import { IOException } from '../../../help/http/IOException';
import {
  AiAvailableModel, AiHttpException, AiProviderConfig, AiProtocol
} from '../../../domain/model/AiModels';
import { httpErrorMessage } from './AiHandlerSupport';
import { parseJsonObject, jsonString, jsonArray, jsonNumber } from './AiSseUtils';

const JSON_MEDIA_TYPE: MediaType = MediaType.toMediaType('application/json; charset=utf-8');

/** 非流式请求结果 */
export class AiHttpResult {
  readonly code: number;
  readonly body: string;

  constructor(code: number, body: string) {
    this.code = code;
    this.body = body;
  }
}

/** provider.baseUrl + path（path 以 / 开头则直接拼，避免重复斜杠） */
export function joinUrl(baseUrl: string, path: string): string {
  const base: string = baseUrl.endsWith('/') ? baseUrl.substring(0, baseUrl.length - 1) : baseUrl;
  if (path.length === 0) {
    return base;
  }
  return path.startsWith('/') ? base + path : base + '/' + path;
}

/** 协议头：OpenAI 系用 Authorization: Bearer；Anthropic 用 x-api-key + anthropic-version */
export function defaultProtocolHeaders(provider: AiProviderConfig): Map<string, string> {
  const headers: Map<string, string> = new Map<string, string>();
  headers.set('Content-Type', 'application/json');
  headers.set('Accept', 'application/json');
  if (provider.protocol === AiProtocol.ANTHROPIC_MESSAGES) {
    headers.set('x-api-key', provider.apiKey);
    headers.set('anthropic-version', '2023-06-01');
  } else {
    headers.set('Authorization', 'Bearer ' + provider.apiKey);
  }
  return headers;
}

/** 发一次 POST（非流式），返回 code+body；网络失败抛 IOException */
export async function postJson(client: OkHttpClient, url: string, headers: Map<string, string>,
  body: string): Promise<AiHttpResult> {
  const response: Response = await newCallResponse(client, 0, null, (builder: RequestBuilder) => {
    builder.url(url);
    builder.method('POST', RequestBody.create(JSON_MEDIA_TYPE, body));
    addHeaders(builder, headers);
  });
  const textBody: string = text(response.body, 'utf-8');
  return new AiHttpResult(response.code, textBody);
}

/** 发一次 GET（列模型） */
export async function getJson(client: OkHttpClient, url: string,
  headers: Map<string, string>): Promise<AiHttpResult> {
  const response: Response = await newCallResponse(client, 0, null, (builder: RequestBuilder) => {
    builder.url(url);
    builder.method('GET', null);
    addHeaders(builder, headers);
  });
  return new AiHttpResult(response.code, text(response.body, 'utf-8'));
}

export function addHeaders(builder: RequestBuilder, headers: Map<string, string>): void {
  const keys: string[] = Array.from(headers.keys());
  for (const key of keys) {
    const value: string | undefined = headers.get(key);
    if (value !== undefined) {
      builder.addHeader(key, value);
    }
  }
}

/** 4xx/5xx -> AiHttpException（body 保留在 message 里） */
export function ensureSuccess(result: AiHttpResult): void {
  if (result.code < 200 || result.code >= 300) {
    throw new AiHttpException(result.code, httpErrorMessage(result.code, '', result.body));
  }
}

/**
 * 解析 OpenAI 风格 /v1/models 响应：{"data":[{"id":..,"name":..}]}；
 * Anthropic 的 /v1/models 同形（data[].display_name 兜底）。
 */
export function parseModelsResponse(body: string): AiAvailableModel[] {
  const models: AiAvailableModel[] = [];
  const root: Record<string, Object> | null = parseJsonObject(body);
  const data: Object[] | null = jsonArray(root, 'data');
  if (data === null) {
    return models;
  }
  for (const item of data) {
    let record: Record<string, Object> | null = null;
    try {
      record = item as Record<string, Object>;
    } catch (err) {
      continue;
    }
    const id: string | null = jsonString(record, 'id');
    if (id === null || id.length === 0) {
      continue;
    }
    let name: string | null = jsonString(record, 'name');
    if (name === null) {
      name = jsonString(record, 'display_name');
    }
    const contextWindow: number | null = jsonNumber(record, 'context_window');
    models.push(new AiAvailableModel(id, name === null ? id : name,
      contextWindow === null ? 0 : contextWindow, 0));
  }
  return models;
}
