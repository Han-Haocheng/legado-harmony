/**
 * AiChatGenerationAdapter —— AiGenerationPort 的首个真实实现（issue #571 批 4d）。
 *
 * 装配口径（复用 canonical，不复制生成/协议逻辑）：
 *  - 模型：AiProfileGateway.getTaskPreset(AiTaskType.CHAT) 取默认对话预设（与 ai.model.default 同源）；
 *    未配置或预设不可用（返回 null）时 fail-closed 抛可读错误，不返回假内容；
 *  - 历史：AiChatPort.listMessages(conversationId) 按 AiChatRequestInput.historyParts（消息 id，
 *    AiChatModel 语义）还原为 AiMessage[]；content 只取 partsJson 里的 text 分片拼接（空内容由
 *    AiChatGenerationUseCase.buildRequest 自行跳过）；
 *  - 请求组装 / 流式生成 / 取消 / partsJson 编码全部走 canonical AiChatGenerationUseCase
 *    （buildRequest / generate / buildAssistantParts / cancel）；协议分派走 canonical
 *    AiProviderRegistry + 三个 AiProtocolHandler（与 AiTextRepositoryImpl 同一组 handler）。
 *
 * 一个实例只服务一条活动生成：AiChatGenerationUseCase 内部有 cancelled / activeHandler 状态，
 * 多 run 并发时宿主必须每 run 新建一个实例（bridge 的 ai.chat.send 如此装配），否则 cancel 会互相影响。
 */
import { AiChatMessage } from '../../../data/entities/AiChatMessage';
import { AiProviderRegistry } from '../../../data/repository/ai/AiProviderRegistry';
import { OpenAiChatHandler } from '../../../data/repository/ai/OpenAiChatHandler';
import { OpenAiResponsesHandler } from '../../../data/repository/ai/OpenAiResponsesHandler';
import { AnthropicHandler } from '../../../data/repository/ai/AnthropicHandler';
import { AiProfileGateway } from '../AiProfileGateway';
import {
  AiChatDeltaListener, AiChatPort, AiChatRequestInput, AiGenerationPort
} from './AiChatPorts';
import {
  AiGenerateRequest, AiMessage, AiModelConfig, AiTaskPresetConfig, AiTaskType
} from '../../model/AiModels';
import {
  AiMessagePart, AiMessagePartJson, AiTextPart, AiToolPart
} from '../../model/AiMessageParts';
import { AiChatGenerationUseCase, AiChatStreamCallback } from '../../usecase/AiChatGenerationUseCase';

/** 工具调用增量归并槽（本端无工具运行时，仅收敛成展示分片，同 AiChatGenerationUseCase 文件头） */
class AiToolCallDeltaAccumulator {
  id: string = '';
  name: string = '';
  index: number | null = null;
  input: string = '';
}

/** AiChatStreamCallback 的收集器：累计正文/思考/工具调用，同时把增量转发给 AiChatDeltaListener */
class AiChatStreamCollector implements AiChatStreamCallback {
  private readonly listener: AiChatDeltaListener;
  private text: string = '';
  private reasoning: string = '';
  private readonly toolCalls: AiToolCallDeltaAccumulator[] = [];

  constructor(listener: AiChatDeltaListener) {
    this.listener = listener;
  }

  onText(delta: string): void {
    this.text += delta;
    this.listener.onText(delta);
  }

  onReasoning(delta: string): void {
    this.reasoning += delta;
    this.listener.onReasoning(delta);
  }

  onToolCall(id: string | null, index: number | null, name: string | null,
    argumentsDelta: string | null): void {
    const entry: AiToolCallDeltaAccumulator = this.entryFor(id, index);
    if (id !== null && id.length > 0) {
      entry.id = id;
    }
    if (name !== null && name.length > 0) {
      entry.name = name;
    }
    if (argumentsDelta !== null) {
      entry.input += argumentsDelta;
    }
    this.listener.onToolCall(id, name, argumentsDelta);
  }

  textValue(): string {
    return this.text;
  }

  reasoningValue(): string {
    return this.reasoning;
  }

  buildToolParts(): AiToolPart[] {
    const parts: AiToolPart[] = [];
    for (let i = 0; i < this.toolCalls.length; i++) {
      const entry: AiToolCallDeltaAccumulator = this.toolCalls[i];
      const callId: string = entry.id.length > 0 ? entry.id : 'tool-call-' + i.toString();
      const toolName: string = entry.name.length > 0 ? entry.name : 'tool';
      parts.push(new AiToolPart(callId, toolName, entry.input));
    }
    return parts;
  }

  /** 同一工具调用的增量归并：优先 id 精确匹配；id 尚未到达时按 index 认领空 id 槽；都没有则续最后一条 */
  private entryFor(id: string | null, index: number | null): AiToolCallDeltaAccumulator {
    if (id !== null && id.length > 0) {
      for (let i = 0; i < this.toolCalls.length; i++) {
        if (this.toolCalls[i].id === id) {
          return this.toolCalls[i];
        }
      }
      if (index !== null) {
        for (let i = 0; i < this.toolCalls.length; i++) {
          if (this.toolCalls[i].id.length === 0 && this.toolCalls[i].index === index) {
            return this.toolCalls[i];
          }
        }
      }
      for (let i = 0; i < this.toolCalls.length; i++) {
        if (this.toolCalls[i].id.length === 0) {
          this.toolCalls[i].index = index !== null ? index : this.toolCalls[i].index;
          return this.toolCalls[i];
        }
      }
      const created: AiToolCallDeltaAccumulator = new AiToolCallDeltaAccumulator();
      created.id = id;
      created.index = index;
      this.toolCalls.push(created);
      return created;
    }
    if (index !== null) {
      for (let i = 0; i < this.toolCalls.length; i++) {
        if (this.toolCalls[i].index === index) {
          return this.toolCalls[i];
        }
      }
      const created: AiToolCallDeltaAccumulator = new AiToolCallDeltaAccumulator();
      created.index = index;
      this.toolCalls.push(created);
      return created;
    }
    if (this.toolCalls.length > 0) {
      return this.toolCalls[this.toolCalls.length - 1];
    }
    const created: AiToolCallDeltaAccumulator = new AiToolCallDeltaAccumulator();
    this.toolCalls.push(created);
    return created;
  }
}

export class AiChatGenerationAdapter implements AiGenerationPort {
  private readonly chatPort: AiChatPort;
  private readonly profile: AiProfileGateway;
  private readonly useCase: AiChatGenerationUseCase;

  constructor(chatPort: AiChatPort, profile: AiProfileGateway) {
    this.chatPort = chatPort;
    this.profile = profile;
    this.useCase = new AiChatGenerationUseCase(new AiProviderRegistry([
      new OpenAiChatHandler(),
      new OpenAiResponsesHandler(),
      new AnthropicHandler()
    ]));
  }

  async generate(input: AiChatRequestInput, listener: AiChatDeltaListener): Promise<string> {
    const preset: AiTaskPresetConfig | null = await this.profile.getTaskPreset(AiTaskType.CHAT);
    if (preset === null) {
      throw new Error('还没有配置 AI 模型：请先在「AI 设置」里添加 provider 与模型');
    }
    const model: AiModelConfig = preset.model;
    const history: AiMessage[] = await this.buildHistory(input);
    const request: AiGenerateRequest = this.useCase.buildRequest(model, input.userContent, history,
      input.reasoningLevel, input.conversationId, input.bookName, input.chapterTitle);
    const collector: AiChatStreamCollector = new AiChatStreamCollector(listener);
    await this.useCase.generate(request, collector);
    return this.useCase.buildAssistantParts(collector.textValue(), collector.reasoningValue(),
      collector.buildToolParts());
  }

  cancel(): void {
    this.useCase.cancel();
  }

  private async buildHistory(input: AiChatRequestInput): Promise<AiMessage[]> {
    const history: AiMessage[] = [];
    if (input.historyParts.length === 0) {
      return history;
    }
    const messages: AiChatMessage[] = await this.chatPort.listMessages(input.conversationId);
    const byId: Map<string, AiChatMessage> = new Map<string, AiChatMessage>();
    for (let i = 0; i < messages.length; i++) {
      byId.set(messages[i].id, messages[i]);
    }
    for (let i = 0; i < input.historyParts.length; i++) {
      const found: AiChatMessage | undefined = byId.get(input.historyParts[i]);
      if (found === undefined) {
        continue;
      }
      history.push(new AiMessage(found.role, AiChatGenerationAdapter.textOfParts(found.partsJson)));
    }
    return history;
  }

  private static textOfParts(partsJson: string): string {
    const parts: AiMessagePart[] = AiMessagePartJson.decode(partsJson);
    let text: string = '';
    for (let i = 0; i < parts.length; i++) {
      const part: AiMessagePart = parts[i];
      if (part instanceof AiTextPart) {
        text += (part as AiTextPart).text;
      }
    }
    return text;
  }
}
