import { util } from '@kit.ArkTS';
import { AiChatDao } from '../dao/AiChatDao';
import { AiChatConversation } from '../entities/AiChatConversation';
import { AiChatMessage } from '../entities/AiChatMessage';
import { BranchCount } from '../entities/BranchCount';
import { AiMessagePart, AiMessagePartJson } from '../../domain/model/AiMessageParts';

/**
 * 上游 domain/gateway/AiChatGateway.kt 的方法集合（逐方法声明）。
 *
 * 产品树此前没有这个接口：UI 侧用的是 ui/ai/chat/AiChatPorts.ets 里的 AiChatPort（更小的子集），
 * 数据层只有 AiChatDao。本接口由下面的 AiChatRepository 自身完整实现，不是空端口。
 * 形态差异沿用本端数据层约定：上游 Flow<List<T>> -> Promise<T[]>（一次性取当前快照）。
 */
export interface AiChatGateway {
  observeConversations(): Promise<AiChatConversation[]>;

  observeMessages(conversationId: string): Promise<AiChatMessage[]>;

  observeSelectedMessages(conversationId: string): Promise<AiChatMessage[]>;

  getConversation(id: string): Promise<AiChatConversation | null>;

  createConversation(title: string): Promise<AiChatConversation>;

  saveMessage(conversationId: string, role: string, parts: AiMessagePart[],
    parentMessageId: string | null, thinkingDuration: number): Promise<AiChatMessage>;

  saveRegeneratedMessage(conversationId: string, role: string, parts: AiMessagePart[],
    parentMessageId: string, thinkingDuration: number): Promise<AiChatMessage>;

  selectBranch(messageId: string): Promise<void>;

  getBranches(parentMessageId: string): Promise<AiChatMessage[]>;

  getBranchCounts(conversationId: string): Promise<Map<string, number>>;

  updateConversationTitle(conversationId: string, title: string): Promise<void>;

  updateReasoningLevel(conversationId: string, reasoningLevel: string): Promise<void>;

  deleteConversation(conversationId: string): Promise<void>;
}

/**
 * 上游 data/repository/AiChatRepository.kt（135 行）的产品侧落地。
 *
 * 依赖全部有产品化身，无一处端口/替身：
 *  - AiChatDao -> data/dao/AiChatDao.ets（实现 data/AiChatDaoImpl.ets，18 个方法）；
 *  - AiChatConversation / AiChatMessage / BranchCount -> data/entities/*.ets（Room 实体逐项复刻）；
 *  - AiMessagePartJson.encode -> domain/model/AiMessageParts.ets（与上游同口径的 partsJson 编解码）。
 *
 * 与上游的差异只有绑定与形态（语义不动）：
 *  - withContext(Dispatchers.IO) -> 恒等（本端数据层一律 Promise，块内无真实挂起点）；
 *  - observe* 的 Flow -> 一次性 Promise 快照（DAO 已如此，见 AiChatDao 头注释）；
 *  - kotlin.uuid.Uuid -> util.generateRandomUUID，去掉连字符（与上游 newId 同形状）。
 */
export class AiChatRepository implements AiChatGateway {
  private readonly aiChatDao: AiChatDao;

  constructor(aiChatDao: AiChatDao) {
    this.aiChatDao = aiChatDao;
  }

  observeConversations(): Promise<AiChatConversation[]> {
    return this.aiChatDao.observeConversations();
  }

  observeMessages(conversationId: string): Promise<AiChatMessage[]> {
    return this.aiChatDao.observeMessages(conversationId);
  }

  observeSelectedMessages(conversationId: string): Promise<AiChatMessage[]> {
    return this.aiChatDao.observeSelectedMessages(conversationId);
  }

  getConversation(id: string): Promise<AiChatConversation | null> {
    return this.aiChatDao.getConversation(id);
  }

  /** 上游 createConversation：reasoningLevel 默认 auto，modelProfileId 为空 */
  async createConversation(title: string): Promise<AiChatConversation> {
    const now: number = Date.now();
    const conversation: AiChatConversation = new AiChatConversation();
    conversation.id = this.newId('chat');
    conversation.title = title;
    conversation.reasoningLevel = 'auto';
    conversation.modelProfileId = null;
    conversation.createdAt = now;
    conversation.updatedAt = now;
    await this.aiChatDao.insertConversation(conversation);
    return conversation;
  }

  /** 上游 saveMessage：branchIndex 固定 0（首条），插入后 touch 会话的 updatedAt */
  async saveMessage(conversationId: string, role: string, parts: AiMessagePart[],
    parentMessageId: string | null, thinkingDuration: number): Promise<AiChatMessage> {
    const now: number = Date.now();
    const message: AiChatMessage = new AiChatMessage();
    message.id = this.newId('message');
    message.conversationId = conversationId;
    message.role = role;
    message.partsJson = AiMessagePartJson.encode(parts);
    message.createdAt = now;
    message.branchIndex = 0;
    message.isSelected = true;
    message.parentMessageId = parentMessageId;
    message.thinkingDuration = thinkingDuration;
    await this.aiChatDao.insertMessage(message);
    await this.aiChatDao.touchConversation(conversationId, now);
    return message;
  }

  /**
   * 上游 saveRegeneratedMessage：先把同一 parent 下的兄弟分支全置 isSelected=false，
   * 再插入 branchIndex = countBranches(parent) 的新分支（该分支被选中）。
   */
  async saveRegeneratedMessage(conversationId: string, role: string, parts: AiMessagePart[],
    parentMessageId: string, thinkingDuration: number): Promise<AiChatMessage> {
    const branchCount: number = await this.aiChatDao.countBranches(parentMessageId);
    const now: number = Date.now();
    const siblings: AiChatMessage[] = await this.aiChatDao.getBranches(parentMessageId);
    for (let i = 0; i < siblings.length; i++) {
      await this.aiChatDao.insertMessage(AiChatRepository.deselected(siblings[i]));
    }
    const message: AiChatMessage = new AiChatMessage();
    message.id = this.newId('message');
    message.conversationId = conversationId;
    message.role = role;
    message.partsJson = AiMessagePartJson.encode(parts);
    message.createdAt = now;
    message.branchIndex = branchCount;
    message.isSelected = true;
    message.parentMessageId = parentMessageId;
    message.thinkingDuration = thinkingDuration;
    await this.aiChatDao.insertMessage(message);
    await this.aiChatDao.touchConversation(conversationId, now);
    return message;
  }

  /** 上游 selectBranch：先反选外加兄弟，再选中目标；消息或其 parent 缺失时直接返回 */
  async selectBranch(messageId: string): Promise<void> {
    const message: AiChatMessage | null = await this.aiChatDao.getMessage(messageId);
    if (message === null) {
      return;
    }
    const parentId: string | null = message.parentMessageId;
    if (parentId === null) {
      return;
    }
    const siblings: AiChatMessage[] = await this.aiChatDao.getBranches(parentId);
    for (let i = 0; i < siblings.length; i++) {
      await this.aiChatDao.insertMessage(AiChatRepository.deselected(siblings[i]));
    }
    await this.aiChatDao.selectBranch(messageId);
  }

  getBranches(parentMessageId: string): Promise<AiChatMessage[]> {
    return this.aiChatDao.getBranches(parentMessageId);
  }

  /** 上游 getBranchCounts：List<BranchCount> -> Map<parentMessageId, cnt> */
  async getBranchCounts(conversationId: string): Promise<Map<string, number>> {
    const counts: BranchCount[] = await this.aiChatDao.getBranchCounts(conversationId);
    const result: Map<string, number> = new Map<string, number>();
    for (let i = 0; i < counts.length; i++) {
      result.set(counts[i].parentMessageId, counts[i].cnt);
    }
    return result;
  }

  async updateConversationTitle(conversationId: string, title: string): Promise<void> {
    await this.aiChatDao.updateConversationTitle(conversationId, title, Date.now());
  }

  async updateReasoningLevel(conversationId: string, reasoningLevel: string): Promise<void> {
    await this.aiChatDao.updateConversationReasoningLevel(conversationId, reasoningLevel, Date.now());
  }

  /** 上游 deleteConversation：先删消息再删会话（顺序照抄） */
  async deleteConversation(conversationId: string): Promise<void> {
    await this.aiChatDao.deleteMessagesByConversation(conversationId);
    await this.aiChatDao.deleteConversation(conversationId);
  }

  /** 上游 BookMarking.copy(isSelected = false) 的等价物：逐字段拷贝 + 只改 isSelected */
  private static deselected(message: AiChatMessage): AiChatMessage {
    const copy: AiChatMessage = new AiChatMessage();
    copy.id = message.id;
    copy.conversationId = message.conversationId;
    copy.role = message.role;
    copy.partsJson = message.partsJson;
    copy.createdAt = message.createdAt;
    copy.branchIndex = message.branchIndex;
    copy.isSelected = false;
    copy.parentMessageId = message.parentMessageId;
    copy.thinkingDuration = message.thinkingDuration;
    return copy;
  }

  /** 上游 newId(prefix) = "${prefix}_${Uuid}"（UUID 去掉连字符） */
  private newId(prefix: string): string {
    return prefix + '_' + util.generateRandomUUID(true).split('-').join('');
  }
}
