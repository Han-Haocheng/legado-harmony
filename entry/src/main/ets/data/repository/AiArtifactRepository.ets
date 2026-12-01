import { AiArtifactDao } from '../dao/AiArtifactDao';
import { AiArtifactGateway } from '../../domain/gateway/AiArtifactGateway';
import { AiArtifact } from '../entities/AiArtifact';

/**
 * AI 产物缓存仓储。上游：`app/src/main/java/io/legado/app/data/repository/AiArtifactRepository.kt`（53 行）。
 *
 * 1:1 口径：方法名/参数名/参数顺序一致；Flow→Promise。
 * TODO(实现差异)：上游 getCachedArtifact 的 chapterIndex 可空（Int?）；产品 AiArtifactDao 该参数是非空 number，
 *   null 暂映射为 -1（与 DAO 内「章节无关产物用 -1」的口径一致，见 AiArtifactDaoImpl）。
 */
export class AiArtifactRepository implements AiArtifactGateway {
  private readonly aiArtifactDao: AiArtifactDao;

  constructor(aiArtifactDao: AiArtifactDao) {
    this.aiArtifactDao = aiArtifactDao;
  }

  /** 上游 override fun observeBookArtifacts(bookUrl, taskType): Flow<List<AiArtifact>> */
  async observeBookArtifacts(bookUrl: string, taskType: string): Promise<AiArtifact[]> {
    return await this.aiArtifactDao.observeBookArtifacts(bookUrl, taskType);
  }

  /** 上游 override suspend fun getCachedArtifact(bookUrl, chapterIndex, taskType, contentHash, promptHash, modelProfileId) */
  async getCachedArtifact(bookUrl: string, chapterIndex: number | null, taskType: string,
                          contentHash: string, promptHash: string, modelProfileId: string): Promise<AiArtifact | null> {
    return await this.aiArtifactDao.getCachedArtifact(bookUrl, chapterIndex === null ? -1 : chapterIndex,
      taskType, contentHash, promptHash, modelProfileId);
  }

  /** 上游 override suspend fun getArtifactsByContentHash(bookUrl, chapterIndex, taskType, contentHash, limit) */
  async getArtifactsByContentHash(bookUrl: string, chapterIndex: number, taskType: string,
                                  contentHash: string, limit: number): Promise<AiArtifact[]> {
    return await this.aiArtifactDao.queryArtifactsByContentHash(bookUrl, taskType, chapterIndex, contentHash, limit);
  }

  /** 上游 override suspend fun upsertArtifact(artifact: AiArtifact) */
  async upsertArtifact(artifact: AiArtifact): Promise<void> {
    await this.aiArtifactDao.upsert(artifact);
  }
}
