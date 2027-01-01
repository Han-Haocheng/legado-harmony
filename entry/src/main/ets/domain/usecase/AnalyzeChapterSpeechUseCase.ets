import { ContentSplitPolicy } from '../../model/audio/ReadAloudTypes';


import { RuleBasedSpeechSegmenter } from '../../help/audio/readaloud/segment/RuleBasedSpeechSegmenter';
import {
  speechAnalysisId,
  speechChapterContentHash,
  speechSegmentId,
} from '../model/readaloud/SpeechIdentity';
import {
  CanonicalSpeechParagraph,
  ChapterSpeechSegment,
  SpeechAnalysisStatus,
  SpeechRoleType,
  ChapterSpeechAnalysis,
  ChapterSpeechAnalysisResult
} from '../model/readaloud/ReadAloudSpeechModels';
import { ChapterSpeechGateway } from '../gateway/ChapterSpeechGateway';


/**
 * 上游 domain/usecase/AnalyzeChapterSpeechUseCase.kt（98 行）的 1:1 落地。
 *
 * 规则分段 + 缓存：先按 (bookUrl, chapterIndex, contentHash, resolverVersion) 查已存分析，
 * 命中 Success/Partial 直接回（fromCache=true，段从库里取）；否则用 RuleBasedSpeechSegmenter
 * 生成草稿 → 逐段落定 id（analysisId+段号+起止）→ 有需要解析说话人的段（Character/Thought）
 * 就标 Partial，否则 Success → 整份落库（analysis + segments）。
 *
 * 依赖（已收口）：ChapterSpeechGateway 从 canonical domain/gateway/ChapterSpeechGateway.ets import
 *   （上游 domain/gateway/ChapterSpeechGateway.kt，6 个方法；本文件只调用 getAnalysis/getSegments/saveAnalysis）。
 * TODO(接入)：
 *  1. ChapterSpeechAnalysis / ChapterSpeechAnalysisResult 均从规范位置 domain/model/readaloud/ReadAloudSpeechModels.ets import；
 *  2. `suspend` → `async`；`operator fun invoke` → `invoke`。
 */
export class AnalyzeChapterSpeechUseCase {
  private readonly chapterSpeechGateway: ChapterSpeechGateway;

  constructor(chapterSpeechGateway: ChapterSpeechGateway) {
    this.chapterSpeechGateway = chapterSpeechGateway;
  }

  async invoke(bookUrl: string, chapterIndex: number, paragraphs: CanonicalSpeechParagraph[],
    resolverVersion: string = RuleBasedSpeechSegmenter.VERSION, policy: ContentSplitPolicy,
    now: number = Date.now()): Promise<ChapterSpeechAnalysisResult> {
    const contentHash: string = speechChapterContentHash(paragraphs);
    const cached: ChapterSpeechAnalysis | null = await this.chapterSpeechGateway.getAnalysis(bookUrl,
      chapterIndex, contentHash, resolverVersion);
    if (cached !== null
      && (cached.status === SpeechAnalysisStatus.Success || cached.status === SpeechAnalysisStatus.Partial)) {
      return new ChapterSpeechAnalysisResult(cached,
        await this.chapterSpeechGateway.getSegments(cached.id), true);
    }

    const analysisId: string = speechAnalysisId(bookUrl, chapterIndex, contentHash, resolverVersion);
    const drafts = RuleBasedSpeechSegmenter.segment(paragraphs, policy);
    const segments: ChapterSpeechSegment[] = [];
    for (const draft of drafts) {
      const segment: ChapterSpeechSegment = new ChapterSpeechSegment();
      segment.id = speechSegmentId(analysisId, draft.paragraphIndex, draft.start, draft.end);
      segment.analysisId = analysisId;
      segment.bookUrl = bookUrl;
      segment.chapterIndex = chapterIndex;
      segment.paragraphIndex = draft.paragraphIndex;
      segment.start = draft.start;
      segment.end = draft.end;
      segment.chapterPosition = draft.chapterPosition;
      segment.text = draft.text;
      segment.roleType = draft.roleType;
      segment.emotion = draft.emotion;
      segment.confidence = draft.confidence;
      segment.source = draft.source;
      segment.createdAt = now;
      segment.updatedAt = now;
      segments.push(segment);
    }

    let needsSpeakerResolution: boolean = false;
    for (const segment of segments) {
      if (segment.roleType === SpeechRoleType.Character || segment.roleType === SpeechRoleType.Thought) {
        needsSpeakerResolution = true;
        break;
      }
    }
    const status: SpeechAnalysisStatus = needsSpeakerResolution
      ? SpeechAnalysisStatus.Partial : SpeechAnalysisStatus.Success;
    const analysis: ChapterSpeechAnalysis = new ChapterSpeechAnalysis();
    analysis.id = analysisId;
    analysis.bookUrl = bookUrl;
    analysis.chapterIndex = chapterIndex;
    analysis.contentHash = contentHash;
    analysis.resolverVersion = resolverVersion;
    analysis.characterRevision = '';
    analysis.status = status;
    analysis.createdAt = cached !== null ? cached.createdAt : now;
    analysis.updatedAt = now;
    await this.chapterSpeechGateway.saveAnalysis(analysis, segments);
    return new ChapterSpeechAnalysisResult(analysis, segments, false);
  }
}
