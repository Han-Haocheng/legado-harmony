import util from '@ohos.util';
import { AiArtifact } from '../../data/entities/AiArtifact';
import { BookCharacterProfile } from '../../data/entities/BookCharacterProfile';
import { AiArtifactGateway } from '../gateway/AiArtifactGateway';
import {
  AiGenerateRequest,
  AiGenerationParams,
  AiMessage,
  AiMessageRole,
  AiReasoningLevel,
  AiTaskPresetConfig,
  AiTaskType,
  AiToolContext,
} from '../model/AiModels';
import { AiStreamEvent, AiStreamEventContent, AiStreamEventReasoning, AiStreamEventToolCallDelta } from '../gateway/AiTextGateway';
import { md5Encode } from '../../utils/MD5Utils';
import { AiProfileGateway, AiToolAwareGenerationPort, CACHE_PROMPT_VERSION } from './GenerateChapterSummaryUseCase';

/**
 * 上游 domain/usecase/IdentifyBookCharactersUseCase.kt（236 行）的 1:1 落地。
 *
 * 「AI 识别人物」：让模型用只读工具自己翻已缓存章节 → 返回 JSON {characters:[...]} →
 * 逐个映射成 Candidate（声音池名必须来自用户声音池）→ 丢掉空名与 confidence < 0.65 → 同名去重 →
 * 结果既写 AiArtifact（供「最近一次识别」读取），又在 start() 里整串 JSON 交给任务托管；
 * save() 把候选合并进人物档案（别名去重、SOURCE_AI、保留既有 id 与 createdAt）。
 *
 * TODO(接入)：
 *  1. 上游 aiArtifactGateway.observeBookArtifacts(bookUrl, taskType) 是 Flow<List<AiArtifact>>，
 *     产品 AiArtifactGateway 只有 getCachedArtifact/upsertArtifact → AiArtifactObservationPort（取首个成功产物）；
 *  2. 上游 AiTaskManager.observeBookTask(bookUrl, taskType)（无 chapterIndex）与 AiTaskManagerPort 签名不同
 *     → 本文件单独声明 CharacterIdentifyTaskManagerPort，等 AiTaskManager 落地后统一；
 *  3. 上游 VoicePoolStore.enabledPoolNames()/poolNameOrEmpty() 未移植 → VoicePoolNamesPort；
 *  4. BookKnowledgeGateway 产品有同名文件但签名未核对 → BookKnowledgePort（getCharacterProfile/upsertCharacterProfile）；
 *  5. AiArtifact.STATUS_SUCCESS 产品实体无常量 → 字面量 1（与 GenerateChapterSummary 同口径）；
 *     BookCharacterProfile.SOURCE_AI 同样无常量 → 字面量 'ai'；
 *  6. GSON.toJson / fromJsonArray → JSON.stringify / JSON.parse + 字段白名单；
 *     `Flow<Progress>` → 回调式，`sealed interface Progress` → kind 常量类。
 */
export class CharacterCandidate {
  name: string;
  aliases: string[];
  voiceGender: string;
  voiceAgeBand: string;
  role: string;
  personality: string;
  summary: string;
  evidence: string;
  confidence: number;

  constructor(name: string, aliases: string[], voiceGender: string, voiceAgeBand: string, role: string,
    personality: string, summary: string, evidence: string, confidence: number) {
    this.name = name;
    this.aliases = aliases;
    this.voiceGender = voiceGender;
    this.voiceAgeBand = voiceAgeBand;
    this.role = role;
    this.personality = personality;
    this.summary = summary;
    this.evidence = evidence;
    this.confidence = confidence;
  }
}

export class IdentifyProgress {
  static readonly REASONING: string = 'reasoning';
  static readonly TOOL_CALL: string = 'toolCall';
  static readonly DONE: string = 'done';

  readonly kind: string;
  readonly text: string;
  readonly candidates: CharacterCandidate[];

  private constructor(kind: string, text: string, candidates: CharacterCandidate[]) {
    this.kind = kind;
    this.text = text;
    this.candidates = candidates;
  }

  static reasoning(text: string): IdentifyProgress {
    return new IdentifyProgress(IdentifyProgress.REASONING, text, []);
  }

  static toolCall(name: string): IdentifyProgress {
    return new IdentifyProgress(IdentifyProgress.TOOL_CALL, name, []);
  }

  static done(candidates: CharacterCandidate[]): IdentifyProgress {
    return new IdentifyProgress(IdentifyProgress.DONE, '', candidates);
  }
}

export interface AiArtifactObservationPort {
  observeBookArtifacts(bookUrl: string, taskType: string): Promise<AiArtifact[]>;
}

export interface CharacterIdentifyTaskManagerPort {
  observeTask(bookUrl: string, taskType: string): Promise<AiArtifact | null>;

  submit(artifact: AiArtifact, action: () => Promise<string>): Promise<string>;
}

export interface VoicePoolNamesPort {
  enabledPoolNames(): string[];

  /** 上游 VoicePoolStore.poolNameOrEmpty(raw)：不在池里的名字一律变空串。 */
  poolNameOrEmpty(raw: string | null): string;
}

export interface BookKnowledgePort {
  getCharacterProfile(bookUrl: string, idOrName: string): Promise<BookCharacterProfile | null>;

  upsertCharacterProfile(profile: BookCharacterProfile): Promise<void>;
}

interface RawCandidate {
  name?: string;
  aliases?: string[];
  voiceGender?: string;
  voiceAgeBand?: string;
  role?: string;
  personality?: string;
  summary?: string;
  evidence?: string;
  confidence?: number;
}

interface RawIdentifyResponse {
  characters?: RawCandidate[];
}

export class IdentifyBookCharactersUseCase {
  static readonly MIN_CONFIDENCE: number = 0.65;
  static readonly ARTIFACT_STATUS_SUCCESS: number = 1;
  static readonly PROFILE_SOURCE_AI: string = 'ai';

  private readonly aiProfileGateway: AiProfileGateway;
  private readonly aiToolAwareGenerationUseCase: AiToolAwareGenerationPort;
  private readonly aiArtifactGateway: AiArtifactGateway;
  private readonly artifactObservation: AiArtifactObservationPort;
  private readonly aiTaskManager: CharacterIdentifyTaskManagerPort;
  private readonly bookKnowledgeGateway: BookKnowledgePort;
  private readonly voicePools: VoicePoolNamesPort;

  constructor(aiProfileGateway: AiProfileGateway, aiToolAwareGenerationUseCase: AiToolAwareGenerationPort,
    aiArtifactGateway: AiArtifactGateway, artifactObservation: AiArtifactObservationPort,
    aiTaskManager: CharacterIdentifyTaskManagerPort, bookKnowledgeGateway: BookKnowledgePort,
    voicePools: VoicePoolNamesPort) {
    this.aiProfileGateway = aiProfileGateway;
    this.aiToolAwareGenerationUseCase = aiToolAwareGenerationUseCase;
    this.aiArtifactGateway = aiArtifactGateway;
    this.artifactObservation = artifactObservation;
    this.aiTaskManager = aiTaskManager;
    this.bookKnowledgeGateway = bookKnowledgeGateway;
    this.voicePools = voicePools;
  }

  /** 上游 identify：跑流，只取最后那次 Done 的候选。 */
  async identify(bookUrl: string, reasoningLevel: string = AiReasoningLevel.AUTO): Promise<CharacterCandidate[]> {
    let candidates: CharacterCandidate[] = [];
    await this.identifyStream(bookUrl, reasoningLevel, (progress: IdentifyProgress): void => {
      if (progress.kind === IdentifyProgress.DONE) {
        candidates = progress.candidates;
      }
    });
    return candidates;
  }

  /** 上游 loadLatest：取该任务最近一次「成功且 output 非空」的产物并解码。 */
  async loadLatest(bookUrl: string): Promise<CharacterCandidate[]> {
    const artifacts: AiArtifact[] =
      await this.artifactObservation.observeBookArtifacts(bookUrl, AiTaskType.IDENTIFY_CHARACTERS);
    let artifact: AiArtifact | null = null;
    for (const candidate of artifacts) {
      if (candidate.status === IdentifyBookCharactersUseCase.ARTIFACT_STATUS_SUCCESS
        && candidate.output !== null && candidate.output.trim().length > 0) {
        artifact = candidate;
        break;
      }
    }
    if (artifact === null) {
      return [];
    }
    return this.decodeCandidates(artifact.output);
  }

  async observeTask(bookUrl: string): Promise<AiArtifact | null> {
    return this.aiTaskManager.observeTask(bookUrl, AiTaskType.IDENTIFY_CHARACTERS);
  }

  async start(bookUrl: string, reasoningLevel: string = AiReasoningLevel.AUTO): Promise<string> {
    const identifyPreset: AiTaskPresetConfig | null =
      await this.aiProfileGateway.getTaskPreset(AiTaskType.IDENTIFY_CHARACTERS);
    let preset: AiTaskPresetConfig | null = identifyPreset;
    if (preset === null) {
      preset = await this.aiProfileGateway.getTaskPreset(AiTaskType.CHAT);
    }
    if (preset === null) {
      throw new Error('No AI model configured for character identification');
    }
    const prompt: string = (identifyPreset !== null && identifyPreset.promptTemplate.trim().length > 0)
      ? identifyPreset.promptTemplate : this.defaultPrompt(this.voicePools.enabledPoolNames());
    const now: number = Date.now();
    const contentHash: string = md5Encode(bookUrl);
    const promptHash: string = md5Encode(prompt + CACHE_PROMPT_VERSION);
    const artifact: AiArtifact = IdentifyBookCharactersUseCase.createArtifact(contentHash, promptHash, bookUrl,
      preset.model.id, now);
    return this.aiTaskManager.submit(artifact, async (): Promise<string> => {
      let candidates: CharacterCandidate[] = [];
      await this.identifyStream(bookUrl, reasoningLevel, (progress: IdentifyProgress): void => {
        if (progress.kind === IdentifyProgress.DONE) {
          candidates = progress.candidates;
        }
      });
      return IdentifyBookCharactersUseCase.encodeCandidates(candidates);
    });
  }

  decodeCandidates(output: string | null): CharacterCandidate[] {
    if (output === null) {
      return [];
    }
    let raw: RawCandidate[];
    try {
      const parsed: RawCandidate[] = JSON.parse(output) as RawCandidate[];
      if (!Array.isArray(parsed)) {
        return [];
      }
      raw = parsed;
    } catch (err) {
      return [];
    }
    return IdentifyBookCharactersUseCase.toCandidates(raw, this.voicePools);
  }

  /** 上游 identifyStream：流式产出 Reasoning/ToolCall，结束后解析并落产物，最后一条 Done。 */
  async identifyStream(bookUrl: string, reasoningLevel: string,
    onProgress: (progress: IdentifyProgress) => void): Promise<void> {
    const identifyPreset: AiTaskPresetConfig | null =
      await this.aiProfileGateway.getTaskPreset(AiTaskType.IDENTIFY_CHARACTERS);
    let preset: AiTaskPresetConfig | null = identifyPreset;
    if (preset === null) {
      preset = await this.aiProfileGateway.getTaskPreset(AiTaskType.CHAT);
    }
    if (preset === null) {
      throw new Error('No AI model configured for character identification');
    }
    const prompt: string = (identifyPreset !== null && identifyPreset.promptTemplate.trim().length > 0)
      ? identifyPreset.promptTemplate : this.defaultPrompt(this.voicePools.enabledPoolNames());
    let response: string = '';
    await this.aiToolAwareGenerationUseCase.generateStream(this.buildRequest(preset, prompt, bookUrl,
      reasoningLevel), (event: AiStreamEvent): void => {
      if (event instanceof AiStreamEventContent) {
        const content: AiStreamEventContent = event as AiStreamEventContent;
        response += content.text;
      } else if (event instanceof AiStreamEventReasoning) {
        const reasoning: AiStreamEventReasoning = event as AiStreamEventReasoning;
        onProgress(IdentifyProgress.reasoning(reasoning.text));
      } else if (event instanceof AiStreamEventToolCallDelta) {
        const delta: AiStreamEventToolCallDelta = event as AiStreamEventToolCallDelta;
        const name: string | null = delta.name;
        if (name !== null && name.trim().length > 0) {
          onProgress(IdentifyProgress.toolCall(name));
        }
      }
    });

    const jsonStart: number = response.indexOf('{');
    const jsonEnd: number = response.lastIndexOf('}');
    if (jsonStart < 0 || jsonEnd <= jsonStart) {
      throw new Error('Character identification did not return a JSON object');
    }
    let root: RawIdentifyResponse;
    try {
      root = JSON.parse(response.substring(jsonStart, jsonEnd + 1)) as RawIdentifyResponse;
    } catch (err) {
      throw new Error('Character identification did not return a JSON object');
    }
    const candidates: CharacterCandidate[] = IdentifyBookCharactersUseCase.toCandidates(
      root.characters === undefined ? [] : root.characters, this.voicePools);

    const now: number = Date.now();
    const contentHash: string = md5Encode(bookUrl);
    const promptHash: string = md5Encode(prompt + CACHE_PROMPT_VERSION);
    const artifact: AiArtifact = IdentifyBookCharactersUseCase.createArtifact(contentHash, promptHash, bookUrl,
      preset.model.id, now);
    artifact.status = IdentifyBookCharactersUseCase.ARTIFACT_STATUS_SUCCESS;
    artifact.output = IdentifyBookCharactersUseCase.encodeCandidates(candidates);
    await this.aiArtifactGateway.upsertArtifact(artifact);
    onProgress(IdentifyProgress.done(candidates));
  }

  /** 上游 save：逐个候选合并进人物档案（别名去重、保留既有 id/createdAt、source=ai）。 */
  async save(bookUrl: string, candidates: CharacterCandidate[]): Promise<void> {
    for (const candidate of candidates) {
      const existing: BookCharacterProfile | null =
        await this.bookKnowledgeGateway.getCharacterProfile(bookUrl, candidate.name);
      const mergedAliases: string[] = [];
      if (existing !== null) {
        const existingAliases: string[] = IdentifyBookCharactersUseCase.decodeAliases(existing.aliasesJson);
        for (const alias of existingAliases) {
          mergedAliases.push(alias);
        }
      }
      for (const alias of candidate.aliases) {
        mergedAliases.push(alias);
      }
      const trimmed: string[] = [];
      for (const alias of mergedAliases) {
        const value: string = alias.trim();
        if (value.length > 0 && trimmed.indexOf(value) < 0) {
          trimmed.push(value);
        }
      }
      const now: number = Date.now();
      const profile: BookCharacterProfile = new BookCharacterProfile();
      profile.id = existing !== null && existing.id.length > 0 ? existing.id : util.generateRandomUUID(true);
      profile.bookUrl = bookUrl;
      profile.name = candidate.name;
      profile.aliasesJson = JSON.stringify(trimmed);
      profile.role = candidate.role;
      profile.voiceGender = candidate.voiceGender;
      profile.voiceAgeBand = candidate.voiceAgeBand;
      profile.personality = candidate.personality;
      profile.summary = candidate.summary;
      profile.source = IdentifyBookCharactersUseCase.PROFILE_SOURCE_AI;
      profile.confidence = candidate.confidence;
      profile.createdAt = existing !== null ? existing.createdAt : now;
      profile.updatedAt = now;
      await this.bookKnowledgeGateway.upsertCharacterProfile(profile);
    }
  }

  /**
   * 上游 defaultPrompt：voiceAgeBand 一栏列的是用户的声音池名（模型只能从这些里选），
   * 空池降级成 "unknown"。
   */
  defaultPrompt(poolNames: string[]): string {
    const pools: string[] = [];
    for (const name of poolNames) {
      if (name.trim().length > 0 && pools.indexOf(name) < 0) {
        pools.push(name);
      }
    }
    const poolText: string = pools.length === 0 ? 'unknown' : pools.join('|');
    return 'You identify stable fictional characters from downloaded local chapters.'
      + ' Use read-only tools to list and read cached chapters and inspect existing characters.'
      + ' Return JSON only: {"characters":[{"name":string,"aliases":[string],'
      + '"voiceGender":"male|female|unknown","voiceAgeBand":"' + poolText + '",'
      + '"role":"male_lead|female_lead|male_supporting|female_supporting|","personality":string,'
      + '"summary":string,"evidence":string,"confidence":number}]}.'
      + ' voiceAgeBand is the character\'s voice pool: copy one of the listed names exactly.'
      + ' Do not include pronouns, generic titles, or one-off passers-by.'
      + ' Use unknown instead of guessing gender.'
      + ' Do not create duplicates of existing names or aliases.';
  }

  private buildRequest(preset: AiTaskPresetConfig, prompt: string, bookUrl: string,
    reasoningLevel: string): AiGenerateRequest {
    const messages: AiMessage[] = [
      new AiMessage(AiMessageRole.SYSTEM, prompt),
      new AiMessage(AiMessageRole.USER, '识别本书已下载章节中的人物。请先用工具读取已缓存章节，再只返回要求的 JSON。'),
    ];
    // 上游 preset.params.copy(temperature = 0f, reasoningLevel = takeUnless(AUTO) ?: preset 值)
    const params: AiGenerationParams = preset.params.withTemperature(0)
      .withReasoningLevel(reasoningLevel === AiReasoningLevel.AUTO
        ? preset.params.reasoningLevel : reasoningLevel);
    return new AiGenerateRequest(preset.model, messages, params, [],
      new AiToolContext(bookUrl, null, null, null), null, null);
  }

  private static toCandidates(raw: RawCandidate[], voicePools: VoicePoolNamesPort): CharacterCandidate[] {
    const candidates: CharacterCandidate[] = [];
    const seen: Set<string> = new Set<string>();
    for (const item of raw) {
      const name: string = item.name === undefined ? '' : item.name.trim();
      if (name.length === 0) {
        continue;
      }
      let confidence: number = item.confidence === undefined ? 0 : item.confidence;
      if (!(confidence >= 0)) {
        confidence = 0;
      }
      confidence = Math.min(Math.max(confidence, 0), 1);
      if (confidence < IdentifyBookCharactersUseCase.MIN_CONFIDENCE) {
        continue;
      }
      if (seen.has(name)) {
        continue;
      }
      seen.add(name);
      const aliases: string[] = [];
      if (item.aliases !== undefined) {
        for (const alias of item.aliases) {
          aliases.push(alias === undefined || alias === null ? '' : String(alias).trim());
        }
      }
      candidates.push(new CharacterCandidate(name, aliases,
        item.voiceGender === undefined ? 'unknown' : item.voiceGender,
        voicePools.poolNameOrEmpty(item.voiceAgeBand === undefined ? null : item.voiceAgeBand),
        item.role === undefined ? '' : item.role,
        item.personality === undefined ? '' : item.personality,
        item.summary === undefined ? '' : item.summary,
        item.evidence === undefined ? '' : item.evidence,
        confidence));
    }
    return candidates;
  }

  /** 上游 AiArtifact(...) 的构造（产品实体只有字段赋值，没有位置构造/工厂）。 */
  private static createArtifact(contentHash: string, promptHash: string, bookUrl: string,
    modelProfileId: string, now: number): AiArtifact {
    const artifact: AiArtifact = new AiArtifact();
    artifact.id = contentHash + '_' + AiTaskType.IDENTIFY_CHARACTERS + '_' + promptHash + '_' + modelProfileId;
    artifact.taskType = AiTaskType.IDENTIFY_CHARACTERS;
    artifact.bookUrl = bookUrl;
    artifact.contentHash = contentHash;
    artifact.promptHash = promptHash;
    artifact.modelProfileId = modelProfileId;
    artifact.createdAt = now;
    artifact.updatedAt = now;
    return artifact;
  }

  private static encodeCandidates(candidates: CharacterCandidate[]): string {
    const items: RawCandidate[] = [];
    for (const candidate of candidates) {
      const item: RawCandidate = {};
      item.name = candidate.name;
      item.aliases = candidate.aliases;
      item.voiceGender = candidate.voiceGender;
      item.voiceAgeBand = candidate.voiceAgeBand;
      item.role = candidate.role;
      item.personality = candidate.personality;
      item.summary = candidate.summary;
      item.evidence = candidate.evidence;
      item.confidence = candidate.confidence;
      items.push(item);
    }
    return JSON.stringify(items);
  }

  private static decodeAliases(aliasesJson: string): string[] {
    try {
      const parsed: string[] = JSON.parse(aliasesJson) as string[];
      return Array.isArray(parsed) ? parsed : [];
    } catch (err) {
      return [];
    }
  }
}
