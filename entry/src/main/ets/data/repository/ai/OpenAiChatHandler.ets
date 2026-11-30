/**
 * OpenAI Chat Completions 协议 handler：上游 `data/repository/ai/OpenAiChatHandler.kt`（371 行）的等价实现。
 *
 * 覆盖：
 *  - 非流式 POST {baseUrl}{chatPath}，解析 choices[0].message 的 content / reasoning_content / tool_calls；
 *  - 流式 SSE：choices[0].delta 的 content / reasoning_content / reasoning / tool_calls 增量；
 *  - 列模型 GET {modelsUrl 或 baseUrl+/models}；
 *  - 头：Authorization: Bearer + 用户自定义头（后者覆盖）+ opencode 会话头；
 *  - 思考参数：AiReasoningRequest.applyChatReasoning（含 DeepSeek 模型级开关）。
 *
 * 与上游的差异（记录在案，不影响现有 provider）：
 *  - 上游还支持 vision 图片输入（AiImageInput -> image_url 分片）；本端文本链未接图片，遇到时跳过；
 *  - 上游 `stream_options.include_usage` 只在需要 usage 统计时下发，本端不下发（不消费 usage）。
 */
import {
  AiAvailableModel, AiGenerateRequest, AiGenerateResponse, AiMessage, AiProviderConfig, AiProtocol,
  AiToolDefinition
} from '../../../domain/model/AiModels';
import { AiStreamEvent, AiStreamEventContent, AiStreamEventReasoning, AiStreamEventToolCallDelta } from '../../../domain/gateway/AiTextGateway';

import { AiProtocolHandler } from './AiProtocolHandler';
import { AiHttpResult, defaultProtocolHeaders, ensureSuccess, getJson, joinUrl,
  parseModelsResponse, postJson } from './AiHandlerBase';
import { aiOkHttpClient, httpClientFor } from './AiHttpClient';
import { aiRequestHeaders } from './AiHandlerSupport';
import { applyChatReasoning } from './AiReasoningRequest';
import { JsonWriter, jsonArray, jsonObject, jsonString, parseJsonObject } from './AiSseUtils';
import { SseCall, SseListener, SseRequest } from '../../../help/http/SseClient';
import { IOException } from '../../../help/http/IOException';

export class OpenAiChatHandler implements AiProtocolHandler {
  private activeCall: SseCall | null = null;

  protocols(): string[] {
    return [AiProtocol.OPENAI_CHAT_COMPLETIONS];
  }

  cancel(): void {
    const call: SseCall | null = this.activeCall;
    this.activeCall = null;
    if (call !== null) {
      call.cancel();
    }
  }

  async generate(request: AiGenerateRequest): Promise<AiGenerateResponse> {
    const provider: AiProviderConfig = request.model.provider;
    const headers: Map<string, string> = aiRequestHeaders(provider, request.sessionId,
      defaultProtocolHeaders(provider));
    const body: string = OpenAiChatHandler.buildBody(request, false);
    const url: string = joinUrl(provider.baseUrl, provider.chatPath);
    const result: AiHttpResult = await postJson(httpClientFor(request), url, headers, body);
    ensureSuccess(result);
    return new AiGenerateResponse(OpenAiChatHandler.parseContent(result.body), result.body);
  }

  async stream(request: AiGenerateRequest, emitEvent: (event: AiStreamEvent) => void): Promise<void> {
    const provider: AiProviderConfig = request.model.provider;
    const headers: Map<string, string> = aiRequestHeaders(provider, request.sessionId,
      defaultProtocolHeaders(provider));
    const body: string = OpenAiChatHandler.buildBody(request, true);
    const url: string = joinUrl(provider.baseUrl, provider.chatPath);
    const sseRequest = new SseRequest();
    sseRequest.url = url;
    sseRequest.method = 'POST';
    sseRequest.headers = headers;
    sseRequest.body = body;
    return new Promise<void>((resolve: () => void, reject: (reason: Object) => void) => {
      const listener: SseListener = new SseListener();
      listener.onData = (payload: string): void => {
        try {
          OpenAiChatHandler.parseStreamPayload(payload, emitEvent);
        } catch (err) {
          reject(err);
        }
      };
      listener.onError = (error: IOException): void => {
        reject(error);
      };
      listener.onComplete = (): void => {
        resolve();
      };
      const call = new SseCall(sseRequest, listener);
      this.activeCall = call;
      call.start().catch((err: Object) => {
        reject(err);
      });
    });
  }

  async fetchModels(provider: AiProviderConfig): Promise<AiAvailableModel[]> {
    const modelsPath: string = provider.modelsPath === null ? '/models' : provider.modelsPath;
    const url: string = provider.modelsUrl !== null && provider.modelsUrl.length > 0
      ? provider.modelsUrl : joinUrl(provider.baseUrl, modelsPath);
    const headers: Map<string, string> = aiRequestHeaders(provider, null,
      defaultProtocolHeaders(provider));
    const result: AiHttpResult = await getJson(aiOkHttpClient(), url, headers);
    ensureSuccess(result);
    return parseModelsResponse(result.body);
  }

  /** 组装请求体（流式/非流式只差 stream 字段） */
  static buildBody(request: AiGenerateRequest, stream: boolean): string {
    const provider: AiProviderConfig = request.model.provider;
    const fields: string[] = [];
    fields.push(JsonWriter.field('model', JsonWriter.str(request.model.modelId)));
    fields.push(JsonWriter.field('messages', OpenAiChatHandler.messagesJson(request.messages)));
    if (stream) {
      fields.push(JsonWriter.field('stream', JsonWriter.bool(true)));
    }
    const params = request.params;
    if (params.temperature !== null) {
      fields.push(JsonWriter.field('temperature', JsonWriter.num(params.temperature)));
    }
    if (params.maxOutputTokens !== null) {
      fields.push(JsonWriter.field('max_tokens', JsonWriter.num(params.maxOutputTokens)));
    }
    if (params.topP !== null) {
      fields.push(JsonWriter.field('top_p', JsonWriter.num(params.topP)));
    }
    if (request.tools.length > 0) {
      fields.push(JsonWriter.field('tools', OpenAiChatHandler.toolsJson(request.tools)));
    }
    const reasoning: Map<string, Object> = new Map<string, Object>();
    applyChatReasoning(reasoning, request);
    const reasoningKeys: string[] = Array.from(reasoning.keys());
    for (const key of reasoningKeys) {
      const value: Object | undefined = reasoning.get(key);
      if (value !== undefined) {
        fields.push(JsonWriter.field(key, OpenAiChatHandler.serializeValue(value)));
      }
    }
    return JsonWriter.obj(fields);
  }

  private static messagesJson(messages: AiMessage[]): string {
    const items: string[] = [];
    for (const message of messages) {
      const fields: string[] = [];
      fields.push(JsonWriter.field('role', JsonWriter.str(message.role)));
      if (message.role === 'tool') {
        fields.push(JsonWriter.field('content', JsonWriter.str(message.content)));
        if (message.toolCallId !== null) {
          fields.push(JsonWriter.field('tool_call_id', JsonWriter.str(message.toolCallId)));
        }
        items.push(JsonWriter.obj(fields));
        continue;
      }
      fields.push(JsonWriter.field('content', JsonWriter.str(message.content)));
      if (message.toolCalls.length > 0) {
        const calls: string[] = [];
        for (const call of message.toolCalls) {
          const functionFields: string[] = [];
          functionFields.push(JsonWriter.field('name', JsonWriter.str(call.name)));
          functionFields.push(JsonWriter.field('arguments', JsonWriter.str(call.arguments)));
          calls.push(JsonWriter.obj([
            JsonWriter.field('id', JsonWriter.str(call.id)),
            JsonWriter.field('type', JsonWriter.str('function')),
            JsonWriter.field('function', JsonWriter.obj(functionFields))
          ]));
        }
        fields.push(JsonWriter.field('tool_calls', JsonWriter.arr(calls)));
      }
      items.push(JsonWriter.obj(fields));
    }
    return JsonWriter.arr(items);
  }

  private static toolsJson(tools: AiToolDefinition[]): string {
    const items: string[] = [];
    for (const tool of tools) {
      const functionFields: string[] = [];
      functionFields.push(JsonWriter.field('name', JsonWriter.str(tool.name)));
      functionFields.push(JsonWriter.field('description', JsonWriter.str(tool.description)));
      functionFields.push(JsonWriter.field('parameters',
        OpenAiChatHandler.serializeSchema(tool.inputSchema)));
      items.push(JsonWriter.obj([
        JsonWriter.field('type', JsonWriter.str('function')),
        JsonWriter.field('function', JsonWriter.obj(functionFields))
      ]));
    }
    return JsonWriter.arr(items);
  }

  private static serializeSchema(schema: Map<string, Object>): string {
    const fields: string[] = [];
    const keys: string[] = Array.from(schema.keys());
    for (const key of keys) {
      const value: Object | undefined = schema.get(key);
      if (value !== undefined) {
        fields.push(JsonWriter.field(key, OpenAiChatHandler.serializeValue(value)));
      }
    }
    return JsonWriter.obj(fields);
  }

  static serializeValue(value: Object): string {
    if (value instanceof Map) {
      const map: Map<string, Object> = value as Map<string, Object>;
      const fields: string[] = [];
      const keys: string[] = Array.from(map.keys());
      for (const key of keys) {
        const item: Object | undefined = map.get(key);
        if (item !== undefined) {
          fields.push(JsonWriter.field(key, OpenAiChatHandler.serializeValue(item)));
        }
      }
      return JsonWriter.obj(fields);
    }
    if (Array.isArray(value)) {
      const items: string[] = [];
      const array: Object[] = value as Object[];
      for (const item of array) {
        items.push(OpenAiChatHandler.serializeValue(item));
      }
      return JsonWriter.arr(items);
    }
    if (typeof value === 'string') {
      return JsonWriter.str(value as string);
    }
    if (typeof value === 'number') {
      return JsonWriter.num(value as number);
    }
    if (typeof value === 'boolean') {
      return JsonWriter.bool(value as boolean);
    }
    return JsonWriter.nullValue();
  }

  /** 非流式响应：choices[0].message.content */
  static parseContent(body: string): string {
    const root: Record<string, Object> | null = parseJsonObject(body);
    const choices: Object[] | null = jsonArray(root, 'choices');
    if (choices === null || choices.length === 0) {
      return '';
    }
    const message: Record<string, Object> | null = jsonObject(choices[0] as Record<string, Object>,
      'message');
    const content: string | null = jsonString(message, 'content');
    return content === null ? '' : content;
  }

  /** 流式增量：choices[0].delta 的 content / reasoning / tool_calls */
  static parseStreamPayload(payload: string, emitEvent: (event: AiStreamEvent) => void): void {
    const root: Record<string, Object> | null = parseJsonObject(payload);
    if (root === null) {
      return;
    }
    const choices: Object[] | null = jsonArray(root, 'choices');
    if (choices === null || choices.length === 0) {
      return;
    }
    const delta: Record<string, Object> | null = jsonObject(choices[0] as Record<string, Object>,
      'delta');
    if (delta === null) {
      return;
    }
    const content: string | null = jsonString(delta, 'content');
    if (content !== null && content.length > 0) {
      emitEvent(new AiStreamEventContent(content));
    }
    let reasoning: string | null = jsonString(delta, 'reasoning_content');
    if (reasoning === null) {
      reasoning = jsonString(delta, 'reasoning');
    }
    if (reasoning !== null && reasoning.length > 0) {
      emitEvent(new AiStreamEventReasoning(reasoning));
    }
    const toolCalls: Object[] | null = jsonArray(delta, 'tool_calls');
    if (toolCalls === null) {
      return;
    }
    for (const item of toolCalls) {
      const call: Record<string, Object> | null = item as Record<string, Object>;
      if (call === null) {
        continue;
      }
      const id: string | null = jsonString(call, 'id');
      const indexValue: string | null = jsonString(call, 'index');
      const index: number = indexValue === null ? 0 : Number(indexValue);
      const functionObject: Record<string, Object> | null = jsonObject(call, 'function');
      const name: string | null = jsonString(functionObject, 'name');
      const argumentsDelta: string | null = jsonString(functionObject, 'arguments');
      emitEvent(new AiStreamEventToolCallDelta(id, Number.isNaN(index) ? 0 : index, name,
        argumentsDelta, 'tool_call'));
    }
  }
}