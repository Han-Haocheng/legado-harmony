import { AiMemory } from '../../data/entities/AiMemory';

/**
 * AiMemoryGateway —— 上游 domain/gateway/AiMemoryGateway.kt（15 行，8 个方法）逐项复刻。
 *
 * 形态差异：Flow<List<T>> -> Promise<T[]>（一次性快照，沿用本仓数据层约定）；
 * suspend -> async。
 */
export interface AiMemoryGateway {
  /** 上游 fun observeByConversation(conversationId: String): Flow<List<AiMemory>> */
  observeByConversation(conversationId: string): Promise<AiMemory[]>;

  /** 上游 fun observeGlobal(): Flow<List<AiMemory>> */
  observeGlobal(): Promise<AiMemory[]>;

  /** 上游 suspend fun getByConversation(conversationId: String): List<AiMemory> */
  getByConversation(conversationId: string): Promise<AiMemory[]>;

  /** 上游 suspend fun getGlobal(): List<AiMemory> */
  getGlobal(): Promise<AiMemory[]>;

  /** 上游 suspend fun getForPrompt(conversationId: String): List<AiMemory> */
  getForPrompt(conversationId: string): Promise<AiMemory[]>;

  /** 上游 suspend fun upsert(memory: AiMemory) */
  upsert(memory: AiMemory): Promise<void>;

  /** 上游 suspend fun delete(conversationId: String, key: String) */
  delete(conversationId: string, key: string): Promise<void>;

  /** 上游 suspend fun deleteAllForConversation(conversationId: String) */
  deleteAllForConversation(conversationId: string): Promise<void>;
}
