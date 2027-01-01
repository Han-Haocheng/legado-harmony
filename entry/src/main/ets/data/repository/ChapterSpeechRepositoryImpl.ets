import { ChapterSpeechDao } from '../dao/ChapterSpeechDao';
import { ChapterSpeechAnalysisEntity } from '../entities/ChapterSpeechAnalysisEntity';
import { ChapterSpeechSegmentEntity } from '../entities/ChapterSpeechSegmentEntity';

import { ChapterSpeechRepository } from './ChapterSpeechRepository';
import {
  ChapterSpeechSegment,
  speechAnalysisStatusFromStorage,
  speechResolutionSourceFromStorage,
  speechRoleTypeFromStorage,
  ChapterSpeechAnalysis
} from '../../domain/model/readaloud/ReadAloudSpeechModels';


/**
 * ChapterSpeechRepositoryImpl —— 上游 data/repository/ChapterSpeechRepository.kt（130 行）的产品落地。
 * 契约：ChapterSpeechRepository.ets（ChapterSpeechAnalysis 数据类在 domain/model/readaloud/ReadAloudSpeechModels.ets，字段与上游 1:1）；
 * DAO 面：data/dao/ChapterSpeechDao.ets。
 * 1:1 口径：6 个方法、两处「分段必须属于同一 analysis」的校验、entity↔domain 的双向字段映射逐条对齐。
 * 形态差异（唯一允许）：Flow → Promise；withContext(IO) → async。
 * TODO(依赖缺口)：网关 domain/gateway/ChapterSpeechGateway 不存在，本类暂不 implements（该目录归 ci-impl）。
 */
export class ChapterSpeechRepositoryImpl implements ChapterSpeechRepository {
  private readonly dao: ChapterSpeechDao;

  constructor(dao: ChapterSpeechDao) {
    this.dao = dao;
  }

  /** 上游 override suspend fun getAnalysis(bookUrl, chapterIndex, contentHash, resolverVersion) */
  async getAnalysis(bookUrl: string, chapterIndex: number,
                    contentHash: string, resolverVersion: string): Promise<ChapterSpeechAnalysis | null> {
    const entity: ChapterSpeechAnalysisEntity | null =
      await this.dao.getAnalysis(bookUrl, chapterIndex, contentHash, resolverVersion);
    return entity === null ? null : ChapterSpeechRepositoryImpl.toAnalysis(entity);
  }

  /** 上游 override suspend fun upsertAnalysis(analysis) */
  async upsertAnalysis(analysis: ChapterSpeechAnalysis): Promise<void> {
    await this.dao.upsertAnalysis(ChapterSpeechRepositoryImpl.toAnalysisEntity(analysis));
  }

  /** 上游 override suspend fun saveAnalysis(analysis, segments)：分段必须属于同一 analysis */
  async saveAnalysis(analysis: ChapterSpeechAnalysis, segments: ChapterSpeechSegment[]): Promise<void> {
    for (const segment of segments) {
      if (segment.analysisId !== analysis.id) {
        throw new Error('All speech segments must belong to analysis ' + analysis.id);
      }
    }
    const entities: ChapterSpeechSegmentEntity[] = segments.map((segment: ChapterSpeechSegment) =>
      ChapterSpeechRepositoryImpl.toSegmentEntity(segment));
    await this.dao.saveAnalysis(ChapterSpeechRepositoryImpl.toAnalysisEntity(analysis), entities);
  }

  /** 上游 override suspend fun getSegments(analysisId) */
  async getSegments(analysisId: string): Promise<ChapterSpeechSegment[]> {
    const entities: ChapterSpeechSegmentEntity[] = await this.dao.getSegments(analysisId);
    return entities.map((entity: ChapterSpeechSegmentEntity) => ChapterSpeechRepositoryImpl.toSegment(entity));
  }

  /** 上游 override suspend fun replaceSegments(analysisId, segments)：分段必须属于同一 analysis */
  async replaceSegments(analysisId: string, segments: ChapterSpeechSegment[]): Promise<void> {
    for (const segment of segments) {
      if (segment.analysisId !== analysisId) {
        throw new Error('All speech segments must belong to analysis ' + analysisId);
      }
    }
    const entities: ChapterSpeechSegmentEntity[] = segments.map((segment: ChapterSpeechSegment) =>
      ChapterSpeechRepositoryImpl.toSegmentEntity(segment));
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
