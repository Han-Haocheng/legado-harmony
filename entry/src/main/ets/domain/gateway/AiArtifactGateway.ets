import { AiArtifact } from '../../data/entities/AiArtifact';

/**
 * AiArtifactGateway —— 上游 domain/gateway/AiArtifactGateway.kt（24 行，4 个方法）逐项复刻。
 *
 * 形态差异：Flow<List<T>> -> Promise<T[]>；suspend -> async；
 * 上游带默认值的参数 limit: Int = 20 -> 可选参数（默认值写在签名里，ArkTS 允许接口方法用 = 吗？
 * 不允许——接口只能写成可选参数 limit?: number），实现类再落实默认值 20。
 */
export interface AiArtifactGateway {
  /** 上游 fun observeBookArtifacts(bookUrl: String, taskType: String): Flow<List<AiArtifact>> */
  observeBookArtifacts(bookUrl: string, taskType: string): Promise<AiArtifact[]>;

  /** 上游 suspend fun getCachedArtifact(bookUrl, chapterIndex: Int?, taskType, contentHash, promptHash, modelProfileId): AiArtifact? */
  getCachedArtifact(bookUrl: string, chapterIndex: number | null, taskType: string,
    contentHash: string, promptHash: string, modelProfileId: string): Promise<AiArtifact | null>;

  /** 上游 suspend fun getArtifactsByContentHash(bookUrl, chapterIndex, taskType, contentHash, limit: Int = 20) */
  getArtifactsByContentHash(bookUrl: string, chapterIndex: number, taskType: string,
    contentHash: string, limit?: number): Promise<AiArtifact[]>;

  /** 上游 suspend fun upsertArtifact(artifact: AiArtifact) */
  upsertArtifact(artifact: AiArtifact): Promise<void>;
}
