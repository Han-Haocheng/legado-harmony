import { AiMemory } from '../entities/AiMemory';

/**
 * AiMemoryDao 存储契约 —— 上游 data/dao/AiMemoryDao.kt（7 个方法）逐方法复刻。
 * 上游是 Room 的同步 / Flow 形态，本端统一 Promise；方法注释保留上游 @Query 原文。
 */
export interface AiMemoryDao {
  /** 上游 Query：SELECT * FROM ai_memory WHERE conversationId = :conversationId ORDER BY updatedAt DESC；返回 Flow<List<AiMemory>> */
  observeByConversation(conversationId: string): Promise<AiMemory[]>;
  /** 上游 Query：SELECT * FROM ai_memory WHERE conversationId = '' ORDER BY updatedAt DESC；返回 Flow<List<AiMemory>> */
  observeGlobal(): Promise<AiMemory[]>;
  /** 上游 Query：SELECT * FROM ai_memory WHERE conversationId = :conversationId；返回 List<AiMemory> */
  getByConversation(conversationId: string): Promise<AiMemory[]>;
  /** 上游 Query：SELECT * FROM ai_memory WHERE conversationId = ''；返回 List<AiMemory> */
  getGlobal(): Promise<AiMemory[]>;
  /** 上游 Insert；返回 Unit */
  upsert(memory: AiMemory): Promise<void>;
  /** 上游 Query：DELETE FROM ai_memory WHERE conversationId = :conversationId AND `key` = :key；返回 Unit */
  delete(conversationId: string, key: string): Promise<void>;
  /** 上游 Query：DELETE FROM ai_memory WHERE conversationId = :conversationId；返回 Unit */
  deleteAllForConversation(conversationId: string): Promise<void>;
}
