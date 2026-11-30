import { BookCharacterProfile } from '../../data/entities/BookCharacterProfile';
import {
  AiGenerateRequest,
  AiGenerationParams,
  AiMessage,
  AiMessageRole,
  AiReasoningLevel,
  AiTaskPresetConfig,
  AiTaskType,
} from '../model/AiModels';
import {
  CanonicalSpeechParagraph,
  ChapterSpeechSegment,
  ContentSplitPolicy,
  SpeechAnalysisMode,
  SpeechAnalysisStatus,
  SpeechEmotion,
  SpeechResolutionSource,
  SpeechRoleType,
  speechEmotionFromStorage,
} from '../../model/audio/ReadAloudTypes';
import { AiTextGateway } from '../gateway/AiTextGateway';
import { ChapterSpeechAnalysisResult } from './ResolveLocalSpeakersUseCase';
import { ChapterSpeechGateway } from './AnalyzeChapterSpeechUseCase';
import { ruleResolverVersion } from './PrepareChapterSpeechPlanUseCase';
import { AiProfileGateway } from './GenerateChapterSummaryUseCase';
import { md5Encode } from '../../utils/MD5Utils';
import { speechSegmentId } from '../model/readaloud/SpeechIdentity';

/**
 * 上游 domain/usecase/RefineSpeechWithAiUseCase.kt（430 行）的 1:1 落地。
 *
 * 「AI 精修朗读脚本」两种模式：
 *  - RuleWithAi：规则分段已经定好边界，AI 只逐段补 roleType/characterId/emotion/confidence，
 *    必须覆盖全部待判定段、segmentId 不得重复或未知、characterId 必须在档案里；
 *  - AiUnderstanding：按原子片段（AiSpeechAtomizer）让 AI 分组，组不得跨段、原子必须**有序且不重不漏**覆盖，
 *    然后按组合并成一个 ChapterSpeechSegment。
 * 另有 resolverVersion：把「规则版本 + 本文件版本 + 模式 + 模型 + 提示词哈希 + 人物修订」串成一个缓存键，
 * 且共用规则版前缀，AI 结果不会被误判成规则结果。
 *
 * TODO(接入)：
 *  1. help/readaloud/segment/AiSpeechAtomizer + AiSpeechAtom 未移植 → RefineSpeechAtomizerPort / RefineSpeechAtom；
 *  2. ChapterSpeechGateway 见 AnalyzeChapterSpeechUseCase 的同名端口（同一缺口）；
 *  3. BookKnowledgeGateway 产品有同名文件、签名未核对 → RefineSpeechKnowledgePort；
 *     BookCharacterProfile.STATUS_ACTIVE 无常量 → 字面量 1；
 *  4. SpeechRoleType 上游有 storageValue/fromStorage，本端枚举是静态字符串常量 → 本地 storageValue/fromStorage 映射函数；
 *  5. GSON.toJson/JsonParser → JSON.stringify / JSON.parse + 字段白名单；`require` → 抛错；
 *  6. `operator fun invoke` → invoke（同 RLS 口径）；`copy(...)` → 显式重建（规范模型无 copyWith）。
 */
export class RefineSpeechAtom {
  id: string;
  text: string;
  paragraphIndex: number;
  start: number;
  end: number;

  constructor(id: string, text: string, paragraphIndex: number, start: number, end: number) {
    this.id = id;
    this.text = text;
    this.paragraphIndex = paragraphIndex;
    this.start = start;
    this.end = end;
  }
}

export interface RefineSpeechAtomizerPort {
  atomize(paragraph: CanonicalSpeechParagraph): RefineSpeechAtom[];
}

export interface RefineSpeechKnowledgePort {
  getCharacterProfiles(bookUrl: string, limit: number): Promise<BookCharacterProfile[]>;
}

export class AiSegmentDecision {
  segmentId: string;
  roleType: string;
  characterId: string | null;
  emotion: string;
  confidence: number;

  constructor(segmentId: string, roleType: string, characterId: string | null, emotion: string,
    confidence: number) {
    this.segmentId = segmentId;
    this.roleType = roleType;
    this.characterId = characterId;
    this.emotion = emotion;
    this.confidence = confidence;
  }
}

export class AiAtomGroup {
  atomIds: string[];
  roleType: string;
  characterId: string | null;
  emotion: string;
  confidence: number;

  constructor(atomIds: string[], roleType: string, characterId: string | null, emotion: string,
    confidence: number) {
    this.atomIds = atomIds;
    this.roleType = roleType;
    this.characterId = characterId;
    this.emotion = emotion;
    this.confidence = confidence;
  }
}

interface RawDecisionEntry {
  segmentId?: string;
  atomIds?: string[];
  roleType?: string;
  characterId?: string | null;
  emotion?: string | null;
  confidence?: number | null;
}

interface RawDecisionRoot {
  segments?: RawDecisionEntry[];
}

export class RefineSpeechWithAiUseCase {
  static readonly VERSION: string = 'ai-speech-analysis-v1';
  static readonly MAX_CHUNK_CHARS: number = 6000;
  static readonly HYBRID_CONFIDENCE_THRESHOLD: number = 0.75;
  static readonly DEFAULT_PROMPT: string = 'Analyze fiction speech for text-to-speech. '
    + 'Distinguish narration, spoken dialogue, internal thought and unknown speech. '
    + 'Resolve speakers only from the supplied character IDs, infer emotion conservatively, '
    + 'and use null when uncertain.';
  /** 上游 BookCharacterProfile.STATUS_ACTIVE：产品实体无常量，先写字面量（见 TODO 3）。 */
  static readonly PROFILE_STATUS_ACTIVE: number = 1;

  private readonly aiProfileGateway: AiProfileGateway;
  private readonly aiTextGateway: AiTextGateway;
  private readonly bookKnowledgeGateway: RefineSpeechKnowledgePort;
  private readonly chapterSpeechGateway: ChapterSpeechGateway;
  private readonly atomizer: RefineSpeechAtomizerPort;

  constructor(aiProfileGateway: AiProfileGateway, aiTextGateway: AiTextGateway,
    bookKnowledgeGateway: RefineSpeechKnowledgePort, chapterSpeechGateway: ChapterSpeechGateway,
    atomizer: RefineSpeechAtomizerPort) {
    this.aiProfileGateway = aiProfileGateway;
    this.aiTextGateway = aiTextGateway;
    this.bookKnowledgeGateway = bookKnowledgeGateway;
    this.chapterSpeechGateway = chapterSpeechGateway;
    this.atomizer = atomizer;
  }

  /** 上游 resolverVersion：规则前缀 + 版本 + 模式 + 模型 + 提示词哈希 + 人物修订，冒号拼接。 */
  async resolverVersion(bookUrl: string, mode: string, policy: ContentSplitPolicy): Promise<string> {
    if (mode === SpeechAnalysisMode.Rule) {
      return ruleResolverVersion(policy);
    }
    const preset: AiTaskPresetConfig = await this.resolvePreset();
    const profiles: BookCharacterProfile[] = await this.activeProfiles(bookUrl);
    const sorted: BookCharacterProfile[] = profiles.slice()
      .sort((left: BookCharacterProfile, right: BookCharacterProfile): number =>
        left.id < right.id ? -1 : (left.id > right.id ? 1 : 0));
    let characterRevision: string = '';
    let first: boolean = true;
    for (const profile of sorted) {
      if (!first) {
        characterRevision += '|';
      }
      characterRevision += profile.id + ':' + profile.updatedAt;
      first = false;
    }
    const promptHash: string = md5Encode(this.systemPrompt(preset, mode));
    return [ruleResolverVersion(policy), RefineSpeechWithAiUseCase.VERSION,
      RefineSpeechWithAiUseCase.modeStorageValue(mode), preset.model.id, promptHash,
      md5Encode(characterRevision)].join(':');
  }

  /** 上游 operator fun invoke → invoke。 */
  async invoke(analysisResult: ChapterSpeechAnalysisResult, paragraphs: CanonicalSpeechParagraph[],
    mode: string, reasoningLevel: string = AiReasoningLevel.OFF,
    policy: ContentSplitPolicy, now: number = Date.now()): Promise<ChapterSpeechAnalysisResult> {
    if (mode === SpeechAnalysisMode.Rule) {
      return analysisResult;
    }
    if (mode === SpeechAnalysisMode.AiUnderstanding && analysisResult.fromCache
      && RefineSpeechWithAiUseCase.allLockedOrAi(analysisResult.segments)) {
      return analysisResult;
    }
    const profiles: BookCharacterProfile[] = await this.activeProfiles(analysisResult.analysis.bookUrl);
    const preset: AiTaskPresetConfig = await this.resolvePreset();
    let refined: ChapterSpeechSegment[] = [];
    if (mode === SpeechAnalysisMode.RuleWithAi) {
      refined = await this.completeRuleSegments(analysisResult, profiles, preset, reasoningLevel, now);
    } else {
      // 整段/整页划分下不能走原子理解（AiSpeechAtomizer 会按句末标点重拆，破坏「一段 = 一个播放单元」）；
      // 此时只补全说话人与情绪，边界仍由规则分段器保持。
      if (!policy.allowRoleSplits || RefineSpeechWithAiUseCase.anyUserLocked(analysisResult.segments)) {
        refined = await this.completeRuleSegments(analysisResult, profiles, preset, reasoningLevel, now);
      } else {
        refined = await this.understandAtoms(analysisResult, paragraphs, profiles, preset, reasoningLevel, now);
      }
    }
    let needsPartial: boolean = false;
    for (const segment of refined) {
      if (segment.characterId === null && (segment.roleType === SpeechRoleType.Character
        || segment.roleType === SpeechRoleType.Thought)) {
        needsPartial = true;
        break;
      }
    }
    const status: string = needsPartial ? SpeechAnalysisStatus.Partial : SpeechAnalysisStatus.Success;
    const analysis: ChapterSpeechAnalysis = RefineSpeechWithAiUseCase.copyAnalysis(analysisResult.analysis,
      status, '', now);
    await this.chapterSpeechGateway.saveAnalysis(analysis, refined);
    return new ChapterSpeechAnalysisResult(analysis, refined, false,
      analysisResult.characterPerformances);
  }

  private async completeRuleSegments(analysisResult: ChapterSpeechAnalysisResult,
    profiles: BookCharacterProfile[], preset: AiTaskPresetConfig, reasoningLevel: string,
    now: number): Promise<ChapterSpeechSegment[]> {
    const candidates: ChapterSpeechSegment[] = [];
    for (const segment of analysisResult.segments) {
      const lowConfidence: boolean = segment.confidence
        < RefineSpeechWithAiUseCase.HYBRID_CONFIDENCE_THRESHOLD;
      const unresolvedRole: boolean = segment.characterId === null
        && (segment.roleType === SpeechRoleType.Character || segment.roleType === SpeechRoleType.Thought);
      if (!segment.userLocked && segment.source !== SpeechResolutionSource.Ai
        && (lowConfidence || unresolvedRole)) {
        candidates.push(segment);
      }
    }
    if (candidates.length === 0) {
      return analysisResult.segments;
    }
    const updates: Map<string, AiSegmentDecision> = new Map<string, AiSegmentDecision>();
    const chunks: ChapterSpeechSegment[][] = RefineSpeechWithAiUseCase.chunkByTextLength(candidates,
      RefineSpeechWithAiUseCase.MAX_CHUNK_CHARS, (segment: ChapterSpeechSegment): string => segment.text);
    for (const chunk of chunks) {
      const payload: Map<string, Object> = new Map<string, Object>();
      payload.set('characters', RefineSpeechWithAiUseCase.profilesPromptValue(profiles));
      payload.set('segments', RefineSpeechWithAiUseCase.segmentsPromptValue(chunk));
      const decisions: AiSegmentDecision[] =
        this.parseSegmentDecisions(await this.generate(preset, SpeechAnalysisMode.RuleWithAi, payload,
          reasoningLevel));
      for (const decision of decisions) {
        let inChunk: boolean = false;
        for (const segment of chunk) {
          if (segment.id === decision.segmentId) {
            inChunk = true;
            break;
          }
        }
        if (!inChunk) {
          throw new Error('AI returned an unknown segmentId: ' + decision.segmentId);
        }
        if (updates.has(decision.segmentId)) {
          throw new Error('AI returned duplicate segmentId: ' + decision.segmentId);
        }
        updates.set(decision.segmentId, decision);
        if (decision.characterId !== null) {
          let known: boolean = false;
          for (const profile of profiles) {
            if (profile.id === decision.characterId) {
              known = true;
              break;
            }
          }
          if (!known) {
            throw new Error('AI returned an unknown characterId: ' + decision.characterId);
          }
        }
      }
      for (const segment of chunk) {
        if (!updates.has(segment.id)) {
          throw new Error('AI did not return every requested segment');
        }
      }
    }
    const profilesById: Map<string, BookCharacterProfile> = new Map<string, BookCharacterProfile>();
    for (const profile of profiles) {
      profilesById.set(profile.id, profile);
    }
    const result: ChapterSpeechSegment[] = [];
    for (const segment of analysisResult.segments) {
      let isCandidate: boolean = false;
      for (const candidate of candidates) {
        if (candidate.id === segment.id) {
          isCandidate = true;
          break;
        }
      }
      if (!isCandidate) {
        result.push(segment);
        continue;
      }
      const decision: AiSegmentDecision | undefined = updates.get(segment.id);
      const roleType: string = decision === undefined ? segment.roleType : decision.roleType;
      let character: BookCharacterProfile | undefined = undefined;
      if (decision !== undefined && decision.characterId !== null) {
        character = profilesById.get(decision.characterId);
      }
      const narrator: boolean = roleType === SpeechRoleType.Narrator;
      const copy: ChapterSpeechSegment = RefineSpeechWithAiUseCase.copySegment(segment, now);
      copy.roleType = roleType;
      copy.characterId = narrator ? null : (character === undefined ? null : character.id);
      copy.characterName = narrator ? '' : (character === undefined ? '' : character.name);
      copy.emotion = decision === undefined ? segment.emotion : decision.emotion;
      copy.confidence = decision === undefined ? segment.confidence : decision.confidence;
      copy.source = SpeechResolutionSource.Ai;
      result.push(copy);
    }
    return result;
  }

  private async understandAtoms(analysisResult: ChapterSpeechAnalysisResult,
    paragraphs: CanonicalSpeechParagraph[], profiles: BookCharacterProfile[],
    preset: AiTaskPresetConfig, reasoningLevel: string, now: number): Promise<ChapterSpeechSegment[]> {
    const atoms: RefineSpeechAtom[] = [];
    for (const paragraph of paragraphs) {
      for (const atom of this.atomizer.atomize(paragraph)) {
        atoms.push(atom);
      }
    }
    if (atoms.length === 0) {
      return analysisResult.segments;
    }
    const profilesById: Map<string, BookCharacterProfile> = new Map<string, BookCharacterProfile>();
    for (const profile of profiles) {
      profilesById.set(profile.id, profile);
    }
    const result: ChapterSpeechSegment[] = [];
    const chunks: RefineSpeechAtom[][] = RefineSpeechWithAiUseCase.chunkByTextLength(atoms,
      RefineSpeechWithAiUseCase.MAX_CHUNK_CHARS, (atom: RefineSpeechAtom): string => atom.text);
    for (const chunk of chunks) {
      const payload: Map<string, Object> = new Map<string, Object>();
      payload.set('characters', RefineSpeechWithAiUseCase.profilesPromptValue(profiles));
      payload.set('atoms', RefineSpeechWithAiUseCase.atomsPromptValue(chunk));
      const groups: AiAtomGroup[] =
        this.parseAtomGroups(await this.generate(preset, SpeechAnalysisMode.AiUnderstanding, payload,
          reasoningLevel));
      RefineSpeechWithAiUseCase.validateCoverage(chunk, groups);
      for (const group of groups) {
        if (group.characterId !== null && !profilesById.has(group.characterId)) {
          throw new Error('AI returned an unknown characterId');
        }
      }
      const atomsById: Map<string, RefineSpeechAtom> = new Map<string, RefineSpeechAtom>();
      for (const atom of chunk) {
        atomsById.set(atom.id, atom);
      }
      for (const group of groups) {
        const groupedAtoms: RefineSpeechAtom[] = [];
        for (const atomId of group.atomIds) {
          const atom: RefineSpeechAtom | undefined = atomsById.get(atomId);
          if (atom === undefined) {
            throw new Error('AI returned an unknown atomId: ' + atomId);
          }
          groupedAtoms.push(atom);
        }
        const paragraphIndexes: Set<number> = new Set<number>();
        for (const atom of groupedAtoms) {
          paragraphIndexes.add(atom.paragraphIndex);
        }
        if (paragraphIndexes.size !== 1) {
          throw new Error('AI cannot merge atoms across paragraphs');
        }
        const first: RefineSpeechAtom = groupedAtoms[0];
        const last: RefineSpeechAtom = groupedAtoms[groupedAtoms.length - 1];
        let paragraph: CanonicalSpeechParagraph | null = null;
        for (const candidate of paragraphs) {
          if (candidate.index === first.paragraphIndex) {
            paragraph = candidate;
            break;
          }
        }
        if (paragraph === null) {
          throw new Error('AI referenced an unknown paragraph');
        }
        let character: BookCharacterProfile | undefined = undefined;
        if (group.characterId !== null) {
          character = profilesById.get(group.characterId);
        }
        const narrator: boolean = group.roleType === SpeechRoleType.Narrator;
        const segment: ChapterSpeechSegment = new ChapterSpeechSegment();
        segment.id = speechSegmentId(analysisResult.analysis.id, first.paragraphIndex, first.start, last.end);
        segment.analysisId = analysisResult.analysis.id;
        segment.bookUrl = analysisResult.analysis.bookUrl;
        segment.chapterIndex = analysisResult.analysis.chapterIndex;
        segment.paragraphIndex = first.paragraphIndex;
        segment.start = first.start;
        segment.end = last.end;
        segment.chapterPosition = paragraph.chapterPosition + first.start;
        segment.text = paragraph.text.substring(first.start, last.end);
        segment.roleType = group.roleType;
        segment.characterId = narrator ? null : (character === undefined ? null : character.id);
        segment.characterName = narrator ? '' : (character === undefined ? '' : character.name);
        segment.emotion = group.emotion;
        segment.confidence = group.confidence;
        segment.source = SpeechResolutionSource.Ai;
        segment.createdAt = now;
        segment.updatedAt = now;
        result.push(segment);
      }
    }
    result.sort((left: ChapterSpeechSegment, right: ChapterSpeechSegment): number => {
      if (left.paragraphIndex !== right.paragraphIndex) {
        return left.paragraphIndex - right.paragraphIndex;
      }
      return left.start - right.start;
    });
    return result;
  }

  private async generate(preset: AiTaskPresetConfig, mode: string, payload: Map<string, Object>,
    reasoningLevel: string): Promise<string> {
    const messages: AiMessage[] = [
      new AiMessage(AiMessageRole.SYSTEM, this.systemPrompt(preset, mode)),
      new AiMessage(AiMessageRole.USER, RefineSpeechWithAiUseCase.payloadToJson(payload)),
    ];
    const request: AiGenerateRequest = new AiGenerateRequest(preset.model, messages,
      speechAnalysisParams(preset, reasoningLevel), [], null, null, null);
    const result = await this.aiTextGateway.generate(request);
    return result.text;
  }

  private async resolvePreset(): Promise<AiTaskPresetConfig> {
    let preset: AiTaskPresetConfig | null =
      await this.aiProfileGateway.getTaskPreset(AiTaskType.ANALYZE_SPEECH);
    if (preset === null) {
      preset = await this.aiProfileGateway.getTaskPreset(AiTaskType.CHAT);
    }
    if (preset === null) {
      throw new Error('No AI model configured for speech analysis');
    }
    return preset;
  }

  private async activeProfiles(bookUrl: string): Promise<BookCharacterProfile[]> {
    const all: BookCharacterProfile[] = await this.bookKnowledgeGateway.getCharacterProfiles(bookUrl, 200);
    const active: BookCharacterProfile[] = [];
    for (const profile of all) {
      if (profile.status === RefineSpeechWithAiUseCase.PROFILE_STATUS_ACTIVE) {
        active.push(profile);
      }
    }
    return active;
  }

  systemPrompt(preset: AiTaskPresetConfig, mode: string): string {
    let base: string = RefineSpeechWithAiUseCase.DEFAULT_PROMPT;
    if (preset.taskType === AiTaskType.ANALYZE_SPEECH && preset.promptTemplate.trim().length > 0) {
      base = preset.promptTemplate;
    }
    let prompt: string = base + '\nReturn only one JSON object. Never rewrite text and never invent IDs.';
    if (mode === SpeechAnalysisMode.RuleWithAi) {
      prompt += '\nReturn {"segments":[{"segmentId":string,"roleType":'
        + '"narrator|character|thought|unknown","characterId":string|null,'
        + '"emotion":"neutral|cheerful|sad|angry|fearful|surprised|disgusted|whispering|calm",'
        + '"confidence":number}]}. Return one decision for every input segment.';
    } else {
      prompt += '\nGroup every atom exactly once and in input order. Groups cannot cross paragraphs.'
        + '\nReturn {"segments":[{"atomIds":[string],"roleType":'
        + '"narrator|character|thought|unknown","characterId":string|null,'
        + '"emotion":"neutral|cheerful|sad|angry|fearful|surprised|disgusted|whispering|calm",'
        + '"confidence":number}]}.';
    }
    return prompt;
  }

  private parseSegmentDecisions(text: string): AiSegmentDecision[] {
    const root: RawDecisionRoot = RefineSpeechWithAiUseCase.parseRoot(text);
    const decisions: AiSegmentDecision[] = [];
    if (root.segments === undefined) {
      return decisions;
    }
    for (const item of root.segments) {
      decisions.push(new AiSegmentDecision(RefineSpeechWithAiUseCase.requiredString(item, 'segmentId'),
        RefineSpeechWithAiUseCase.roleTypeOf(item), RefineSpeechWithAiUseCase.optionalString(item, 'characterId'),
        RefineSpeechWithAiUseCase.emotionOf(item), RefineSpeechWithAiUseCase.confidenceOf(item)));
    }
    return decisions;
  }

  private parseAtomGroups(text: string): AiAtomGroup[] {
    const root: RawDecisionRoot = RefineSpeechWithAiUseCase.parseRoot(text);
    const groups: AiAtomGroup[] = [];
    if (root.segments === undefined) {
      return groups;
    }
    for (const item of root.segments) {
      const atomIds: string[] = [];
      if (item.atomIds !== undefined) {
        for (const atomId of item.atomIds) {
          atomIds.push(String(atomId));
        }
      }
      groups.push(new AiAtomGroup(atomIds, RefineSpeechWithAiUseCase.roleTypeOf(item),
        RefineSpeechWithAiUseCase.optionalString(item, 'characterId'),
        RefineSpeechWithAiUseCase.emotionOf(item), RefineSpeechWithAiUseCase.confidenceOf(item)));
    }
    return groups;
  }

  private static parseRoot(text: string): RawDecisionRoot {
    const start: number = text.indexOf('{');
    const end: number = text.lastIndexOf('}');
    if (start < 0 || end <= start) {
      throw new Error('AI returned invalid JSON');
    }
    try {
      return JSON.parse(text.substring(start, end + 1)) as RawDecisionRoot;
    } catch (err) {
      throw new Error('AI returned invalid JSON');
    }
  }

  private static roleTypeOf(item: RawDecisionEntry): string {
    const value: string = RefineSpeechWithAiUseCase.requiredString(item, 'roleType');
    const roleType: string | null = RefineSpeechWithAiUseCase.roleTypeFromStorage(value);
    if (roleType === null) {
      throw new Error('AI returned invalid roleType: ' + value);
    }
    return roleType;
  }

  private static emotionOf(item: RawDecisionEntry): string {
    const raw: string = RefineSpeechWithAiUseCase.optionalString(item, 'emotion');
    return SpeechEmotion[speechEmotionFromStorage(raw)];
  }

  private static confidenceOf(item: RawDecisionEntry): number {
    if (item.confidence === undefined || item.confidence === null) {
      return 0;
    }
    let value: number = item.confidence;
    if (!(value >= 0)) {
      value = 0;
    }
    return Math.min(Math.max(value, 0), 1);
  }

  private static requiredString(item: RawDecisionEntry, name: string): string {
    const value: string = RefineSpeechWithAiUseCase.optionalString(item, name);
    if (value.trim().length === 0) {
      throw new Error('AI response misses ' + name);
    }
    return value;
  }

  private static optionalString(item: RawDecisionEntry, name: string): string {
    if (name === 'segmentId') {
      return item.segmentId === undefined || item.segmentId === null ? '' : item.segmentId;
    }
    if (name === 'roleType') {
      return item.roleType === undefined || item.roleType === null ? '' : item.roleType;
    }
    if (name === 'characterId') {
      return item.characterId === undefined || item.characterId === null ? '' : item.characterId;
    }
    return '';
  }

  private static validateCoverage(atoms: RefineSpeechAtom[], groups: AiAtomGroup[]): void {
    if (groups.length === 0) {
      throw new Error('AI returned no speech groups');
    }
    const returned: string[] = [];
    for (const group of groups) {
      for (const atomId of group.atomIds) {
        returned.push(atomId);
      }
    }
    if (returned.length !== atoms.length) {
      throw new Error('AI atom coverage is incomplete, duplicated, or out of order');
    }
    for (let index: number = 0; index < atoms.length; index++) {
      if (returned[index] !== atoms[index].id) {
        throw new Error('AI atom coverage is incomplete, duplicated, or out of order');
      }
    }
  }

  private static modeStorageValue(mode: string): string {
    // 上游 SpeechAnalysisMode.storageValue；产品枚举是字符串常量，值本身即 storageValue。
    return mode;
  }

  private static roleTypeFromStorage(value: string): string | null {
    if (value === RefineSpeechWithAiUseCase.roleTypeStorage(SpeechRoleType.Narrator)) {
      return SpeechRoleType.Narrator;
    }
    if (value === RefineSpeechWithAiUseCase.roleTypeStorage(SpeechRoleType.Character)) {
      return SpeechRoleType.Character;
    }
    if (value === RefineSpeechWithAiUseCase.roleTypeStorage(SpeechRoleType.Thought)) {
      return SpeechRoleType.Thought;
    }
    if (value === RefineSpeechWithAiUseCase.roleTypeStorage(SpeechRoleType.Unknown)) {
      return SpeechRoleType.Unknown;
    }
    return null;
  }

  private static roleTypeStorage(roleType: string): string {
    // 上游 SpeechRoleType.storageValue；产品常量取小写名（见 model/audio/ReadAloudTypes.ets）
    if (roleType === SpeechRoleType.Narrator) {
      return 'narrator';
    }
    if (roleType === SpeechRoleType.Character) {
      return 'character';
    }
    if (roleType === SpeechRoleType.Thought) {
      return 'thought';
    }
    return 'unknown';
  }

  private static allLockedOrAi(segments: ChapterSpeechSegment[]): boolean {
    for (const segment of segments) {
      if (!segment.userLocked && segment.source !== SpeechResolutionSource.Ai) {
        return false;
      }
    }
    return true;
  }

  private static anyUserLocked(segments: ChapterSpeechSegment[]): boolean {
    for (const segment of segments) {
      if (segment.userLocked) {
        return true;
      }
    }
    return false;
  }

  private static chunkByTextLength<T>(items: T[], maxLength: number,
    text: (item: T) => string): T[][] {
    const result: T[][] = [];
    let current: T[] = [];
    let length: number = 0;
    for (const item of items) {
      const itemLength: number = text(item).length;
      if (current.length > 0 && length + itemLength > maxLength) {
        result.push(current);
        current = [];
        length = 0;
      }
      current.push(item);
      length += itemLength;
    }
    if (current.length > 0) {
      result.push(current);
    }
    return result;
  }

  private static copySegment(segment: ChapterSpeechSegment, now: number): ChapterSpeechSegment {
    const copy: ChapterSpeechSegment = new ChapterSpeechSegment();
    copy.id = segment.id;
    copy.analysisId = segment.analysisId;
    copy.bookUrl = segment.bookUrl;
    copy.chapterIndex = segment.chapterIndex;
    copy.paragraphIndex = segment.paragraphIndex;
    copy.start = segment.start;
    copy.end = segment.end;
    copy.chapterPosition = segment.chapterPosition;
    copy.text = segment.text;
    copy.roleType = segment.roleType;
    copy.characterId = segment.characterId;
    copy.characterName = segment.characterName;
    copy.emotion = segment.emotion;
    copy.confidence = segment.confidence;
    copy.source = segment.source;
    copy.userLocked = segment.userLocked;
    copy.createdAt = segment.createdAt;
    copy.updatedAt = now;
    return copy;
  }

  private static copyAnalysis(analysis: ChapterSpeechAnalysis, status: string, error: string,
    now: number): ChapterSpeechAnalysis {
    const copy: ChapterSpeechAnalysis = new ChapterSpeechAnalysis();
    copy.id = analysis.id;
    copy.bookUrl = analysis.bookUrl;
    copy.chapterIndex = analysis.chapterIndex;
    copy.contentHash = analysis.contentHash;
    copy.resolverVersion = analysis.resolverVersion;
    copy.characterRevision = analysis.characterRevision;
    copy.status = status;
    copy.error = error;
    copy.createdAt = analysis.createdAt;
    copy.updatedAt = now;
    return copy;
  }

  private static profilesPromptValue(profiles: BookCharacterProfile[]): Object[] {
    const items: Object[] = [];
    for (const profile of profiles) {
      const item: Map<string, Object> = new Map<string, Object>();
      item.set('characterId', profile.id);
      item.set('name', profile.name);
      item.set('aliasesJson', profile.aliasesJson);
      item.set('role', profile.role);
      item.set('voiceGender', profile.voiceGender);
      item.set('voiceAgeBand', profile.voiceAgeBand);
      item.set('personality', profile.personality);
      items.push(item);
    }
    return items;
  }

  private static segmentsPromptValue(segments: ChapterSpeechSegment[]): Object[] {
    const items: Object[] = [];
    for (const segment of segments) {
      const item: Map<string, Object> = new Map<string, Object>();
      item.set('segmentId', segment.id);
      item.set('text', segment.text);
      item.set('roleType', segment.roleType);
      item.set('characterId', segment.characterId);
      item.set('confidence', segment.confidence);
      items.push(item);
    }
    return items;
  }

  private static atomsPromptValue(atoms: RefineSpeechAtom[]): Object[] {
    const items: Object[] = [];
    for (const atom of atoms) {
      const item: Map<string, Object> = new Map<string, Object>();
      item.set('atomId', atom.id);
      item.set('text', atom.text);
      items.push(item);
    }
    return items;
  }

  private static payloadToJson(payload: Map<string, Object>): string {
    const root: Map<string, Object> = new Map<string, Object>();
    for (const key of payload.keys()) {
      root.set(key, payload.get(key) as Object);
    }
    return JSON.stringify(RefineSpeechWithAiUseCase.mapToPlain(root));
  }

  private static mapToPlain(value: Object): Object {
    if (value instanceof Map) {
      const map: Map<string, Object> = value as Map<string, Object>;
      const out: Map<string, Object> = new Map<string, Object>();
      for (const key of map.keys()) {
        out.set(key, RefineSpeechWithAiUseCase.mapToPlain(map.get(key) as Object));
      }
      const plain: Map<string, Object> = new Map<string, Object>();
      for (const key of out.keys()) {
        plain.set(key, out.get(key) as Object);
      }
      return plain;
    }
    if (Array.isArray(value)) {
      const list: Object[] = value as Object[];
      const out: Object[] = [];
      for (const item of list) {
        out.push(RefineSpeechWithAiUseCase.mapToPlain(item));
      }
      return out;
    }
    return value;
  }
}

/**
 * 上游 internal fun speechAnalysisParams：调用方的等级优先（preset 默认 MEDIUM 会逼出思考内容，
 * 让本任务的严格 JSON 契约失败）；AUTO 时交回 preset 决定。temperature 固定 0。
 */
export function speechAnalysisParams(preset: AiTaskPresetConfig,
  reasoningLevel: string): AiGenerationParams {
  const level: string = reasoningLevel === AiReasoningLevel.AUTO
    ? preset.params.reasoningLevel : reasoningLevel;
  return preset.params.withTemperature(0).withReasoningLevel(level);
}
