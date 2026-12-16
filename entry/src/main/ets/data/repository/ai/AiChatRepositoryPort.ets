import { AiChatConversation } from '../../../data/entities/AiChatConversation';
import { AiChatMessage } from '../../../data/entities/AiChatMessage';
import { AiMessagePart, AiMessagePartJson } from '../../../domain/model/AiMessageParts';
import { AiChatRepository } from '../AiChatRepository';
import { AiChatPort } from '../../../domain/gateway/ai/AiChatPorts';

/**
 * 把数据层 AiChatRepository（上游 data/repository/AiChatRepository.kt 的产品落地）
 * 适配成 UI 侧端口 AiChatPort（domain/gateway/ai/AiChatPorts.ets，上游 AiChatGateway 的 UI 子集）。
 *
 * 为什么需要这一层：AiChatModel 只认 AiChatPort，而产品里一直没有任何 AiChatPort 实现，
 * 于是对话页永远走「AI 数据层未就绪」占位。本类是该端口的第一个真实实现，方法逐个对应到
 * AiChatRepository，不新增业务语义。
 *
 * 两处必须说明的映射：
 *  - saveMessage：端口的 parts 是已编码的 partsJson，仓储吃 AiMessagePart[]，这里 decode 一次；
 *    parentMessageId 为 null 的是新消息（上游 saveMessage），非 null 的是「对同一条父消息再次作答」
 *    （上游 saveRegeneratedMessage：先反选同 parent 下的兄弟，再以 branchIndex=count 插入）。
 *    首次作答时兄弟为空，等价于 saveMessage(branchIndex=0)，故两条路径都不会改变现有行为。
 *  - countBranches：上游 AiChatRepository 没有该方法，用 getBranches(parent).length 计算，
 *    与 DAO 的 countBranches 同一谓词（parentMessageId = ?）。
 */
export class AiChatRepositoryPort implements AiChatPort {
  private readonly repository: AiChatRepository;

  constructor(repository: AiChatRepository) {
    this.repository = repository;
  }

  listConversations(): Promise<AiChatConversation[]> {
    return this.repository.observeConversations();
  }

  getConversation(id: string): Promise<AiChatConversation | null> {
    return this.repository.getConversation(id);
  }

  createConversation(title: string): Promise<AiChatConversation> {
    return this.repository.createConversation(title);
  }

  deleteConversation(id: string): Promise<void> {
    return this.repository.deleteConversation(id);
  }

  renameConversation(id: string, title: string): Promise<void> {
    return this.repository.updateConversationTitle(id, title);
  }

  updateReasoningLevel(id: string, level: string): Promise<void> {
    return this.repository.updateReasoningLevel(id, level);
  }

  listMessages(conversationId: string): Promise<AiChatMessage[]> {
    return this.repository.observeMessages(conversationId);
  }

  saveMessage(conversationId: string, role: string, partsJson: string,
    parentMessageId: string | null, thinkingDuration: number): Promise<AiChatMessage> {
    const parts: AiMessagePart[] = AiMessagePartJson.decode(partsJson);
    if (parentMessageId === null) {
      return this.repository.saveMessage(conversationId, role, parts, null, thinkingDuration);
    }
    return this.repository.saveRegeneratedMessage(conversationId, role, parts, parentMessageId, thinkingDuration);
  }

  selectBranch(messageId: string): Promise<void> {
    return this.repository.selectBranch(messageId);
  }

  async countBranches(parentMessageId: string): Promise<number> {
    const siblings: AiChatMessage[] = await this.repository.getBranches(parentMessageId);
    return siblings.length;
  }
}
