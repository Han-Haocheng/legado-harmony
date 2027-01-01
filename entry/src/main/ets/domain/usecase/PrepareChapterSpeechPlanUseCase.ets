import {
  AiReasoningLevel,
} from '../model/AiModels';
import { ContentSplitPolicy } from '../../model/audio/ReadAloudTypes';
import { AnalyzeChapterSpeechUseCase } from './AnalyzeChapterSpeechUseCase';
import { ResolveLocalSpeakersUseCase } from './ResolveLocalSpeakersUseCase';
import { BuildSpeechPlanUseCase } from './BuildSpeechPlanUseCase';
import { RuleBasedSpeechSegmenter } from '../../help/audio/readaloud/segment/RuleBasedSpeechSegmenter';
import {
  CanonicalSpeechParagraph,
  ChapterSpeechSegment,
  CharacterPerformanceProfile,
  SpeechAnalysisMode,
  SpeechPlanItem,
  ChapterSpeechAnalysisResult
} from '../model/readaloud/ReadAloudSpeechModels';


/**
 * 上游 domain/usecase/PrepareChapterSpeechPlanUseCase.kt（93 行）的 1:1 落地。
 *
 * 朗读会话的编排层：解析器版本决定走纯规则还是 AI 增强 → 分析（带动画/分段）→ 本地说话人解析
 * （角色库变更时刷新）→ 非规则模式再叠加 AI 精修（失败退回本地结果，绝不因精修失败中断朗读）
 * → 交给 BuildSpeechPlan 产出最终朗读计划。任何一步的失败回退都按上游 runCatching.getOrDefault 处理。
 *
 * TODO(接入)：
 *  1. 上游 RefineSpeechWithAiUseCase 未移植 → 本文件声明 RefineSpeechWithAiPort（resolverVersion + invoke），
 *     调用点与降级语义按上游写死；该用例落地后换 import；
 *  2. 上游 `operator fun invoke` → `invoke`；`suspend` → `async`；
 *  3. 上游顶层函数 ruleResolverVersion / isRuleResolverVersion 一并移植为导出函数（版本号里带划分方式 identifier，
 *     否则切换划分方式会命中旧缓存，这是上游注释点明的坑）；
 *  4. ContentSplitPolicy 现有两份（model/audio/ReadAloudTypes 与 domain/model/readaloud/ReadAloudContentSplit），
 *     全树实际用的是前者（ContentSplitter / ReadAloudAudioDownloader 都从这里 import），本文件跟随。
 */
export interface RefineSpeechWithAiPort {
  resolverVersion(bookUrl: string, mode: SpeechAnalysisMode, policy: ContentSplitPolicy): Promise<string>;

  invoke(analysisResult: ChapterSpeechAnalysisResult, paragraphs: CanonicalSpeechParagraph[],
    mode: SpeechAnalysisMode, reasoningLevel: AiReasoningLevel,
    policy: ContentSplitPolicy): Promise<ChapterSpeechAnalysisResult>;
}

export class PrepareChapterSpeechPlanUseCase {
  private readonly analyzeChapterSpeech: AnalyzeChapterSpeechUseCase;
  private readonly resolveLocalSpeakers: ResolveLocalSpeakersUseCase;
  private readonly refineSpeechWithAi: RefineSpeechWithAiPort;
  private readonly buildSpeechPlan: BuildSpeechPlanUseCase;

  constructor(analyzeChapterSpeech: AnalyzeChapterSpeechUseCase,
    resolveLocalSpeakers: ResolveLocalSpeakersUseCase, refineSpeechWithAi: RefineSpeechWithAiPort,
    buildSpeechPlan: BuildSpeechPlanUseCase) {
    this.analyzeChapterSpeech = analyzeChapterSpeech;
    this.resolveLocalSpeakers = resolveLocalSpeakers;
    this.refineSpeechWithAi = refineSpeechWithAi;
    this.buildSpeechPlan = buildSpeechPlan;
  }

  async invoke(bookUrl: string, chapterIndex: number, paragraphs: CanonicalSpeechParagraph[],
    preferredDefaultVoiceId: string | null, analysisMode: SpeechAnalysisMode,
    analysisReasoningLevel: AiReasoningLevel, useMultiSpeaker: boolean,
    policy: ContentSplitPolicy): Promise<SpeechPlanItem[]> {
    if (paragraphs.length === 0) {
      return [];
    }
    const requestedMode: SpeechAnalysisMode = analysisMode;
    const ruleVersion: string = ruleResolverVersion(policy);
    let resolverVersion: string = ruleVersion;
    if (requestedMode !== SpeechAnalysisMode.Rule) {
      try {
        resolverVersion = await this.refineSpeechWithAi.resolverVersion(bookUrl, requestedMode, policy);
      } catch (err) {
        // 上游 runCatching.getOrDefault(ruleVersion)：拿不到 AI 版本就退回规则版本
        resolverVersion = ruleVersion;
      }
    }
    const effectiveMode: SpeechAnalysisMode = isRuleResolverVersion(resolverVersion, policy)
      ? SpeechAnalysisMode.Rule : requestedMode;
    const analysis: ChapterSpeechAnalysisResult = await this.analyzeChapterSpeech.invoke(bookUrl,
      chapterIndex, paragraphs, resolverVersion, policy);
    const locallyResolved: ChapterSpeechAnalysisResult =
      await this.resolveLocalSpeakers.invoke(analysis, paragraphs);
    let resolved: ChapterSpeechAnalysisResult = locallyResolved;
    if (effectiveMode !== SpeechAnalysisMode.Rule) {
      try {
        resolved = await this.refineSpeechWithAi.invoke(locallyResolved, paragraphs, effectiveMode,
          analysisReasoningLevel, policy);
      } catch (err) {
        // 上游 runCatching.getOrDefault(locallyResolved)：精修失败保留本地结果
        resolved = locallyResolved;
      }
    }
    const characterPerformances: Map<string, CharacterPerformanceProfile> = new Map();
    for (const profile of resolved.characterPerformances) {
      characterPerformances.set(profile.characterId, profile);
    }
    const segments: ChapterSpeechSegment[] = resolved.segments;
    return this.buildSpeechPlan.build(bookUrl, segments, preferredDefaultVoiceId, characterPerformances,
      useMultiSpeaker);
  }
}

/** 纯规则分段的分析标识；内容划分方式会改变切分结果，必须参与版本号（上游注释点明的坑）。 */
export function ruleResolverVersion(policy: ContentSplitPolicy): string {
  return RuleBasedSpeechSegmenter.VERSION + ':' + policy.identifier;
}

/** 判断某个解析器版本是否就是该划分方式下的纯规则分段。 */
export function isRuleResolverVersion(resolverVersion: string, policy: ContentSplitPolicy): boolean {
  return resolverVersion === ruleResolverVersion(policy);
}
