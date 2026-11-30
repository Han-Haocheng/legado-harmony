import { AiMemoryDao } from '../dao/AiMemoryDao';
import { AiMemory } from '../entities/AiMemory';
import { AiMemoryGateway } from '../../domain/gateway/AiMemoryGateway';

/**
 * AI 记忆仓储。上游：`app/src/main/java/io/legado/app/data/repository/AiMemoryRepository.kt`（48 行）。
 *
 * 1:1 口径：Flow→Promise 数组、withContext(IO)→async；upsert 前把 updatedAt 置为当前时间（上游 copy）。
 */
export class AiMemoryRepository implements AiMemoryGateway {
  private readonly aiMemoryDao: AiMemoryDao;

  constructor(aiMemoryDao: AiMemoryDao) {
    this.aiMemoryDao = aiMemoryDao;
  }

  /** 上游 override fun observeByConversation(conversationId: String): Flow<List<AiMemory>> */
  async observeByConversation(conversationId: string): Promise<AiMemory[]> {
    return await this.aiMemoryDao.observeByConversation(conversationId);
  }

  /** 上游 override fun observeGlobal(): Flow<List<AiMemory>> */
  async observeGlobal(): Promise<AiMemory[]> {
    return await this.aiMemoryDao.observeGlobal();
  }

  /** 上游 override suspend fun getByConversation(conversationId: String): List<AiMemory> */
  async getByConversation(conversationId: string): Promise<AiMemory[]> {
    return await this.aiMemoryDao.getByConversation(conversationId);
  }

  /** 上游 override suspend fun getGlobal(): List<AiMemory> */
  async getGlobal(): Promise<AiMemory[]> {
    return await this.aiMemoryDao.getGlobal();
  }

  /** 上游 override suspend fun getForPrompt(conversationId: String): List<AiMemory>（global + scoped，顺序不变） */
  async getForPrompt(conversationId: string): Promise<AiMemory[]> {
    const global: AiMemory[] = await this.aiMemoryDao.getGlobal();
    const scoped: AiMemory[] = conversationId.trim().length > 0
      ? await this.aiMemoryDao.getByConversation(conversationId)
      : [];
    return global.concat(scoped);
  }

  /** 上游 override suspend fun upsert(memory: AiMemory) */
  async upsert(memory: AiMemory): Promise<void> {
    await this.aiMemoryDao.upsert(AiMemoryRepository.copyWithUpdatedAt(memory, Date.now()));
  }

  /** 上游 override suspend fun delete(conversationId: String, key: String) */
  async delete(conversationId: string, key: string): Promise<void> {
    await this.aiMemoryDao.delete(conversationId, key);
  }

  /** 上游 override suspend fun deleteAllForConversation(conversationId: String) */
  async deleteAllForConversation(conversationId: string): Promise<void> {
    await this.aiMemoryDao.deleteAllForConversation(conversationId);
  }

  /** 上游 memory.copy(updatedAt = ...)：本端实体无 copy，逐字段复制 */
  private static copyWithUpdatedAt(memory: AiMemory, updatedAt: number): AiMemory {
    const copy = new AiMemory();
    copy.conversationId = memory.conversationId;
    copy.key = memory.key;
    copy.value = memory.value;
    copy.updatedAt = updatedAt;
    return copy;
  }
}
