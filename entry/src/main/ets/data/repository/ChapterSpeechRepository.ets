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
 * 朗读章节语音分析仓储契约（分析行 + 分段）—— 上游 app/src/main/java/io/legado/app/data/repository/
 * ChapterSpeechRepository.kt（130 行）。
 * 唯一实现：ChapterSpeechRepositoryImpl.ets（docs/facts/reuse-index.json 族 repositoryImplSplit）。
 * 1:1 口径：6 个方法、两处「分段必须属于同一 analysis」的校验、entity↔domain 的双向字段映射逐条对齐。
 * TODO(依赖缺口)：上游 `domain/model/readaloud/ChapterSpeechAnalysis` 在产品 domain 侧尚无对应类
 *   （产品 model/audio/ReadAloudTypes.ets 只有 ChapterSpeechSegment 与枚举），故本文件就地声明
 *   同名数据类（字段与上游 1:1，模型白名单），等 domain 侧落类后改为 import。
 * TODO(依赖缺口)：网关 `domain/gateway/ChapterSpeechGateway` 不存在，实现类暂不 implements（该目录归 ci-impl）。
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

export interface ChapterSpeechRepository {
  /** 上游 override suspend fun getAnalysis(bookUrl, chapterIndex, contentHash, resolverVersion) */
  getAnalysis(bookUrl: string, chapterIndex: number, contentHash: string, resolverVersion: string): Promise<ChapterSpeechAnalysis | null>;

  /** 上游 override suspend fun upsertAnalysis(analysis) */
  upsertAnalysis(analysis: ChapterSpeechAnalysis): Promise<void>;

  /** 上游 override suspend fun saveAnalysis(analysis, segments)：分段必须属于同一 analysis */
  saveAnalysis(analysis: ChapterSpeechAnalysis, segments: ChapterSpeechSegment[]): Promise<void>;

  /** 上游 override suspend fun getSegments(analysisId): List<ChapterSpeechSegment> */
  getSegments(analysisId: string): Promise<ChapterSpeechSegment[]>;

  /** 上游 override suspend fun replaceSegments(analysisId, segments)：分段必须属于同一 analysis */
  replaceSegments(analysisId: string, segments: ChapterSpeechSegment[]): Promise<void>;

  /** 上游 override suspend fun deleteChapter(bookUrl, chapterIndex) */
  deleteChapter(bookUrl: string, chapterIndex: number): Promise<void>;
}
