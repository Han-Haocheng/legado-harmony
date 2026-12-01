import { ChapterSpeechAnalysisEntity } from '../entities/ChapterSpeechAnalysisEntity';
import { ChapterSpeechSegmentEntity } from '../entities/ChapterSpeechSegmentEntity';

/**
 * ChapterSpeechDao 存储契约 —— 上游 data/dao/ChapterSpeechDao.kt（70 行，10 个成员）逐项复刻。
 *
 * 形态差异（沿用本端数据层约定，语义不动）：
 *  - suspend -> async（返回 Promise）；没有 Flow；
 *  - 上游多行 @Query 字符串拼接（"a" + "b"）在本端注释里还原成一行原文，
 *    实现类写 SQL 时按同一顺序拼接即可；
 *  - 四个 @Transaction 默认实现只留契约，实现体顺序写在各自注释里。
 */
export interface ChapterSpeechDao {
  /**
   * 上游 @Query("select * from chapter_speech_analysis where bookUrl = :bookUrl
   * and chapterIndex = :chapterIndex and contentHash = :contentHash
   * and resolverVersion = :resolverVersion limit 1")；返回 ChapterSpeechAnalysisEntity?
   */
  getAnalysis(bookUrl: string, chapterIndex: number, contentHash: string,
    resolverVersion: string): Promise<ChapterSpeechAnalysisEntity | null>;

  /** 上游 @Insert(onConflict = OnConflictStrategy.REPLACE) fun upsertAnalysis(analysis: ChapterSpeechAnalysisEntity) */
  upsertAnalysis(analysis: ChapterSpeechAnalysisEntity): Promise<void>;

  /** 上游 @Query("select * from chapter_speech_segments where analysisId = :analysisId order by paragraphIndex, start, end") */
  getSegments(analysisId: string): Promise<ChapterSpeechSegmentEntity[]>;

  /** 上游 @Insert(onConflict = OnConflictStrategy.REPLACE) fun upsertSegments(segments: List<ChapterSpeechSegmentEntity>) */
  upsertSegments(segments: ChapterSpeechSegmentEntity[]): Promise<void>;

  /** 上游 @Query("delete from chapter_speech_segments where analysisId = :analysisId") */
  deleteSegments(analysisId: string): Promise<void>;

  /** 上游 @Transaction 默认实现：deleteSegments(analysisId)；segments 非空时 upsertSegments(segments) */
  replaceSegments(analysisId: string, segments: ChapterSpeechSegmentEntity[]): Promise<void>;

  /** 上游 @Transaction 默认实现：upsertAnalysis(analysis); replaceSegments(analysis.id, segments) */
  saveAnalysis(analysis: ChapterSpeechAnalysisEntity,
    segments: ChapterSpeechSegmentEntity[]): Promise<void>;

  /** 上游 @Query("delete from chapter_speech_segments where bookUrl = :bookUrl and chapterIndex = :chapterIndex") */
  deleteChapterSegments(bookUrl: string, chapterIndex: number): Promise<void>;

  /** 上游 @Query("delete from chapter_speech_analysis where bookUrl = :bookUrl and chapterIndex = :chapterIndex") */
  deleteChapterAnalyses(bookUrl: string, chapterIndex: number): Promise<void>;

  /** 上游 @Transaction 默认实现：deleteChapterSegments(...); deleteChapterAnalyses(...) */
  deleteChapter(bookUrl: string, chapterIndex: number): Promise<void>;
}
