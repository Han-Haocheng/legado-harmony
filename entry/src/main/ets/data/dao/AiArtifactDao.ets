import { AiArtifact } from '../entities/AiArtifact';

/**
 * AiArtifactDao 存储契约 —— 上游 data/dao/AiArtifactDao.kt（6 个方法）逐方法复刻。
 * 上游是 Room 的同步 / Flow 形态，本端统一 Promise；方法注释保留上游 @Query 原文。
 */
export interface AiArtifactDao {
  /** 上游 Query：select * from ai_artifacts where bookUrl = :bookUrl and taskType = :taskType order by chapterIndex, updatedAt desc；返回 Flow<List<AiArtifact>> */
  observeBookArtifacts(bookUrl: string, taskType: string): Promise<AiArtifact[]>;
  /** 上游 Query： select * from ai_artifacts where bookUrl = :bookUrl and (:chapterIndex is null or chapterIndex = :chapterIndex) and taskType = :taskType and contentHash = :contentHash and promptHash = :promptHash and modelProfileId = :modelProfileId and status = ${AiArtifact.STATUS_SUCCESS} order by updatedAt desc limit 1 ；返回 AiArtifact? */
  getCachedArtifact(bookUrl: string, chapterIndex: number, taskType: string, contentHash: string, promptHash: string, modelProfileId: string): Promise<AiArtifact | null>;
  /** 上游 Query： select * from ai_artifacts where (:bookUrl is null or bookUrl = :bookUrl) and (:taskType is null or taskType = :taskType) and (:chapterIndex is null or chapterIndex = :chapterIndex) order by updatedAt desc limit :limit ；返回 List<AiArtifact> */
  queryArtifacts(bookUrl: string, taskType: string, chapterIndex: number, limit: number): Promise<AiArtifact[]>;
  /** 上游 Query： select * from ai_artifacts where bookUrl = :bookUrl and taskType = :taskType and chapterIndex = :chapterIndex and contentHash = :contentHash and status = ${AiArtifact.STATUS_SUCCESS} order by updatedAt desc limit :limit ；返回 List<AiArtifact> */
  queryArtifactsByContentHash(bookUrl: string, taskType: string, chapterIndex: number, contentHash: string, limit: number): Promise<AiArtifact[]>;
  /** 上游 Insert；返回 Unit */
  upsert(artifact: AiArtifact): Promise<void>;
  /** 上游 Query：delete from ai_artifacts where bookUrl = :bookUrl and taskType = :taskType；返回 Unit */
  deleteBookArtifacts(bookUrl: string, taskType: string): Promise<void>;
}
