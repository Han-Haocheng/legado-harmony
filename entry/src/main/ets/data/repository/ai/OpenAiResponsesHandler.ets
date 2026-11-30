/**
 * OpenAI Responses 协议 handler：上游 `data/repository/ai/OpenAiResponsesHandler.kt`（348 行）的等价实现。
 *
 * 关键差异（相对 chat completions，与上游一致）：
 *  - 请求体是 `input` 而非 `messages`，输入项 content 用 `{type:"input_text",text}`；
 *  - 工具定义是扁平 `{type:"function",name,description,parameters}`；
 *  - 思考参数是 `reasoning: {summary:"auto", effort}`；
 *  - 流式事件名不同：`response.output_text.delta` / `response.reasoning_summary_text.delta` /
 *    `response.function_call_arguments.delta` / `response.output_item.added`（拿 call_id+name）/
 *    `response.completed`；
 *  - 非流式响应从 `output[]` 里拼 message 的 content[].text。
 *  - 历史里的工具调用/结果用 `function_call` 与 `function_call_output` 输入项表达。
 */
import {
  AiAvailableModel, AiGenerateRequest, AiGenerateResponse, AiMessage, AiProviderConfig, AiProtocol,
  AiToolDefinition
} from '../../../domain/model/AiModels';
import { AiStreamEvent, AiStreamEventContent, AiStreamEventReasoning, AiStreamEventToolCallDelta } from '../../../domain/gateway/AiTextGateway';

import { AiProtocolHandler } from './AiProtocolHandler';
import { AiHttpResult, defaultProtocolHeaders, ensureSuccess, getJson, joinUrl, parseModelsResponse,
  postJson } from './AiHandlerBase';
import { aiOkHttpClient, httpClientFor } from './AiHttpClient';
import { aiRequestHeaders } from './AiHandlerSupport';
import { applyResponsesReasoning } from './AiReasoningRequest';
import { JsonWriter, jsonArray, jsonObject, jsonString, parseJsonObject } from './AiSseUtils';
import { OpenAiChatHandler } from './OpenAiChatHandler';
import { SseCall, SseListener, SseRequest } from '../../../help/http/SseClient';
import { IOException } from '../../../help/http/IOException';

export class OpenAiResponsesHandler implements AiProtocolHandler {
  private activeCall: SseCall | null = null;

  protocols(): string[] {
    return [AiProtocol.OPENAI_RESPONSES];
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
    const url: string = joinUrl(provider.baseUrl, provider.responsesPath);
    const result: AiHttpResult = await postJson(httpClientFor(request), url, headers,
      OpenAiResponsesHandler.buildBody(request, false));
    ensureSuccess(result);
    return new AiGenerateResponse(OpenAiResponsesHandler.parseContent(result.body), result.body);
  }

  async stream(request: AiGenerateRequest, emitEvent: (event: AiStreamEvent) => void): Promise<void> {
    const provider: AiProviderConfig = request.model.provider;
    const headers: Map<string, string> = aiRequestHeaders(provider, request.sessionId,
      defaultProtocolHeaders(provider));
    const url: string = joinUrl(provider.baseUrl, provider.responsesPath);
    const sseRequest = new SseRequest();
    sseRequest.url = url;
    sseRequest.method = 'POST';
    sseRequest.headers = headers;
    sseRequest.body = OpenAiResponsesHandler.buildBody(request, true);
    return new Promise<void>((resolve: () => void, reject: (reason: Object) => void) => {
      const listener: SseListener = new SseListener();
      listener.onData = (payload: string): void => {
        try {
          OpenAiResponsesHandler.parseStreamPayload(payload, emitEvent);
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

  static buildBody(request: AiGenerateRequest, stream: boolean): string {
    const fields: string[] = [];
    fields.push(JsonWriter.field('model', JsonWriter.str(request.model.modelId)));
    fields.push(JsonWriter.field('input', OpenAiResponsesHandler.inputJson(request.messages)));
    if (stream) {
      fields.push(JsonWriter.field('stream', JsonWriter.bool(true)));
    }
    const params = request.params;
    if (params.temperature !== null) {
      fields.push(JsonWriter.field('temperature', JsonWriter.num(params.temperature)));
    }
    if (params.maxOutputTokens !== null) {
      fields.push(JsonWriter.field('max_output_tokens', JsonWriter.num(params.maxOutputTokens)));
    } else if (request.model.maxOutputTokens > 0) {
      fields.push(JsonWriter.field('max_output_tokens',
        JsonWriter.num(request.model.maxOutputTokens)));
    }
    if (params.topP !== null) {
      fields.push(JsonWriter.field('top_p', JsonWriter.num(params.topP)));
    }
    if (request.tools.length > 0) {
      fields.push(JsonWriter.field('tools', OpenAiResponsesHandler.toolsJson(request.tools)));
    }
    const reasoning: Map<string, Object> = new Map<string, Object>();
    applyResponsesReasoning(reasoning, request);
    const keys: string[] = Array.from(reasoning.keys());
    for (const key of keys) {
      const value: Object | undefined = reasoning.get(key);
      if (value !== undefined) {
        fields.push(JsonWriter.field(key, OpenAiChatHandler.serializeValue(value)));
      }
    }
    return JsonWriter.obj(fields);
  }

  private static inputJson(messages: AiMessage[]): string {
    const items: string[] = [];
    for (const message of messages) {
      if (message.role === 'tool') {
        items.push(JsonWriter.obj([
          JsonWriter.field('type', JsonWriter.str('function_call_output')),
          JsonWriter.field('call_id', JsonWriter.str(message.toolCallId === null ? '' : message.toolCallId)),
          JsonWriter.field('output', JsonWriter.str(message.content))
        ]));
        continue;
      }
      if (message.role === 'assistant' && message.toolCalls.length > 0) {
        for (const call of message.toolCalls) {
          items.push(JsonWriter.obj([
            JsonWriter.field('type', JsonWriter.str('function_call')),
            JsonWriter.field('call_id', JsonWriter.str(call.id)),
            JsonWriter.field('name', JsonWriter.str(call.name)),
            JsonWriter.field('arguments', JsonWriter.str(call.arguments))
          ]));
        }
        if (message.content.length > 0) {
          items.push(OpenAiResponsesHandler.textItem(message.role, message.content));
        }
        continue;
      }
      items.push(OpenAiResponsesHandler.textItem(message.role, message.content));
    }
    return JsonWriter.arr(items);
  }

  private static textItem(role: string, text: string): string {
    const contentType: string = role === 'assistant' ? 'output_text' : 'input_text';
    const content: string = JsonWriter.arr([
      JsonWriter.obj([
        JsonWriter.field('type', JsonWriter.str(contentType)),
        JsonWriter.field('text', JsonWriter.str(text))
      ])
    ]);
    return JsonWriter.obj([
      JsonWriter.field('role', JsonWriter.str(role === 'system' ? 'system' : role)),
      JsonWriter.field('content', content)
    ]);
  }

  private static toolsJson(tools: AiToolDefinition[]): string {
    const items: string[] = [];
    for (const tool of tools) {
      items.push(JsonWriter.obj([
        JsonWriter.field('type', JsonWriter.str('function')),
        JsonWriter.field('name', JsonWriter.str(tool.name)),
        JsonWriter.field('description', JsonWriter.str(tool.description)),
        JsonWriter.field('parameters', OpenAiChatHandler.serializeValue(tool.inputSchema))
      ]));
    }
    return JsonWriter.arr(items);
  }

  /** 非流式：output[] 里 type=message 的 content[].text 顺序拼接 */
  static parseContent(body: string): string {
    const root: Record<string, Object> | null = parseJsonObject(body);
    const output: Object[] | null = jsonArray(root, 'output');
    if (output === null) {
      return '';
    }
    const parts: string[] = [];
    for (const item of output) {
      const record: Record<string, Object> | null = item as Record<string, Object>;
      if (record === null) {
        continue;
      }
      const content: Object[] | null = jsonArray(record, 'content');
      if (content === null) {
        continue;
      }
      for (const entry of content) {
        const text: string | null = jsonString(entry as Record<string, Object>, 'text');
        if (text !== null) {
          parts.push(text);
        }
      }
    }
    return parts.join('');
  }

  /** 流式：按 event type 分派 */
  static parseStreamPayload(payload: string, emitEvent: (event: AiStreamEvent) => void): void {
    const root: Record<string, Object> | null = parseJsonObject(payload);
    if (root === null) {
      return;
    }
    const type: string | null = jsonString(root, 'type');
    if (type === null) {
      return;
    }
    if (type === 'response.output_text.delta') {
      const delta: string | null = jsonString(root, 'delta');
      if (delta !== null && delta.length > 0) {
        emitEvent(new AiStreamEventContent(delta));
      }
      return;
    }
    if (type === 'response.reasoning_summary_text.delta'
      || type === 'response.reasoning_text.delta') {
      const delta: string | null = jsonString(root, 'delta');
      if (delta !== null && delta.length > 0) {
        emitEvent(new AiStreamEventReasoning(delta));
      }
      return;
    }
    if (type === 'response.output_item.added') {
      const item: Record<string, Object> | null = jsonObject(root, 'item');
      if (item === null) {
        return;
      }
      const itemType: string | null = jsonString(item, 'type');
      if (itemType === 'function_call') {
        emitEvent(new AiStreamEventToolCallDelta(jsonString(item, 'call_id'),
          jsonNumberAsInt(root, 'output_index'), jsonString(item, 'name'), '', 'function_call'));
      }
      return;
    }
    if (type === 'response.function_call_arguments.delta') {
      const delta: string | null = jsonString(root, 'delta');
      if (delta !== null && delta.length > 0) {
        emitEvent(new AiStreamEventToolCallDelta(jsonString(root, 'call_id'),
          jsonNumberAsInt(root, 'output_index'), null, delta, 'function_call'));
      }
    }
  }
}

function jsonNumberAsInt(obj: Record<string, Object>, key: string): number | null {
  const value: Object | undefined = obj[key];
  if (value === undefined || value === null || typeof value !== 'number') {
    return null;
  }
  return Math.trunc(value as number);
}