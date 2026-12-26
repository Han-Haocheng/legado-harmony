/**
 * 对话页端口：UI 对数据层与生成链路的唯一依赖面。
 *
 * 为什么要端口：数据层的 AiChatDao / AiProfileDao 由 agent-10 提供（Lead 2026-11-21 裁决），
 * AI 运行时在本端 data/repository/ai 下但需要宿主装配 provider/model/preset 配置。
 * UI 只认这三个接口，宿主注入实现即可；探针/预览可注入内存实现。
 *
 * 类型直接用现有实体（AiChatConversation / AiChatMessage / AiProviderProfile / AiModelProfile），
 * 避免再抄一层 DTO。
 */
import { AiChatConversation } from '../../../data/entities/AiChatConversation';
import { AiChatMessage as AiChatMessageEntity } from '../../../data/entities/AiChatMessage';
import { AiProviderProfile } from '../../../data/entities/AiProviderProfile';
import { AiModelProfile } from '../../../data/entities/AiModelProfile';

/** 会话与消息的存取（上游 AiChatGateway 的本批子集） */
export interface AiChatPort {
  listConversations(): Promise<AiChatConversation[]>;

  getConversation(id: string): Promise<AiChatConversation | null>;

  createConversation(title: string): Promise<AiChatConversation>;

  deleteConversation(id: string): Promise<void>;

  renameConversation(id: string, title: string): Promise<void>;

  updateReasoningLevel(id: string, level: string): Promise<void>;

  /** 按 createdAt 升序的会话消息（上游 observeMessages） */
  listMessages(conversationId: string): Promise<AiChatMessageEntity[]>;

  /** 保存一条消息；parts 是 partsJson 字符串（由 AiMessagePartJson.encode 生成） */
  saveMessage(conversationId: string, role: string, partsJson: string,
    parentMessageId: string | null, thinkingDuration: number): Promise<AiChatMessageEntity>;

  /** 切换同一 parent 下的分支（上游 selectBranch） */
  selectBranch(messageId: string): Promise<void>;

  countBranches(parentMessageId: string): Promise<number>;
}

/** provider / model 配置读取（上游 AiProfileGateway 的本批子集） */
export interface AiProfilePort {
  listProviders(): Promise<AiProviderProfile[]>;

  listModels(providerId: string): Promise<AiModelProfile[]>;

  /** 默认对话模型（上游 getTaskPreset(CHAT).model）：没有配置时返回 null */
  defaultModel(): Promise<AiModelSelection | null>;
}

/** 生效的 provider+model 组合 */
export class AiModelSelection {
  readonly provider: AiProviderProfile;
  readonly model: AiModelProfile;
  readonly label: string;

  constructor(provider: AiProviderProfile, model: AiModelProfile) {
    this.provider = provider;
    this.model = model;
    this.label = provider.name.length > 0
      ? provider.name + ' / ' + model.displayName : model.displayName;
  }
}

/**
 * 生成增量回调（上游 collectStream 的 UI 侧投影）。
 *
 * 用函数字段而不是接口方法：ArkTS 严格模式不允许对象字面量实现带方法的接口，
 * 宿主/模型 `new AiChatDeltaListener()` 后按需赋值。
 */
export class AiChatDeltaListener {
  onText: (delta: string) => void = () => {};

  onReasoning: (delta: string) => void = () => {};

  /** 工具调用增量（本端只做展示，不执行，见 AiChatGenerationUseCase 文件头） */
  onToolCall: (id: string | null, name: string | null, argumentsDelta: string | null) => void
    = () => {};
}

/** 一次生成请求（UI 只填这几个字段；其余由运行时组装） */
export class AiChatRequestInput {
  readonly conversationId: string;
  readonly userContent: string;
  readonly reasoningLevel: string;
  readonly bookName: string | null;
  readonly chapterTitle: string | null;
  readonly historyParts: string[];

  constructor(conversationId: string, userContent: string, reasoningLevel: string,
    bookName: string | null, chapterTitle: string | null, historyParts: string[]) {
    this.conversationId = conversationId;
    this.userContent = userContent;
    this.reasoningLevel = reasoningLevel;
    this.bookName = bookName;
    this.chapterTitle = chapterTitle;
    this.historyParts = historyParts;
  }
}

/** 生成链路（宿主用 AiChatGenerationUseCase + AiProviderRegistry 实现） */
export interface AiGenerationPort {
  /** 流式生成；结束时返回 assistant 的 partsJson（正文+思考+工具分片） */
  generate(input: AiChatRequestInput, listener: AiChatDeltaListener): Promise<string>;

  /** 取消（映射到 handler.cancel -> SseCall.destroy） */
  cancel(): void;
}
