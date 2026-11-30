import { ChapterSpeechDao } from '../dao/ChapterSpeechDao';
import { ChapterSpeechAnalysisEntity } from '../entities/ChapterSpeechAnalysisEntity';
import { ChapterSpeechSegmentEntity } from '../entities/ChapterSpeechSegmentEntity';
import {
  ChapterSpeechSegment,
  SpeechAnalysisStatus,
  speechAnalysisStatusFromStorage,
  SpeechResolutionSource,
  speechResolutionSourceFromStorage,
  SpeechRoleType,
  speechRoleTypeFromStorage
} from '../../model/audio/ReadAloudTypes';

/**
 * 朗读章节语音分析仓储（分析行 + 分段）。上游：`app/src/main/java/io/legado/app/data/repository/ChapterSpeechRepository.kt`（130 行）。
 *
 * 1:1 口径：6 个方法、两处「分段必须属于同一 analysis」的校验、entity↔domain 的双向字段映射逐条对齐。
 * TODO(依赖缺口)：上游 `domain/model/readaloud/ChapterSpeechAnalysis` 在产品尚无对应类
 *   （产品 model/audio/ReadAloudTypes.ets 只有 ChapterSpeechSegment 与 5 个枚举），故本文件就地声明
 *   同名数据类（字段与上游 1:1），等 ci-impl 在 domain/model/readaloud 落类后改为 import。
 * TODO(依赖缺口)：网关 `domain/gateway/ChapterSpeechGateway` 不存在，本类暂不 implements（该目录归 ci-impl）。
 */
export class ChapterSpeechAnalysis {
  id: string = '';
  bookUrl: string = '';
  chapterIndex: number = 0;
  contentHash: string = '';
  resolverVersion: string = '';
  characterRevision: string = '';
  status: SpeechAnalysisStatus = SpeechAnalysisStatus.Pending;
  error: string = '';
  createdAt: number = Date.now();
  updatedAt: number = Date.now();
}

export class ChapterSpeechRepository {
  private readonly dao: ChapterSpeechDao;

  constructor(dao: ChapterSpeechDao) {
    this.dao = dao;
  }

  /** 上游 override suspend fun getAnalysis(bookUrl, chapterIndex, contentHash, resolverVersion) */
  async getAnalysis(bookUrl: string, chapterIndex: number,
                    contentHash: string, resolverVersion: string): Promise<ChapterSpeechAnalysis | null> {
    const entity: ChapterSpeechAnalysisEntity | null =
      await this.dao.getAnalysis(bookUrl, chapterIndex, contentHash, resolverVersion);
    return entity === null ? null : ChapterSpeechRepository.toAnalysis(entity);
  }

  /** 上游 override suspend fun upsertAnalysis(analysis) */
  async upsertAnalysis(analysis: ChapterSpeechAnalysis): Promise<void> {
    await this.dao.upsertAnalysis(ChapterSpeechRepository.toAnalysisEntity(analysis));
  }

  /** 上游 override suspend fun saveAnalysis(analysis, segments) */
  async saveAnalysis(analysis: ChapterSpeechAnalysis, segments: ChapterSpeechSegment[]): Promise<void> {
    for (const segment of segments) {
      if (segment.analysisId !== analysis.id) {
        throw new Error('All speech segments must belong to analysis ' + analysis.id);
      }
    }
    const entities: ChapterSpeechSegmentEntity[] = segments.map((segment: ChapterSpeechSegment) =>
      ChapterSpeechRepository.toSegmentEntity(segment));
    await this.dao.saveAnalysis(ChapterSpeechRepository.toAnalysisEntity(analysis), entities);
  }

  /** 上游 override suspend fun getSegments(analysisId) */
  async getSegments(analysisId: string): Promise<ChapterSpeechSegment[]> {
    const entities: ChapterSpeechSegmentEntity[] = await this.dao.getSegments(analysisId);
    return entities.map((entity: ChapterSpeechSegmentEntity) => ChapterSpeechRepository.toSegment(entity));
  }

  /** 上游 override suspend fun replaceSegments(analysisId, segments) */
  async replaceSegments(analysisId: string, segments: ChapterSpeechSegment[]): Promise<void> {
    for (const segment of segments) {
      if (segment.analysisId !== analysisId) {
        throw new Error('All speech segments must belong to analysis ' + analysisId);
      }
    }
    const entities: ChapterSpeechSegmentEntity[] = segments.map((segment: ChapterSpeechSegment) =>
      ChapterSpeechRepository.toSegmentEntity(segment));
    await this.dao.replaceSegments(analysisId, entities);
  }

  /** 上游 override suspend fun deleteChapter(bookUrl, chapterIndex) */
  async deleteChapter(bookUrl: string, chapterIndex: number): Promise<void> {
    await this.dao.deleteChapter(bookUrl, chapterIndex);
  }

  private static toAnalysis(entity: ChapterSpeechAnalysisEntity): ChapterSpeechAnalysis {
    const analysis = new ChapterSpeechAnalysis();
    analysis.id = entity.id;
    analysis.bookUrl = entity.bookUrl;
    analysis.chapterIndex = entity.chapterIndex;
    analysis.contentHash = entity.contentHash;
    analysis.resolverVersion = entity.resolverVersion;
    analysis.characterRevision = entity.characterRevision;
    analysis.status = speechAnalysisStatusFromStorage(entity.status);
    analysis.error = entity.error;
    analysis.createdAt = entity.createdAt;
    analysis.updatedAt = entity.updatedAt;
    return analysis;
  }

  private static toAnalysisEntity(analysis: ChapterSpeechAnalysis): ChapterSpeechAnalysisEntity {
    const entity = new ChapterSpeechAnalysisEntity();
    entity.id = analysis.id;
    entity.bookUrl = analysis.bookUrl;
    entity.chapterIndex = analysis.chapterIndex;
    entity.contentHash = analysis.contentHash;
    entity.resolverVersion = analysis.resolverVersion;
    entity.characterRevision = analysis.characterRevision;
    entity.status = analysis.status as string;
    entity.error = analysis.error;
    entity.createdAt = analysis.createdAt;
    entity.updatedAt = analysis.updatedAt;
    return entity;
  }

  private static toSegment(entity: ChapterSpeechSegmentEntity): ChapterSpeechSegment {
    const segment = new ChapterSpeechSegment();
    segment.id = entity.id;
    segment.analysisId = entity.analysisId;
    segment.bookUrl = entity.bookUrl;
    segment.chapterIndex = entity.chapterIndex;
    segment.paragraphIndex = entity.paragraphIndex;
    segment.start = entity.start;
    segment.end = entity.end;
    segment.chapterPosition = entity.chapterPosition;
    segment.text = entity.text;
    segment.roleType = speechRoleTypeFromStorage(entity.roleType);
    segment.characterId = entity.characterId;
    segment.characterName = entity.characterName;
    segment.emotion = entity.emotion;
    segment.confidence = entity.confidence;
    segment.source = speechResolutionSourceFromStorage(entity.source);
    segment.userLocked = entity.userLocked;
    segment.createdAt = entity.createdAt;
    segment.updatedAt = entity.updatedAt;
    return segment;
  }

  private static toSegmentEntity(segment: ChapterSpeechSegment): ChapterSpeechSegmentEntity {
    const entity = new ChapterSpeechSegmentEntity();
    entity.id = segment.id;
    entity.analysisId = segment.analysisId;
    entity.bookUrl = segment.bookUrl;
    entity.chapterIndex = segment.chapterIndex;
    entity.paragraphIndex = segment.paragraphIndex;
    entity.start = segment.start;
    entity.end = segment.end;
    entity.chapterPosition = segment.chapterPosition;
    entity.text = segment.text;
    entity.roleType = segment.roleType as string;
    entity.characterId = segment.characterId;
    entity.characterName = segment.characterName;
    entity.emotion = segment.emotion;
    entity.confidence = segment.confidence;
    entity.source = segment.source as string;
    entity.userLocked = segment.userLocked;
    entity.createdAt = segment.createdAt;
    entity.updatedAt = segment.updatedAt;
    return entity;
  }
}
