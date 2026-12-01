import {
  AiGenerateRequest,
  AiMessage,
  AiMessageRole,
  AiToolCall,
  AiToolContext,
  AiToolDefinition,
  AiToolResult,
} from '../model/AiModels';
import {
  AiStreamEvent,
  AiStreamEventContent,
  AiStreamEventReasoning,
  AiStreamEventToolCallDelta,
  AiStreamListener,
  AiTextGateway,
} from '../gateway/AiTextGateway';
import { AiToolGateway } from '../gateway/AiToolGateway';

/**
 * 上游 domain/usecase/AiToolAwareGenerationUseCase.kt（116 行）的 1:1 落地。
 *
 * 「带工具的生成」外壳：第一轮把当前书的上下文与**只读工具**塞进请求，边收流边累积工具调用；
 * 一轮结束若没有待执行的工具调用就收尾，否则执行工具 → 把「assistant 的工具调用消息 + 每条 tool 结果」
 * 追加进 messages 再来一轮，直到模型不再要工具。
 *
 * TODO(接入)：
 *  1. 上游 `ToolTraceBuilder`（beginResponse/append/pendingToolCalls）在产品的
 *     AiChatGenerationUseCase.ets 里是**另一个** ToolTraceBuilder（addToolCall/addToolResult/toJson，给对话用），
 *     语义不同 → 本文件内联 ToolCallAccumulator 承接这三件事（累积 delta、按 index 归并、给出待执行调用）；
 *  2. 上游 `AiToolResult.content.truncateToolOutput()` 未移植（截断阈值/后缀未知）→ ToolOutputTruncator 端口，
 *     不自己编阈值；
 *  3. 上游工具结果消息带 `name = result.name`，产品 AiMessage 只有 (role, content, toolCalls, toolCallId, reasoning)
 *     没有 name 字段 → 先不传（差异登记，等 AiMessage 补字段）；
 *  4. 上游 `AiGenerateRequest.copy(messages=..., tools=...)` → 本文件 withMessages/withTools 静态助手；
 *  5. `Flow<AiStreamEvent>` → 回调式（onEvent），`suspend` → `async`。
 */
export const CACHE_PROMPT_VERSION: string = 'tool-aware-generation-v1';

const TOOL_CONTEXT_MESSAGE: AiMessage = new AiMessage(AiMessageRole.SYSTEM,
  'Read-only local book tools are available. Use them when needed to inspect the current book, list chapters,'
  + ' search cached chapter text by character or plot keyword, read cached neighboring chapters for continuity,'
  + ' or look up saved character profiles, relationships, world-book entries, and outlines. Use tools silently;'
  + ' the final response must still follow the original task output format.');

export interface ToolOutputTruncator {
  /** 上游 AiToolResult.content.truncateToolOutput() */
  truncate(content: string): string;
}

/** 上游 ToolTraceBuilder 在本用例里的那部分语义（见文件头 TODO 1） */
class ToolCallAccumulator {
  private readonly ids: Map<number, string> = new Map<number, string>();
  private readonly names: Map<number, string> = new Map<number, string>();
  private readonly argumentsJson: Map<number, string> = new Map<number, string>();

  append(event: AiStreamEventToolCallDelta): void {
    const index: number = event.index === null ? -1 : event.index;
    if (index < 0) {
      return;
    }
    if (event.id !== null && event.id.length > 0) {
      this.ids.set(index, event.id);
    }
    if (event.name !== null && event.name.length > 0) {
      this.names.set(index, event.name);
    }
    const previous: string = this.argumentsJson.get(index) ?? '';
    const delta: string = event.argumentsDelta === null ? '' : event.argumentsDelta;
    this.argumentsJson.set(index, previous + delta);
  }

  pendingToolCalls(): AiToolCall[] {
    const indices: number[] = Array.from(this.names.keys());
    indices.sort((left: number, right: number): number => left - right);
    const calls: AiToolCall[] = [];
    for (const index of indices) {
      const name: string | undefined = this.names.get(index);
      if (name === undefined) {
        continue;
      }
      calls.push(new AiToolCall(this.ids.get(index) ?? '', name, this.argumentsJson.get(index) ?? ''));
    }
    return calls;
  }
}

export class AiToolAwareGenerationUseCase {
  private readonly aiTextGateway: AiTextGateway;
  private readonly aiToolGateway: AiToolGateway;
  private readonly truncator: ToolOutputTruncator;

  constructor(aiTextGateway: AiTextGateway, aiToolGateway: AiToolGateway, truncator: ToolOutputTruncator) {
    this.aiTextGateway = aiTextGateway;
    this.aiToolGateway = aiToolGateway;
    this.truncator = truncator;
  }

  async generate(request: AiGenerateRequest): Promise<string> {
    let output: string = '';
    await this.generateStream(request, (event: AiStreamEvent): void => {
      if (event instanceof AiStreamEventContent) {
        const content: AiStreamEventContent = event as AiStreamEventContent;
        output += content.text;
      }
    });
    const trimmed: string = output.trim();
    if (trimmed.length === 0) {
      throw new Error('AI returned empty text');
    }
    return trimmed;
  }

  async generateStream(request: AiGenerateRequest,
    onEvent: (event: AiStreamEvent) => void): Promise<void> {
    let currentRequest: AiGenerateRequest = await this.withReadOnlyTools(request);
    while (true) {
      const toolTrace: ToolCallAccumulator = new ToolCallAccumulator();
      let roundContent: string = '';
      const listener: AiStreamListener = new AiStreamListener();
      listener.onEvent = (event: AiStreamEvent): void => {
        if (event instanceof AiStreamEventContent) {
          const content: AiStreamEventContent = event as AiStreamEventContent;
          roundContent += content.text;
          onEvent(event);
        } else if (event instanceof AiStreamEventReasoning) {
          onEvent(event);
        } else if (event instanceof AiStreamEventToolCallDelta) {
          const delta: AiStreamEventToolCallDelta = event as AiStreamEventToolCallDelta;
          toolTrace.append(delta);
          onEvent(event);
        }
      };
      await this.aiTextGateway.generateStream(currentRequest, listener);

      const toolCalls: AiToolCall[] = toolTrace.pendingToolCalls();
      if (toolCalls.length === 0) {
        return;
      }
      const toolResultMessages: AiMessage[] = [];
      for (const toolCall of toolCalls) {
        const result: AiToolResult = await this.aiToolGateway.execute(toolCall);
        toolResultMessages.push(new AiMessage(AiMessageRole.TOOL,
          this.truncator.truncate(result.content), [], result.callId));
      }
      const messages: AiMessage[] = currentRequest.messages.slice();
      messages.push(new AiMessage(AiMessageRole.ASSISTANT, roundContent, toolCalls));
      for (const message of toolResultMessages) {
        messages.push(message);
      }
      currentRequest = AiToolAwareGenerationUseCase.withMessages(currentRequest, messages);
    }
  }

  /** 上游 withReadOnlyTools：去掉需要确认的工具，并把当前书上下文放在消息最前。 */
  private async withReadOnlyTools(request: AiGenerateRequest): Promise<AiGenerateRequest> {
    const available: AiToolDefinition[] = await this.aiToolGateway.availableTools();
    const readOnlyTools: AiToolDefinition[] = [];
    for (const tool of available) {
      if (!(await this.aiToolGateway.requiresConfirmation(tool.name))) {
        readOnlyTools.push(tool);
      }
    }
    if (readOnlyTools.length === 0) {
      return request;
    }
    const messages: AiMessage[] = [TOOL_CONTEXT_MESSAGE];
    const contextMessage: AiMessage | null =
      AiToolAwareGenerationUseCase.toMessage(request.toolContext);
    if (contextMessage !== null) {
      messages.push(contextMessage);
    }
    for (const message of request.messages) {
      messages.push(message);
    }
    return AiToolAwareGenerationUseCase.withMessagesAndTools(request, messages, readOnlyTools);
  }

  /** 上游 AiToolContext.toMessage()：把书上下文渲染成一条 system 消息，全空则不出消息。 */
  private static toMessage(context: AiToolContext | null): AiMessage | null {
    if (context === null) {
      return null;
    }
    const lines: string[] = [];
    if (context.bookUrl !== null && context.bookUrl.trim().length > 0) {
      lines.push('bookUrl: ' + context.bookUrl);
    }
    if (context.bookName !== null && context.bookName.trim().length > 0) {
      lines.push('bookName: ' + context.bookName);
    }
    if (context.chapterIndex !== null) {
      lines.push('chapterIndex: ' + context.chapterIndex);
    }
    if (context.chapterTitle !== null && context.chapterTitle.trim().length > 0) {
      lines.push('chapterTitle: ' + context.chapterTitle);
    }
    if (lines.length === 0) {
      return null;
    }
    return new AiMessage(AiMessageRole.SYSTEM,
      'Current local book context for read-only tools:\n' + lines.join('\n')
      + '\nWhen calling book tools, prefer these exact identifiers unless the user explicitly asks for another book.');
  }

  private static withMessages(request: AiGenerateRequest, messages: AiMessage[]): AiGenerateRequest {
    return new AiGenerateRequest(request.model, messages, request.params, request.tools,
      request.toolContext, request.sessionId, request.timeoutMillis);
  }

  private static withMessagesAndTools(request: AiGenerateRequest, messages: AiMessage[],
    tools: AiToolDefinition[]): AiGenerateRequest {
    return new AiGenerateRequest(request.model, messages, request.params, tools,
      request.toolContext, request.sessionId, request.timeoutMillis);
  }
}
