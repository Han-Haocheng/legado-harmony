import { AiChatConversation } from '../entities/AiChatConversation';
import { AiChatMessage } from '../entities/AiChatMessage';
import { BranchCount } from '../entities/BranchCount';

/**
 * AiChatDao 存储契约 —— 上游 data/dao/AiChatDao.kt 的方法逐个对应（本次生成 18 个，未生成 0 个，见文件末尾）。
 *
 * 与上游的形态差异（沿用本端数据层约定）：Room 的同步 / Flow 返回统一成 Promise；
 * 上游查询里的 :param 命名参数在实现里是 ? 占位符，参数顺序即上游首次出现顺序。
 *
 * 关键：本 DAO 查询的历史表（books / book_sources）是 1.0 遗留的 snake_case 列名，
 * 上游 SQL 里的 camelCase 列名已由 harmony/scripts/data/rewrite-dao-sql.mjs 改写，
 * 改写结果见 data/AiChatDaoImpl.ets 的 SQL 常量。
 */
export interface AiChatDao {
  /** 上游 @Query：SELECT * FROM ai_chat_conversations ORDER BY updatedAt DESC（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  observeConversations(): Promise<AiChatConversation[]>;

  /** 上游 @Query：SELECT * FROM ai_chat_messages WHERE conversationId = :conversationId ORDER BY createdAt ASC（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  observeMessages(conversationId: string): Promise<AiChatMessage[]>;

  /** 上游 @Query：SELECT * FROM ai_chat_messages WHERE conversationId = :conversationId AND isSelected = 1 ORDER BY createdAt ASC（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  observeSelectedMessages(conversationId: string): Promise<AiChatMessage[]>;

  /** 上游 @Query：SELECT COUNT(*) FROM ai_chat_messages WHERE parentMessageId = :parentMessageId */
  countBranches(parentMessageId: string): Promise<number>;

  /** 上游 @Query：SELECT * FROM ai_chat_messages WHERE parentMessageId = :parentMessageId ORDER BY branchIndex ASC */
  getBranches(parentMessageId: string): Promise<AiChatMessage[]>;

  /** 上游 @Query：SELECT parentMessageId, COUNT(*) as cnt FROM ai_chat_messages WHERE conversationId = :conversationId AND parentMessageId IS NOT NULL GROUP BY parentMessageId */
  getBranchCounts(conversationId: string): Promise<BranchCount[]>;

  /** 上游 @Query：UPDATE ai_chat_messages SET isSelected = 0 WHERE conversationId = :conversationId AND createdAt > :afterTimestamp AND role = 'assistant' */
  deselectAssistantAfter(conversationId: string, afterTimestamp: number): Promise<void>;

  /** 上游 @Query：UPDATE ai_chat_messages SET isSelected = 1 WHERE id = :messageId */
  selectBranch(messageId: string): Promise<void>;

  /** 上游 @Query：UPDATE ai_chat_messages SET isSelected = 0 WHERE conversationId = :conversationId */
  deselectAll(conversationId: string): Promise<void>;

  /** 上游 @Query：SELECT * FROM ai_chat_conversations WHERE id = :id */
  getConversation(id: string): Promise<AiChatConversation | null>;

  /** 上游 @Query：SELECT * FROM ai_chat_messages WHERE id = :id */
  getMessage(id: string): Promise<AiChatMessage | null>;

  /** 上游 @Insert */
  insertConversation(conversation: AiChatConversation): Promise<void>;

  /** 上游 @Insert */
  insertMessage(message: AiChatMessage): Promise<void>;

  /** 上游 @Query：UPDATE ai_chat_conversations SET title = :title, updatedAt = :updatedAt WHERE id = :conversationId */
  updateConversationTitle(conversationId: string, title: string, updatedAt: number): Promise<void>;

  /** 上游 @Query：UPDATE ai_chat_conversations SET reasoningLevel = :reasoningLevel, updatedAt = :updatedAt WHERE id = :conversationId */
  updateConversationReasoningLevel(conversationId: string, reasoningLevel: string, updatedAt: number): Promise<void>;

  /** 上游 @Query：UPDATE ai_chat_conversations SET updatedAt = :updatedAt WHERE id = :conversationId */
  touchConversation(conversationId: string, updatedAt: number): Promise<void>;

  /** 上游 @Query：DELETE FROM ai_chat_conversations WHERE id = :conversationId */
  deleteConversation(conversationId: string): Promise<void>;

  /** 上游 @Query：DELETE FROM ai_chat_messages WHERE conversationId = :conversationId */
  deleteMessagesByConversation(conversationId: string): Promise<void>;
}
