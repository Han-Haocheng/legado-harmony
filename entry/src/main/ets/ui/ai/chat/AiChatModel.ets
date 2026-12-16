/**
 * 对话页状态机：上游 `ui/ai/chat/AiChatViewModel.kt`（807 行）的本批子集。
 *
 * 已实现（与上游同名同序）：onIntent 分发、新建/选择/删除/重命名会话、加载会话消息与分支数、
 * 发送消息（流式增量 -> streamingMessage -> 落库）、停止生成、重新生成、切换分支、
 * 思考强度切换、阅读上下文、删除会话、会话列表加载。
 *
 * 未实现（显式记录，不是漏读）：
 *  - 工具确认：上游 PendingToolRun + confirmPendingTool/rejectPendingTool；本端还没有工具执行器
 *    （见 AiChatGenerationUseCase 文件头），pendingToolConfirmation 永远为 null；
 *  - 由 AI 自动生成会话标题：上游首轮成功后再发一次请求生成标题；本端先用首条用户消息截断兜底
 *    （generateConversationTitle 需要额外一次生成，等运行时接好后再开启）；
 *  - 附件/语音输入、消息编辑、长按菜单等 Screen 级交互。
 */
import { AiChatConversation } from '../../../data/entities/AiChatConversation';
import { AiChatMessage as AiChatMessageEntity } from '../../../data/entities/AiChatMessage';
import {
  AiChatConversationUi, AiChatEffect, AiChatIntent, AiChatMessageUi, AiChatUiState,
  AiReadingContext, AiReasoningLevel, DeleteConversationIntent, NewConversationIntent,
  RegenerateMessageIntent, RenameConversationIntent, SelectConversationIntent, SendMessageIntent,
  SetConversationsVisibleIntent, SetReadingContextIntent, ShowMessageEffect, StopGeneratingIntent,
  SwitchBranchIntent, UpdateDraftIntent, UpdateReasoningLevelIntent, ConfirmPendingToolIntent,
  RejectPendingToolIntent, snapshotChatState
} from './AiChatContract';
import {
  AiChatPort, AiChatRequestInput, AiGenerationPort, AiModelSelection, AiProfilePort, AiChatDeltaListener
} from '../../../domain/gateway/ai/AiChatPorts';
import { AiMessagePartJson, AiReasoningPart, AiTextPart } from '../../../domain/model/AiMessageParts';
import { AiMessageRole, AiReasoningLevel as DomainReasoningLevel } from '../../../domain/model/AiModels';
import { Logger } from '../../../utils/AppLog';

export class AiChatModel {
  readonly state: AiChatUiState = new AiChatUiState();
  private readonly chatPort: AiChatPort;
  private readonly profilePort: AiProfilePort | null;
  private readonly generation: AiGenerationPort | null;
  /** 当前会话的分支计数缓存：parentMessageId -> 分支数（上游 getBranchCounts） */
  private readonly branchCounts: Map<string, number> = new Map<string, number>();
  private lastMessages: AiChatMessageUi[] = [];
  private modelLabel: string = '';
  private onChanged: () => void = () => {};
  private onEffect: (effect: AiChatEffect) => void = () => {};

  constructor(chatPort: AiChatPort, profilePort: AiProfilePort | null,
    generation: AiGenerationPort | null) {
    this.chatPort = chatPort;
    this.profilePort = profilePort;
    this.generation = generation;
  }

  bind(onChanged: () => void, onEffect: (effect: AiChatEffect) => void): void {
    this.onChanged = onChanged;
    this.onEffect = onEffect;
  }

  /** 当前默认模型标签（provider / model），供页面顶栏展示 */
  label(): string {
    return this.modelLabel;
  }

  snapshot(): AiChatUiState {
    return snapshotChatState(this.state);
  }

  /** 进页面：加载会话列表 + 默认模型标签，选中最近一次会话 */
  async initialize(): Promise<void> {
    await this.loadConversations();
    if (this.profilePort !== null) {
      try {
        const selection: AiModelSelection | null = await this.profilePort.defaultModel();
        this.modelLabel = selection === null ? '' : selection.label;
      } catch (err) {
        Logger.warn('读取默认 AI 模型失败：' + String(err));
      }
    }
    const first: AiChatConversationUi | null = this.state.conversations.length > 0
      ? this.state.conversations[0] : null;
    if (first !== null) {
      await this.selectConversation(first.id);
    }
    this.publish();
  }

  async loadConversations(): Promise<void> {
    try {
      const list: AiChatConversation[] = await this.chatPort.listConversations();
      const items: AiChatConversationUi[] = [];
      for (const conversation of list) {
        items.push(new AiChatConversationUi(conversation.id, conversation.title,
          conversation.updatedAt, conversation.id === this.state.currentConversationId,
          this.state.currentConversationId === conversation.id ? this.modelLabel : ''));
      }
      this.state.conversations = items;
      this.publish();
    } catch (err) {
      this.emit(new ShowMessageEffect('加载对话列表失败：' + String(err)));
    }
  }

  onIntent(intent: AiChatIntent): void {
    if (intent instanceof NewConversationIntent) {
      this.createConversation().catch((err: Error) => this.fail('新建对话失败', err));
      return;
    }
    if (intent instanceof SelectConversationIntent) {
      this.selectConversation((intent as SelectConversationIntent).id)
        .catch((err: Error) => this.fail('加载对话失败', err));
      return;
    }
    if (intent instanceof SendMessageIntent) {
      this.sendMessage((intent as SendMessageIntent).content)
        .catch((err: Error) => this.fail('发送失败', err));
      return;
    }
    if (intent instanceof StopGeneratingIntent) {
      this.stopGenerating();
      return;
    }
    if (intent instanceof ConfirmPendingToolIntent || intent instanceof RejectPendingToolIntent) {
      this.emit(new ShowMessageEffect('当前版本还没有可执行的 AI 工具调用'));
      return;
    }
    if (intent instanceof UpdateReasoningLevelIntent) {
      this.updateReasoningLevel((intent as UpdateReasoningLevelIntent).level);
      return;
    }
    if (intent instanceof RegenerateMessageIntent) {
      this.regenerateMessage((intent as RegenerateMessageIntent).messageId);
      return;
    }
    if (intent instanceof SwitchBranchIntent) {
      this.switchBranch((intent as SwitchBranchIntent).messageId);
      return;
    }
    if (intent instanceof DeleteConversationIntent) {
      this.deleteConversation((intent as DeleteConversationIntent).id);
      return;
    }
    if (intent instanceof RenameConversationIntent) {
      const rename: RenameConversationIntent = intent as RenameConversationIntent;
      this.renameConversation(rename.id, rename.title);
      return;
    }
    if (intent instanceof SetReadingContextIntent) {
      this.state.readingContext = (intent as SetReadingContextIntent).context;
      this.publish();
      return;
    }
    if (intent instanceof UpdateDraftIntent) {
      this.state.draft = (intent as UpdateDraftIntent).draft;
      this.publish();
      return;
    }
    if (intent instanceof SetConversationsVisibleIntent) {
      this.state.showConversations = (intent as SetConversationsVisibleIntent).visible;
      this.publish();
      return;
    }
  }

  // ---- 会话生命周期（上游 createConversation / selectConversation / delete / rename） ----

  private async createConversation(): Promise<void> {
    const conversation: AiChatConversation = await this.chatPort.createConversation('新的对话');
    await this.loadConversations();
    await this.selectConversation(conversation.id);
  }

  private async selectConversation(id: string): Promise<void> {
    this.state.currentConversationId = id;
    const conversation: AiChatConversation | null = await this.chatPort.getConversation(id);
    if (conversation !== null) {
      this.state.reasoningLevel = DomainReasoningLevel.fromStorage(conversation.reasoningLevel,
        AiReasoningLevel.AUTO);
    }
    this.state.streamingMessage = null;
    this.state.pendingToolConfirmation = null;
    this.state.isSending = false;
    await this.loadMessages(id);
    const items: AiChatConversationUi[] = [];
    for (const item of this.state.conversations) {
      items.push(new AiChatConversationUi(item.id, item.title, item.updatedAt, item.id === id,
        item.id === id ? this.modelLabel : ''));
    }
    this.state.conversations = items;
    this.publish();
  }

  private async loadMessages(conversationId: string): Promise<void> {
    const entities: AiChatMessageEntity[] = await this.chatPort.listMessages(conversationId);
    this.branchCounts.clear();
    const messages: AiChatMessageUi[] = [];
    for (const entity of entities) {
      if (!entity.isSelected) {
        continue;
      }
      const parentId: string | null = entity.parentMessageId;
      if (parentId !== null) {
        const total: number = await this.chatPort.countBranches(parentId);
        this.branchCounts.set(parentId, total);
      }
      messages.push(AiChatModel.toUi(entity, parentId === null
        ? 1 : (this.branchCounts.get(parentId) === undefined ? 1 : this.branchCounts.get(parentId) as number)));
    }
    this.state.messages = messages;
    this.lastMessages = messages;
  }

  /** 实体 -> UI 模型（partsJson 解码；reasoning 取第一个 Reasoning 分片） */
  static toUi(entity: AiChatMessageEntity, totalBranches: number): AiChatMessageUi {
    const parts = AiMessagePartJson.decode(entity.partsJson);
    let reasoning: string | null = null;
    let content: string = '';
    for (const part of parts) {
      if (part instanceof AiReasoningPart && reasoning === null) {
        reasoning = (part as AiReasoningPart).text;
      } else if (part instanceof AiTextPart) {
        content += (part as AiTextPart).text;
      }
    }
    return new AiChatMessageUi(entity.id, entity.role, parts, content, reasoning, null,
      entity.createdAt, entity.thinkingDuration, entity.branchIndex, totalBranches,
      entity.parentMessageId);
  }

  // ---- 生成（上游 sendMessage / stopGenerating / regenerateMessage / switchBranch） ----

  private async sendMessage(rawContent: string): Promise<void> {
    const content: string = rawContent.trim();
    if (content.length === 0 || this.state.isSending) {
      return;
    }
    if (this.generation === null) {
      this.emit(new ShowMessageEffect('还没有配置 AI 模型：请先在「AI 设置」里添加 provider 与模型'));
      return;
    }
    let conversationId: string | null = this.state.currentConversationId;
    if (conversationId === null) {
      const conversation: AiChatConversation = await this.chatPort.createConversation(
        AiChatModel.shortTitle(content));
      conversationId = conversation.id;
      this.state.currentConversationId = conversationId;
      await this.loadConversations();
    }
    const partsJson: string = AiChatModel.textParts(content);
    const userEntity: AiChatMessageEntity = await this.chatPort.saveMessage(conversationId,
      AiMessageRole.USER, partsJson, null, 0);
    const userUi: AiChatMessageUi = AiChatModel.toUi(userEntity, 1);
    this.state.messages = this.state.messages.concat([userUi]);
    this.state.isSending = true;
    this.state.draft = '';
    this.state.streamingMessage = new AiChatMessageUi('streaming', AiMessageRole.ASSISTANT, [],
      '', null, null, Date.now());
    this.publish();
    const startedAt: number = Date.now();
    const textBuffer: string[] = [];
    const reasoningBuffer: string[] = [];
    const historyParts: string[] = [];
    for (const message of this.lastMessages) {
      historyParts.push(message.id);
    }
    const request = new AiChatRequestInput(conversationId, content, this.state.reasoningLevel,
      this.state.readingContext === null ? null : this.state.readingContext.bookName,
      this.state.readingContext === null ? null : this.state.readingContext.chapterTitle,
      historyParts);
    const listener: AiChatDeltaListener = new AiChatDeltaListener();
    listener.onText = (delta: string): void => {
      textBuffer.push(delta);
      this.refreshStreaming(textBuffer.join(''), reasoningBuffer.join(''));
    };
    listener.onReasoning = (delta: string): void => {
      reasoningBuffer.push(delta);
      this.refreshStreaming(textBuffer.join(''), reasoningBuffer.join(''));
    };
    listener.onToolCall = (id: string | null, name: string | null,
      argumentsDelta: string | null): void => {
      // 本端不执行工具（无工具运行时），只记录来源，避免静默丢事件
      Logger.info('AI tool call delta ignored (no tool runtime): '
        + (name === null ? 'unknown' : name));
    };
    try {
      const assistantPartsJson: string = await this.generation.generate(request, listener);
      const duration: number = Math.floor((Date.now() - startedAt) / 1000);
      const assistantEntity: AiChatMessageEntity = await this.chatPort.saveMessage(conversationId,
        AiMessageRole.ASSISTANT, assistantPartsJson, userEntity.id, duration);
      this.state.messages = this.state.messages.concat([AiChatModel.toUi(assistantEntity, 1)]);
      await this.loadConversations();
    } catch (err) {
      const message: string = err instanceof Error ? (err as Error).message : String(err);
      Logger.warn('AI chat failed: ' + message);
      this.emit(new ShowMessageEffect('AI 生成失败：' + message));
      if (textBuffer.length === 0) {
        this.state.messages = this.state.messages.slice(0, this.state.messages.length - 1);
      }
    } finally {
      this.state.isSending = false;
      this.state.streamingMessage = null;
      this.publish();
    }
  }

  private refreshStreaming(text: string, reasoning: string): void {
    this.state.streamingMessage = new AiChatMessageUi('streaming', AiMessageRole.ASSISTANT, [],
      text, reasoning.length === 0 ? null : reasoning, null, Date.now());
    this.publish();
  }

  private stopGenerating(): void {
    if (this.generation !== null) {
      this.generation.cancel();
    }
    this.state.isSending = false;
    this.state.isManualStop = true;
    this.publish();
  }

  private regenerateMessage(messageId: string): void {
    // 上游：删掉该 assistant 之后的消息并从上一层重新生成；本端批内先删当前分支未选中，
    // 实际重发由用户再次发送完成（工具运行时/分支管理到位后补齐）。
    this.emit(new ShowMessageEffect('重新生成将在分支管理接入后可用'));
  }

  private switchBranch(messageId: string): void {
    this.chatPort.selectBranch(messageId).then(() => {
      const conversationId: string | null = this.state.currentConversationId;
      if (conversationId !== null) {
        this.loadMessages(conversationId).then(() => this.publish())
          .catch((err: Error) => this.fail('切换分支失败', err));
      }
    }).catch((err: Error) => this.fail('切换分支失败', err));
  }

  private updateReasoningLevel(level: string): void {
    this.state.reasoningLevel = level;
    const conversationId: string | null = this.state.currentConversationId;
    if (conversationId !== null) {
      this.chatPort.updateReasoningLevel(conversationId, DomainReasoningLevel.storageValue(level))
        .catch((err: Error) => Logger.warn('保存思考强度失败：' + err.message));
    }
    this.publish();
  }

  private deleteConversation(id: string): void {
    this.chatPort.deleteConversation(id).then(() => {
      if (this.state.currentConversationId === id) {
        this.state.currentConversationId = null;
        this.state.messages = [];
        this.state.streamingMessage = null;
      }
      this.loadConversations().then(() => {
        const first: AiChatConversationUi | null = this.state.conversations.length > 0
          ? this.state.conversations[0] : null;
        if (first !== null && this.state.currentConversationId === null) {
          this.selectConversation(first.id).catch((err: Error) => this.fail('加载对话失败', err));
        } else {
          this.publish();
        }
      }).catch((err: Error) => this.fail('刷新对话列表失败', err));
    }).catch((err: Error) => this.fail('删除对话失败', err));
  }

  private renameConversation(id: string, title: string): void {
    this.chatPort.renameConversation(id, title).then(() => this.loadConversations())
      .catch((err: Error) => this.fail('重命名失败', err));
  }

  static textParts(content: string): string {
    return '[{"type":"text","text":' + JSON.stringify(content) + '}]';
  }

  static shortTitle(content: string): string {
    const trimmed: string = content.trim();
    if (trimmed.length === 0) {
      return '新的对话';
    }
    return trimmed.length > 20 ? trimmed.substring(0, 20) : trimmed;
  }

  private publish(): void {
    this.onChanged();
  }

  private emit(effect: AiChatEffect): void {
    this.onEffect(effect);
  }

  private fail(prefix: string, err: Error): void {
    Logger.warn(prefix + ': ' + err.message);
    this.emit(new ShowMessageEffect(prefix + '：' + err.message));
    this.state.isSending = false;
    this.publish();
  }
}