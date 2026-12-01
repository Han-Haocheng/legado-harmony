import { AiChatConversation } from '../../data/entities/AiChatConversation';
import { AiChatMessage } from '../../data/entities/AiChatMessage';
import { AiMessagePart } from '../model/AiMessageParts';

/**
 * AiChatGateway —— 上游 domain/gateway/AiChatGateway.kt（34 行，14 个方法）逐项复刻。
 *
 * 形态差异：Flow<List<T>> -> Promise<T[]>（一次性快照，DAO 已如此）；suspend -> async；
 * Map<String, Int> -> Map<string, number>。
 * 上游带默认值的参数（createConversation 的 title = "New Chat"、saveMessage 的
 * parentMessageId = null / thinkingDuration = 0）在本端签名里是必填——默认值属于实现类，
 * 接口层写不了函数调用/字面量默认值（注释中标明上游默认值）。
 */
export interface AiChatGateway {
  /** 上游 fun observeConversations(): Flow<List<AiChatConversation>> */
  observeConversations(): Promise<AiChatConversation[]>;

  /** 上游 fun observeMessages(conversationId: String): Flow<List<AiChatMessage>> */
  observeMessages(conversationId: string): Promise<AiChatMessage[]>;

  /** 上游 fun observeSelectedMessages(conversationId: String): Flow<List<AiChatMessage>> */
  observeSelectedMessages(conversationId: string): Promise<AiChatMessage[]>;

  /** 上游 suspend fun getConversation(id: String): AiChatConversation? */
  getConversation(id: string): Promise<AiChatConversation | null>;

  /** 上游 suspend fun createConversation(title: String = "New Chat"): AiChatConversation */
  createConversation(title: string): Promise<AiChatConversation>;

  /** 上游 suspend fun saveMessage(conversationId, role, parts, parentMessageId: String? = null, thinkingDuration: Int = 0) */
  saveMessage(conversationId: string, role: string, parts: AiMessagePart[],
    parentMessageId: string | null, thinkingDuration: number): Promise<AiChatMessage>;

  /** 上游 suspend fun saveRegeneratedMessage(conversationId, role, parts, parentMessageId, thinkingDuration: Int = 0) */
  saveRegeneratedMessage(conversationId: string, role: string, parts: AiMessagePart[],
    parentMessageId: string, thinkingDuration: number): Promise<AiChatMessage>;

  /** 上游 suspend fun selectBranch(messageId: String) */
  selectBranch(messageId: string): Promise<void>;

  /** 上游 suspend fun getBranches(parentMessageId: String): List<AiChatMessage> */
  getBranches(parentMessageId: string): Promise<AiChatMessage[]>;

  /** 上游 suspend fun getBranchCounts(conversationId: String): Map<String, Int> */
  getBranchCounts(conversationId: string): Promise<Map<string, number>>;

  /** 上游 suspend fun updateConversationTitle(conversationId: String, title: String) */
  updateConversationTitle(conversationId: string, title: string): Promise<void>;

  /** 上游 suspend fun updateReasoningLevel(conversationId: String, reasoningLevel: String) */
  updateReasoningLevel(conversationId: string, reasoningLevel: string): Promise<void>;

  /** 上游 suspend fun deleteConversation(conversationId: String) */
  deleteConversation(conversationId: string): Promise<void>;
}
