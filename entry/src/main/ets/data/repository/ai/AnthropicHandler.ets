/**
 * Anthropic Messages 协议 handler：上游 `data/repository/ai/AnthropicHandler.kt`（410 行）的等价实现。
 *
 * 关键差异（与上游一致）：
 *  - 认证头是 `x-api-key` + `anthropic-version: 2023-06-01`（不是 Bearer）；
 *  - 请求体 `system` 是顶层字符串，messages 只允许 user/assistant；工具结果是
 *    user 消息里的 `{"type":"tool_result","tool_use_id","content"}` 内容块；
 *  - 工具定义是 `{name,description,input_schema}`；`max_tokens` 必填；
 *  - 思考参数：thinking{adaptive/disabled, display:summarized} + output_config.effort；
 *  - 流式事件：content_block_delta 的 text_delta / thinking_delta / input_json_delta，
 *    content_block_start 的 tool_use（拿 id+name），message_stop 结束。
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
import { applyAnthropicReasoning } from './AiReasoningRequest';
import { JsonWriter, jsonArray, jsonObject, jsonString, parseJsonObject } from './AiSseUtils';
import { OpenAiChatHandler } from './OpenAiChatHandler';
import { SseCall, SseListener, SseRequest } from '../../../help/http/SseClient';
import { IOException } from '../../../help/http/IOException';

/** Anthropic max_tokens 兜底：上游在缺失时也不给 0（API 会 400） */
const DEFAULT_MAX_TOKENS: number = 4096;

export class AnthropicHandler implements AiProtocolHandler {
  private activeCall: SseCall | null = null;

  protocols(): string[] {
    return [AiProtocol.ANTHROPIC_MESSAGES];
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
    const url: string = joinUrl(provider.baseUrl, provider.messagesPath);
    const result: AiHttpResult = await postJson(httpClientFor(request), url, headers,
      AnthropicHandler.buildBody(request, false));
    ensureSuccess(result);
    return new AiGenerateResponse(AnthropicHandler.parseContent(result.body), result.body);
  }

  async stream(request: AiGenerateRequest, emitEvent: (event: AiStreamEvent) => void): Promise<void> {
    const provider: AiProviderConfig = request.model.provider;
    const headers: Map<string, string> = aiRequestHeaders(provider, request.sessionId,
      defaultProtocolHeaders(provider));
    const url: string = joinUrl(provider.baseUrl, provider.messagesPath);
    const sseRequest = new SseRequest();
    sseRequest.url = url;
    sseRequest.method = 'POST';
    sseRequest.headers = headers;
    sseRequest.body = AnthropicHandler.buildBody(request, true);
    return new Promise<void>((resolve: () => void, reject: (reason: Object) => void) => {
      const listener: SseListener = new SseListener();
      listener.onData = (payload: string): void => {
        try {
          AnthropicHandler.parseStreamPayload(payload, emitEvent);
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
    const modelsPath: string = provider.modelsPath === null ? '/v1/models' : provider.modelsPath;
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
    let maxTokens: number = request.params.maxOutputTokens === null
      ? 0 : request.params.maxOutputTokens;
    if (maxTokens <= 0 && request.model.maxOutputTokens > 0) {
      maxTokens = request.model.maxOutputTokens;
    }
    if (maxTokens <= 0) {
      maxTokens = DEFAULT_MAX_TOKENS;
    }
    fields.push(JsonWriter.field('max_tokens', JsonWriter.num(maxTokens)));
    const systemText: string = AnthropicHandler.systemText(request.messages);
    if (systemText.length > 0) {
      fields.push(JsonWriter.field('system', JsonWriter.str(systemText)));
    }
    fields.push(JsonWriter.field('messages', AnthropicHandler.messagesJson(request.messages)));
    if (stream) {
      fields.push(JsonWriter.field('stream', JsonWriter.bool(true)));
    }
    if (request.tools.length > 0) {
      fields.push(JsonWriter.field('tools', AnthropicHandler.toolsJson(request.tools)));
    }
    const reasoning: Map<string, Object> = new Map<string, Object>();
    applyAnthropicReasoning(reasoning, request);
    const keys: string[] = Array.from(reasoning.keys());
    for (const key of keys) {
      const value: Object | undefined = reasoning.get(key);
      if (value !== undefined) {
        fields.push(JsonWriter.field(key, OpenAiChatHandler.serializeValue(value)));
      }
    }
    return JsonWriter.obj(fields);
  }

  private static systemText(messages: AiMessage[]): string {
    const parts: string[] = [];
    for (const message of messages) {
      if (message.role === 'system') {
        parts.push(message.content);
      }
    }
    return parts.join('\n\n');
  }

  private static messagesJson(messages: AiMessage[]): string {
    const items: string[] = [];
    for (const message of messages) {
      if (message.role === 'system') {
        continue;
      }
      if (message.role === 'tool') {
        const block: string = JsonWriter.obj([
          JsonWriter.field('type', JsonWriter.str('tool_result')),
          JsonWriter.field('tool_use_id',
            JsonWriter.str(message.toolCallId === null ? '' : message.toolCallId)),
          JsonWriter.field('content', JsonWriter.str(message.content))
        ]);
        items.push(JsonWriter.obj([
          JsonWriter.field('role', JsonWriter.str('user')),
          JsonWriter.field('content', JsonWriter.arr([block]))
        ]));
        continue;
      }
      const blocks: string[] = [];
      if (message.content.length > 0) {
        blocks.push(JsonWriter.obj([
          JsonWriter.field('type', JsonWriter.str('text')),
          JsonWriter.field('text', JsonWriter.str(message.content))
        ]));
      }
      for (const call of message.toolCalls) {
        blocks.push(JsonWriter.obj([
          JsonWriter.field('type', JsonWriter.str('tool_use')),
          JsonWriter.field('id', JsonWriter.str(call.id)),
          JsonWriter.field('name', JsonWriter.str(call.name)),
          JsonWriter.field('input', AnthropicHandler.rawJsonOrEmpty(call.arguments))
        ]));
      }
      items.push(JsonWriter.obj([
        JsonWriter.field('role', JsonWriter.str(message.role === 'assistant' ? 'assistant' : 'user')),
        JsonWriter.field('content', JsonWriter.arr(blocks))
      ]));
    }
    return JsonWriter.arr(items);
  }

  private static toolsJson(tools: AiToolDefinition[]): string {
    const items: string[] = [];
    for (const tool of tools) {
      items.push(JsonWriter.obj([
        JsonWriter.field('name', JsonWriter.str(tool.name)),
        JsonWriter.field('description', JsonWriter.str(tool.description)),
        JsonWriter.field('input_schema', OpenAiChatHandler.serializeValue(tool.inputSchema))
      ]));
    }
    return JsonWriter.arr(items);
  }

  /** tool_use.input 必须是对象：解析失败时给空对象，避免整条历史 400 */
  private static rawJsonOrEmpty(argumentsJson: string): string {
    const trimmed: string = argumentsJson.trim();
    if (trimmed.startsWith('{') && trimmed.endsWith('}')) {
      return trimmed;
    }
    return '{}';
  }

  /** 非流式：content[] 里 type=text 的拼接 */
  static parseContent(body: string): string {
    const root: Record<string, Object> | null = parseJsonObject(body);
    const content: Object[] | null = jsonArray(root, 'content');
    if (content === null) {
      return '';
    }
    const parts: string[] = [];
    for (const item of content) {
      const block: Record<string, Object> | null = item as Record<string, Object>;
      const type: string | null = jsonString(block, 'type');
      if (type !== 'text') {
        continue;
      }
      const text: string | null = jsonString(block, 'text');
      if (text !== null) {
        parts.push(text);
      }
    }
    return parts.join('');
  }

  /** 流式：content_block_delta / content_block_start / message_stop */
  static parseStreamPayload(payload: string, emitEvent: (event: AiStreamEvent) => void): void {
    const root: Record<string, Object> | null = parseJsonObject(payload);
    if (root === null) {
      return;
    }
    const type: string | null = jsonString(root, 'type');
    if (type === null) {
      return;
    }
    if (type === 'content_block_start') {
      const block: Record<string, Object> | null = jsonObject(root, 'content_block');
      if (block !== null && jsonString(block, 'type') === 'tool_use') {
        emitEvent(new AiStreamEventToolCallDelta(jsonString(block, 'id'),
          jsonNumberValue(root, 'index'), jsonString(block, 'name'), '', 'tool_use'));
      }
      return;
    }
    if (type !== 'content_block_delta') {
      return;
    }
    const delta: Record<string, Object> | null = jsonObject(root, 'delta');
    if (delta === null) {
      return;
    }
    const deltaType: string | null = jsonString(delta, 'type');
    if (deltaType === 'text_delta') {
      const text: string | null = jsonString(delta, 'text');
      if (text !== null && text.length > 0) {
        emitEvent(new AiStreamEventContent(text));
      }
      return;
    }
    if (deltaType === 'thinking_delta') {
      const thinking: string | null = jsonString(delta, 'thinking');
      if (thinking !== null && thinking.length > 0) {
        emitEvent(new AiStreamEventReasoning(thinking));
      }
      return;
    }
    if (deltaType === 'input_json_delta') {
      const partial: string | null = jsonString(delta, 'partial_json');
      if (partial !== null && partial.length > 0) {
        emitEvent(new AiStreamEventToolCallDelta(null, jsonNumberValue(root, 'index'), null,
          partial, 'tool_use'));
      }
    }
  }
}

function jsonNumberValue(obj: Record<string, Object>, key: string): number | null {
  const value: Object | undefined = obj[key];
  if (value === undefined || value === null || typeof value !== 'number') {
    return null;
  }
  return Math.trunc(value as number);
}