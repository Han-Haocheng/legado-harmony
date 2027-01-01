import {
  ChapterSpeechAnalysis,
  ChapterSpeechSegment
} from '../model/readaloud/ReadAloudSpeechModels';

/**
 * ChapterSpeechGateway —— 上游 domain/gateway/ChapterSpeechGateway.kt（22 行，6 个方法）逐项复刻。
 *
 * 形态差异：suspend -> async（Promise）；List<T> -> T[]；String? -> string | null。
 */
export interface ChapterSpeechGateway {
  /** 上游 suspend fun getAnalysis(bookUrl: String, chapterIndex: Int, contentHash: String, resolverVersion: String): ChapterSpeechAnalysis? */
  getAnalysis(bookUrl: string, chapterIndex: number, contentHash: string,
    resolverVersion: string): Promise<ChapterSpeechAnalysis | null>;

  /** 上游 suspend fun upsertAnalysis(analysis: ChapterSpeechAnalysis) */
  upsertAnalysis(analysis: ChapterSpeechAnalysis): Promise<void>;

  /** 上游 suspend fun saveAnalysis(analysis: ChapterSpeechAnalysis, segments: List<ChapterSpeechSegment>) */
  saveAnalysis(analysis: ChapterSpeechAnalysis, segments: ChapterSpeechSegment[]): Promise<void>;

  /** 上游 suspend fun getSegments(analysisId: String): List<ChapterSpeechSegment> */
  getSegments(analysisId: string): Promise<ChapterSpeechSegment[]>;

  /** 上游 suspend fun replaceSegments(analysisId: String, segments: List<ChapterSpeechSegment>) */
  replaceSegments(analysisId: string, segments: ChapterSpeechSegment[]): Promise<void>;

  /** 上游 suspend fun deleteChapter(bookUrl: String, chapterIndex: Int) */
  deleteChapter(bookUrl: string, chapterIndex: number): Promise<void>;
}
