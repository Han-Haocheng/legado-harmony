/**
 * 对话生成用例：上游 `domain/usecase/AiChatGenerationUseCase`（+ PendingToolRun/ToolTraceBuilder）的等价实现。
 *
 * 职责：把「历史消息 + 用户输入 + 阅读上下文 + 思考强度」组装成 AiGenerateRequest，经协议 handler 流式生成，
 * 把增量（正文/思考/工具调用）回调给 UI，最后拼成 assistant 的 partsJson。
 *
 * 与上游的差异（**能力不具备，不是偷懒**）：
 *  - 上游有工具调用循环：模型请求工具 -> 宿主执行（搜书/查章节等）-> 结果回灌 -> 继续生成，
 *    期间可能停在 PendingToolRun 等用户确认。本端还没有工具实现（tool registry 未移植），
 *    因此只把 tool_call 增量收集成展示分片，不执行、不回灌；工具运行时到位后在此补循环。
 *  - 上游用协程取消；本端 markCancelled + handler.cancel()（SseCall.destroy）。
 *
 * ArkTS 提醒（Lead 2026-11-21）：没有 data class 的 copy，状态更新手写；禁 Object.assign。
 */
import {
  AiGenerateRequest, AiMessage, AiMessageRole, AiModelConfig, AiReasoningLevel,
  AiTaskType, AiToolCall, AiToolContext, AiToolDefinition
} from '../model/AiModels';
import {
  AiStreamEvent, AiStreamEventContent, AiStreamEventReasoning, AiStreamEventToolCallDelta
} from '../gateway/AiTextGateway';
import {
  AiMessagePart, AiMessagePartJson, AiReasoningPart, AiTextPart, AiToolPart
} from '../model/AiMessageParts';
import { AiProviderRegistry } from '../../data/repository/ai/AiProviderRegistry';
import { AiProtocolHandler } from '../../data/repository/ai/AiProtocolHandler';
import { AiRetryUtils } from '../../data/repository/ai/AiRetryUtils';
import { AiGenerationParams } from '../model/AiModels';

/** 上游 PendingToolRun 的等价物：一次「等工具审批」的快照（本端暂不产生，保留类型给后续工具运行时） */
export class PendingToolRun {
  readonly request: AiGenerateRequest;
  readonly conversationId: string | null;
  readonly parentMessageId: string | null;
  readonly toolCalls: AiToolCall[];
  readonly fullText: string;
  readonly fullReasoning: string;
  readonly assistantTextStart: number;

  constructor(request: AiGenerateRequest, conversationId: string | null,
    parentMessageId: string | null, toolCalls: AiToolCall[], fullText: string,
    fullReasoning: string, assistantTextStart: number) {
    this.request = request;
    this.conversationId = conversationId;
    this.parentMessageId = parentMessageId;
    this.toolCalls = toolCalls;
    this.fullText = fullText;
    this.fullReasoning = fullReasoning;
    this.assistantTextStart = assistantTextStart;
  }
}

/** 上游 ToolTraceBuilder：工具调用轨迹（JSON 串，存进消息的 toolTrace） */
export class ToolTraceBuilder {
  private readonly entries: string[] = [];

  addToolCall(call: AiToolCall): void {
    this.entries.push('{"type":"call","id":' + JSON.stringify(call.id) + ',"name":'
      + JSON.stringify(call.name) + ',"arguments":' + JSON.stringify(call.arguments) + '}');
  }

  addToolResult(callId: string, name: string, content: string): void {
    this.entries.push('{"type":"result","callId":' + JSON.stringify(callId) + ',"name":'
      + JSON.stringify(name) + ',"content":' + JSON.stringify(content) + '}');
  }

  isEmpty(): boolean {
    return this.entries.length === 0;
  }

  toJson(): string | null {
    return this.entries.length === 0 ? null : '[' + this.entries.join(',') + ']';
  }
}

/** 流式回调：UI 侧据此增量刷新 */
export interface AiChatStreamCallback {
  onText(delta: string): void;

  onReasoning(delta: string): void;

  onToolCall(id: string | null, index: number | null, name: string | null,
    argumentsDelta: string | null): void;
}

/** 对话系统提示（上游 chat 任务默认模板的等价文案；不含撇号，便于 ArkTS/JSON 双端一致） */
const CHAT_SYSTEM_PROMPT: string =
  'You are a helpful reading assistant inside a novel reader. Answer in the reader language. '
  + 'Use the provided reading context when it helps; never invent book facts.';

export class AiChatGenerationUseCase {
  private readonly registry: AiProviderRegistry;
  private cancelled: boolean = false;
  private activeHandler: AiProtocolHandler | null = null;

  constructor(registry: AiProviderRegistry) {
    this.registry = registry;
  }

  cancel(): void {
    this.cancelled = true;
    const handler: AiProtocolHandler | null = this.activeHandler;
    if (handler !== null) {
      handler.cancel();
    }
  }

  isCancelled(): boolean {
    return this.cancelled;
  }

  /**
   * 上游 buildRequest：system 提示 + 历史消息 + 本次用户输入；阅读上下文拼进 system。
   * history 是已选中的历史（上游 lastMessages），由调用方按 isSelected 过滤后传入。
   */
  buildRequest(model: AiModelConfig, userContent: string, history: AiMessage[],
    reasoningLevel: string, conversationId: string | null, bookName: string | null,
    chapterTitle: string | null, tools: AiToolDefinition[] = []): AiGenerateRequest {
    const messages: AiMessage[] = [];
    messages.push(new AiMessage(AiMessageRole.SYSTEM, this.systemPrompt(bookName, chapterTitle)));
    for (const entry of history) {
      if (entry.role === AiMessageRole.SYSTEM) {
        continue;
      }
      if (entry.content.trim().length === 0) {
        continue;
      }
      messages.push(new AiMessage(entry.role, entry.content, entry.toolCalls, entry.toolCallId));
    }
    messages.push(new AiMessage(AiMessageRole.USER, userContent));
    const presetParams: AiGenerationParams = new AiGenerationParams(null, null, null, reasoningLevel);
    const merged: AiGenerationParams = presetParams.mergeWithFallback(model.defaultParams,
      model.maxOutputTokens, AiTaskType.CHAT);
    const toolContext: AiToolContext | null = bookName === null
      ? null : new AiToolContext(null, bookName, null, chapterTitle);
    return new AiGenerateRequest(model, messages, merged, tools, toolContext, conversationId, null);
  }

  /**
   * 流式生成：内部走 AiRetryUtils（网络错误/429/5xx 重试），增量回调给 UI。
   * 取消后不再回调；handler.cancel() 会 destroy 连接。
   */
  async generate(request: AiGenerateRequest, callback: AiChatStreamCallback): Promise<void> {
    this.cancelled = false;
    const handler: AiProtocolHandler = this.registry.handlerFor(request.model.provider.protocol);
    this.activeHandler = handler;
    const emit = (event: AiStreamEvent): void => {
      if (this.cancelled) {
        return;
      }
      if (event instanceof AiStreamEventContent) {
        const content: AiStreamEventContent = event as AiStreamEventContent;
        callback.onText(content.text);
        return;
      }
      if (event instanceof AiStreamEventReasoning) {
        const reasoning: AiStreamEventReasoning = event as AiStreamEventReasoning;
        callback.onReasoning(reasoning.text);
        return;
      }
      if (event instanceof AiStreamEventToolCallDelta) {
        const delta: AiStreamEventToolCallDelta = event as AiStreamEventToolCallDelta;
        callback.onToolCall(delta.id, delta.index, delta.name, delta.argumentsDelta);
      }
    };
    try {
      await AiRetryUtils.run(() => handler.stream(request, emit), 3, () => this.cancelled);
    } finally {
      this.activeHandler = null;
    }
  }

  /** 上游 buildAssistantParts：正文 + 思考 + 工具分片 -> partsJson */
  buildAssistantParts(text: string, reasoning: string, toolParts: AiToolPart[]): string {
    const parts: AiMessagePart[] = [];
    if (reasoning.trim().length > 0) {
      parts.push(new AiReasoningPart(reasoning));
    }
    if (text.trim().length > 0) {
      parts.push(new AiTextPart(text));
    }
    for (const tool of toolParts) {
      parts.push(tool);
    }
    return AiMessagePartJson.encode(parts);
  }

  /** 从历史消息里取第一条 user 内容（生成标题用） */
  static firstUserContent(messages: AiMessage[]): string {
    for (const message of messages) {
      if (message.role === AiMessageRole.USER && message.content.trim().length > 0) {
        return message.content.trim();
      }
    }
    return '';
  }

  /** 上游首轮生成标题的兜底：取用户首条内容前 20 字 */
  static titleFrom(content: string): string {
    const trimmed: string = content.trim();
    if (trimmed.length === 0) {
      return '新的对话';
    }
    return trimmed.length > 20 ? trimmed.substring(0, 20) : trimmed;
  }

  private systemPrompt(bookName: string | null, chapterTitle: string | null): string {
    if (bookName === null || bookName.trim().length === 0) {
      return CHAT_SYSTEM_PROMPT;
    }
    let prompt: string = CHAT_SYSTEM_PROMPT + '\n\nReading context: ' + bookName;
    if (chapterTitle !== null && chapterTitle.trim().length > 0) {
      prompt += ' / ' + chapterTitle;
    }
    return prompt;
  }
}
