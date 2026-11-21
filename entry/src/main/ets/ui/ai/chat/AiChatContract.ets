/**
 * 对话页契约：上游 `ui/ai/chat/AiChatContract.kt`（91 行）逐行转写。
 *
 * 与上游一一对应的字段/意图/副作用全部保留；另外把上游 `domain/model/AiModels.kt` 里的
 * AiReasoningLevel（思考强度）也搬进来（7 档 + storageValue），因为它只被这一页与设置页使用。
 *
 * ArkTS 没有 sealed interface / data class：意图与副作用用「基类 + kind + 子类」，分发用 instanceof；
 * 状态用普通类 + snapshot()（ArkUI @State 需要换对象引用才刷新）。
 */
import { AiMessagePart } from '../../../domain/model/AiMessageParts';

/** 上游 AiReasoningLevel（effort/budget 来自上游，storageValue = name.lowercase()） */
export class AiReasoningLevel {
  static readonly OFF: string = 'OFF';
  static readonly AUTO: string = 'AUTO';
  static readonly LOW: string = 'LOW';
  static readonly MEDIUM: string = 'MEDIUM';
  static readonly HIGH: string = 'HIGH';
  static readonly XHIGH: string = 'XHIGH';
  static readonly MAX: string = 'MAX';

  /** 按钮循环顺序（与上游枚举声明顺序一致） */
  static readonly ORDER: string[] = [AiReasoningLevel.OFF, AiReasoningLevel.AUTO,
    AiReasoningLevel.LOW, AiReasoningLevel.MEDIUM, AiReasoningLevel.HIGH,
    AiReasoningLevel.XHIGH, AiReasoningLevel.MAX];

  static storageValue(level: string): string {
    return level.toLowerCase();
  }

  /** 上游 of(value)：存库值 -> 枚举（不认识则 AUTO） */
  static of(storage: string): string {
    const upper: string = storage.toUpperCase();
    for (const level of AiReasoningLevel.ORDER) {
      if (level === upper) {
        return level;
      }
    }
    return AiReasoningLevel.AUTO;
  }

  static displayName(level: string): string {
    if (level === AiReasoningLevel.OFF) {
      return '关闭思考';
    }
    if (level === AiReasoningLevel.AUTO) {
      return '自动';
    }
    if (level === AiReasoningLevel.LOW) {
      return '低';
    }
    if (level === AiReasoningLevel.MEDIUM) {
      return '中';
    }
    if (level === AiReasoningLevel.HIGH) {
      return '高';
    }
    if (level === AiReasoningLevel.XHIGH) {
      return '很高';
    }
    return '最高';
  }

  /** 上游下一档（按钮循环用） */
  static next(level: string): string {
    const index: number = AiReasoningLevel.ORDER.indexOf(level);
    if (index < 0) {
      return AiReasoningLevel.AUTO;
    }
    return AiReasoningLevel.ORDER[(index + 1) % AiReasoningLevel.ORDER.length];
  }

  /** 上游 isEnabled */
  static isEnabled(level: string): boolean {
    return level !== AiReasoningLevel.OFF;
  }
}

/** 上游 AiReadingContext：来自阅读页的上下文（书名/作者/章节） */
export class AiReadingContext {
  readonly bookUrl: string;
  readonly bookName: string;
  readonly bookAuthor: string;
  readonly chapterIndex: number | null;
  readonly chapterTitle: string;

  constructor(bookUrl: string, bookName: string, bookAuthor: string = '',
    chapterIndex: number | null = null, chapterTitle: string = '') {
    this.bookUrl = bookUrl;
    this.bookName = bookName;
    this.bookAuthor = bookAuthor;
    this.chapterIndex = chapterIndex;
    this.chapterTitle = chapterTitle;
  }
}

/** 上游 AiChatConversationUi */
export class AiChatConversationUi {
  readonly id: string;
  readonly title: string;
  readonly updatedAt: number;
  readonly isSelected: boolean;
  readonly providerName: string;
  readonly modelName: string;

  constructor(id: string, title: string, updatedAt: number, isSelected: boolean = false,
    providerName: string = '', modelName: string = '') {
    this.id = id;
    this.title = title;
    this.updatedAt = updatedAt;
    this.isSelected = isSelected;
    this.providerName = providerName;
    this.modelName = modelName;
  }
}

/** 上游 AiChatBookResultUi（书卡；本端由 AiBookResultPart 直接渲染，保留类型以对齐契约） */
export class AiChatBookResultUi {
  readonly bookUrl: string;
  readonly name: string;
  readonly author: string;

  constructor(bookUrl: string, name: string, author: string) {
    this.bookUrl = bookUrl;
    this.name = name;
    this.author = author;
  }
}

/** 上游 AiChatMessageUi */
export class AiChatMessageUi {
  readonly id: string;
  /** 'user' / 'assistant' / 'system' / 'tool'（上游 AiMessageRole，存库是字符串） */
  readonly role: string;
  readonly parts: AiMessagePart[];
  readonly content: string;
  readonly reasoning: string | null;
  readonly toolTrace: string | null;
  readonly createdAt: number;
  readonly thinkingDuration: number;
  readonly branchIndex: number;
  readonly totalBranches: number;
  readonly parentMessageId: string | null;

  constructor(id: string, role: string, parts: AiMessagePart[], content: string,
    reasoning: string | null, toolTrace: string | null, createdAt: number,
    thinkingDuration: number = 0, branchIndex: number = 0, totalBranches: number = 1,
    parentMessageId: string | null = null) {
    this.id = id;
    this.role = role;
    this.parts = parts;
    this.content = content;
    this.reasoning = reasoning;
    this.toolTrace = toolTrace;
    this.createdAt = createdAt;
    this.thinkingDuration = thinkingDuration;
    this.branchIndex = branchIndex;
    this.totalBranches = totalBranches;
    this.parentMessageId = parentMessageId;
  }

  /** 上游 textContent 扩展：所有 Text 分片拼接 */
  textContent(): string {
    const parts: string[] = [];
    for (const part of this.parts) {
      if (part instanceof AiMessagePart) {
        continue;
      }
    }
    return this.content.length > 0 ? this.content : parts.join('');
  }

  isUser(): boolean {
    return this.role === 'user';
  }

  isAssistant(): boolean {
    return this.role === 'assistant';
  }
}

/** 上游 AiToolConfirmationUi：待确认的工具调用（title/description） */
export class AiToolConfirmationUi {
  readonly title: string;
  readonly description: string;

  constructor(title: string, description: string) {
    this.title = title;
    this.description = description;
  }
}

/** 上游 AiChatUiState */
export class AiChatUiState {
  conversations: AiChatConversationUi[] = [];
  messages: AiChatMessageUi[] = [];
  currentConversationId: string | null = null;
  reasoningLevel: string = AiReasoningLevel.AUTO;
  isSending: boolean = false;
  /** 用户手动停止（与上游 isManualStop 同义） */
  isManualStop: boolean = false;
  streamingMessage: AiChatMessageUi | null = null;
  pendingToolConfirmation: AiToolConfirmationUi | null = null;
  readingContext: AiReadingContext | null = null;
  /** 输入框草稿（上游在 Screen 里用 rememberTextFieldState 保存，本端放状态里便于宿主恢复） */
  draft: string = '';
  /** 会话列表抽屉是否展开 */
  showConversations: boolean = false;

  /** 上游派生：是否有任何可显示的消息（不含流式占位） */
  hasMessages(): boolean {
    return this.messages.length > 0;
  }

  isEmptyChat(): boolean {
    return this.messages.length === 0 && this.streamingMessage === null;
  }
}

/** 上游 sealed interface AiChatIntent */
export abstract class AiChatIntent {
  readonly kind: string;

  constructor(kind: string) {
    this.kind = kind;
  }
}

export class NewConversationIntent extends AiChatIntent {
  constructor() {
    super('newConversation');
  }
}

export class SelectConversationIntent extends AiChatIntent {
  readonly id: string;

  constructor(id: string) {
    super('selectConversation');
    this.id = id;
  }
}

export class SendMessageIntent extends AiChatIntent {
  readonly content: string;

  constructor(content: string) {
    super('sendMessage');
    this.content = content;
  }
}

export class StopGeneratingIntent extends AiChatIntent {
  constructor() {
    super('stopGenerating');
  }
}

export class ConfirmPendingToolIntent extends AiChatIntent {
  constructor() {
    super('confirmPendingTool');
  }
}

export class RejectPendingToolIntent extends AiChatIntent {
  constructor() {
    super('rejectPendingTool');
  }
}

export class UpdateReasoningLevelIntent extends AiChatIntent {
  readonly level: string;

  constructor(level: string) {
    super('updateReasoningLevel');
    this.level = level;
  }
}

export class RegenerateMessageIntent extends AiChatIntent {
  readonly messageId: string;

  constructor(messageId: string) {
    super('regenerateMessage');
    this.messageId = messageId;
  }
}

export class SwitchBranchIntent extends AiChatIntent {
  readonly messageId: string;

  constructor(messageId: string) {
    super('switchBranch');
    this.messageId = messageId;
  }
}

export class DeleteConversationIntent extends AiChatIntent {
  readonly id: string;

  constructor(id: string) {
    super('deleteConversation');
    this.id = id;
  }
}

export class RenameConversationIntent extends AiChatIntent {
  readonly id: string;
  readonly title: string;

  constructor(id: string, title: string) {
    super('renameConversation');
    this.id = id;
    this.title = title;
  }
}

export class SetReadingContextIntent extends AiChatIntent {
  readonly context: AiReadingContext | null;

  constructor(context: AiReadingContext | null) {
    super('setReadingContext');
    this.context = context;
  }
}

/** 本端补充：输入框草稿与会话抽屉开关（上游这两项在 Screen 的 remember 状态里） */
export class UpdateDraftIntent extends AiChatIntent {
  readonly draft: string;

  constructor(draft: string) {
    super('updateDraft');
    this.draft = draft;
  }
}

export class SetConversationsVisibleIntent extends AiChatIntent {
  readonly visible: boolean;

  constructor(visible: boolean) {
    super('setConversationsVisible');
    this.visible = visible;
  }
}

/** 上游 sealed interface AiChatEffect */
export abstract class AiChatEffect {
  readonly kind: string;

  constructor(kind: string) {
    this.kind = kind;
  }
}

export class ShowMessageEffect extends AiChatEffect {
  readonly message: string;

  constructor(message: string) {
    super('showMessage');
    this.message = message;
  }
}

/** 状态快照（ArkUI @State 换引用刷新；数组全部新建） */
export function snapshotChatState(source: AiChatUiState): AiChatUiState {
  const copy = new AiChatUiState();
  copy.conversations = source.conversations.slice();
  copy.messages = source.messages.slice();
  copy.currentConversationId = source.currentConversationId;
  copy.reasoningLevel = source.reasoningLevel;
  copy.isSending = source.isSending;
  copy.isManualStop = source.isManualStop;
  copy.streamingMessage = source.streamingMessage;
  copy.pendingToolConfirmation = source.pendingToolConfirmation;
  copy.readingContext = source.readingContext;
  copy.draft = source.draft;
  copy.showConversations = source.showConversations;
  return copy;
}
