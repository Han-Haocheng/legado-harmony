import { BookCharacterProfile } from '../../data/entities/BookCharacterProfile';
import {
  CanonicalSpeechParagraph,
  ChapterSpeechSegment,
  CharacterPerformanceProfile,
  SpeechAnalysisStatus,
  SpeechResolutionSource,
  SpeechRoleType,
} from '../../model/audio/ReadAloudTypes';
import { ChapterSpeechAnalysis } from '../../data/repository/ChapterSpeechRepository';

/**
 * 上游 domain/usecase/ResolveLocalSpeakersUseCase.kt（106 行）的 1:1 落地。
 *
 * 用角色档案（只看 status == ACTIVE）解析段落说话人；characterRevision 不变就直接复用缓存结果。
 * 用户手改过（userLocked）或非 Local 来源的片段不被重置；重置时 confidence 压到 0.72、来源降为 Rule。
 * 解析后仍有 Character/Thought 片段 → 整章状态 Partial，否则 Success。
 *
 * TODO(接入) 四处：
 *  1. 上游 domain/model/readaloud 的 ChapterSpeechAnalysis / ChapterSpeechAnalysisResult / SpeakerCharacter
 *     产品树没有 → 在本文件内联投影（只含本用例读写的字段，完整定义待 readaloud 模型整体落地）；
 *  2. 上游 help/readaloud/resolve/LocalCharacterSpeakerResolver 未移植 → 端口（含 VERSION 与 resolve 算法）；
 *  3. 上游 SpeechIdentity.characterRevision 用 SHA-256；产品只有 MD5 → 先用「原文拼接」生成稳定键，
 *     语义上唯一但**与上游缓存键不同**，SHA-256 工具落地后改回摘要；
 *  4. 上游 GSON.fromJsonArray<String>(aliasesJson) → JSON.parse（非法 JSON 当空数组，等同于上游 getOrNull().orEmpty()）。
 */
export class ChapterSpeechAnalysisResult {
  analysis: ChapterSpeechAnalysis;
  segments: ChapterSpeechSegment[];
  fromCache: boolean;
  characterPerformances: CharacterPerformanceProfile[];

  constructor(analysis: ChapterSpeechAnalysis, segments: ChapterSpeechSegment[], fromCache: boolean,
    characterPerformances: CharacterPerformanceProfile[] = []) {
    this.analysis = analysis;
    this.segments = segments;
    this.fromCache = fromCache;
    this.characterPerformances = characterPerformances;
  }
}

export class SpeakerCharacter {
  id: string;
  name: string;
  aliases: string[];
  role: string;
  voiceGender: string;
  voiceAgeBand: string;
  updatedAt: number;

  constructor(id: string, name: string, aliases: string[], role: string, voiceGender: string,
    voiceAgeBand: string, updatedAt: number) {
    this.id = id;
    this.name = name;
    this.aliases = aliases;
    this.role = role;
    this.voiceGender = voiceGender;
    this.voiceAgeBand = voiceAgeBand;
    this.updatedAt = updatedAt;
  }
}

export interface LocalCharacterSpeakerResolverPort {
  version(): string;

  resolve(paragraphs: CanonicalSpeechParagraph[], segments: ChapterSpeechSegment[],
    characters: SpeakerCharacter[]): ChapterSpeechSegment[];
}

export interface SpeakerKnowledgePort {
  getCharacterProfiles(bookUrl: string, limit: number): Promise<BookCharacterProfile[]>;
}

export interface ChapterSpeechPort {
  saveAnalysis(analysis: ChapterSpeechAnalysis, segments: ChapterSpeechSegment[]): Promise<void>;
}

export class ResolveLocalSpeakersUseCase {
  /** 上游 BookCharacterProfile.STATUS_ACTIVE */
  static readonly STATUS_ACTIVE: number = 1;

  private readonly bookKnowledgeGateway: SpeakerKnowledgePort;
  private readonly chapterSpeechGateway: ChapterSpeechPort;
  private readonly resolver: LocalCharacterSpeakerResolverPort;

  constructor(bookKnowledgeGateway: SpeakerKnowledgePort, chapterSpeechGateway: ChapterSpeechPort,
    resolver: LocalCharacterSpeakerResolverPort) {
    this.bookKnowledgeGateway = bookKnowledgeGateway;
    this.chapterSpeechGateway = chapterSpeechGateway;
    this.resolver = resolver;
  }

  async invoke(analysisResult: ChapterSpeechAnalysisResult, paragraphs: CanonicalSpeechParagraph[],
    now: number = Date.now()): Promise<ChapterSpeechAnalysisResult> {
    const profiles: BookCharacterProfile[] =
      await this.bookKnowledgeGateway.getCharacterProfiles(analysisResult.analysis.bookUrl, 200);
    const active: BookCharacterProfile[] = [];
    for (const profile of profiles) {
      if (profile.status === ResolveLocalSpeakersUseCase.STATUS_ACTIVE) {
        active.push(profile);
      }
    }
    const characters: SpeakerCharacter[] = [];
    const characterPerformances: CharacterPerformanceProfile[] = [];
    for (const profile of active) {
      characters.push(new SpeakerCharacter(profile.id, profile.name,
        ResolveLocalSpeakersUseCase.parseAliases(profile.aliasesJson), profile.role,
        profile.voiceGender, profile.voiceAgeBand, profile.updatedAt));
      characterPerformances.push(ResolveLocalSpeakersUseCase.makePerformanceProfile(profile));
    }
    const characterRevision: string = this.resolver.version() + ':'
      + ResolveLocalSpeakersUseCase.characterRevision(characters);
    if (analysisResult.analysis.characterRevision === characterRevision) {
      return new ChapterSpeechAnalysisResult(analysisResult.analysis, analysisResult.segments, true,
        characterPerformances);
    }

    const resetSegments: ChapterSpeechSegment[] = [];
    for (const segment of analysisResult.segments) {
      if (segment.source === SpeechResolutionSource.Local && !segment.userLocked) {
        const reset: ChapterSpeechSegment = ResolveLocalSpeakersUseCase.copySegment(segment);
        reset.characterId = null;
        reset.characterName = '';
        reset.confidence = Math.min(segment.confidence, 0.72);
        reset.source = SpeechResolutionSource.Rule;
        resetSegments.push(reset);
      } else {
        resetSegments.push(segment);
      }
    }
    const resolved: ChapterSpeechSegment[] =
      this.resolver.resolve(paragraphs, resetSegments, characters);
    let needsResolution: boolean = false;
    for (const segment of resolved) {
      if (segment.roleType === SpeechRoleType.Character || segment.roleType === SpeechRoleType.Thought) {
        needsResolution = true;
        break;
      }
    }
    const status: SpeechAnalysisStatus = needsResolution
      ? SpeechAnalysisStatus.Partial : SpeechAnalysisStatus.Success;
    const previous: ChapterSpeechAnalysis = analysisResult.analysis;
    const analysis: ChapterSpeechAnalysis = new ChapterSpeechAnalysis();
    analysis.id = previous.id;
    analysis.bookUrl = previous.bookUrl;
    analysis.chapterIndex = previous.chapterIndex;
    analysis.contentHash = previous.contentHash;
    analysis.resolverVersion = previous.resolverVersion;
    analysis.characterRevision = characterRevision;
    analysis.status = status;
    analysis.error = previous.error;
    analysis.createdAt = previous.createdAt;
    analysis.updatedAt = now;
    await this.chapterSpeechGateway.saveAnalysis(analysis, resolved);
    return new ChapterSpeechAnalysisResult(analysis, resolved, false, characterPerformances);
  }

  /** 上游 SpeechIdentity.characterRevision（本端用原文拼接替代 SHA-256，见 TOD0 3） */
  private static characterRevision(characters: SpeakerCharacter[]): string {
    const parts: string[] = [];
    for (const character of characters) {
      parts.push(character.id + '\u0000' + character.name + '\u0000' + character.aliases.join('\u0001')
        + '\u0000' + character.role + '\u0000' + character.voiceGender + '\u0000'
        + character.voiceAgeBand + '\u0000' + character.updatedAt);
    }
    return parts.join('\u0002');
  }

  private static parseAliases(aliasesJson: string): string[] {
    try {
      const parsed: object = JSON.parse(aliasesJson) as object;
      if (!Array.isArray(parsed)) {
        return [];
      }
      const result: string[] = [];
      for (const item of parsed as object[]) {
        if (typeof item === 'string') {
          result.push(item as string);
        }
      }
      return result;
    } catch (err) {
      return [];
    }
  }

  /** 规范模型只有字段+默认值（无位置构造参数），用私有 make 助手，不改规范类。 */
  private static makePerformanceProfile(profile: BookCharacterProfile): CharacterPerformanceProfile {
    const performance: CharacterPerformanceProfile = new CharacterPerformanceProfile();
    performance.characterId = profile.id;
    performance.role = profile.role;
    performance.voiceGender = profile.voiceGender;
    performance.voiceAgeBand = profile.voiceAgeBand;
    performance.personality = profile.personality;
    performance.updatedAt = profile.updatedAt;
    return performance;
  }

  private static copySegment(segment: ChapterSpeechSegment): ChapterSpeechSegment {
    const copy: ChapterSpeechSegment = new ChapterSpeechSegment();
    copy.id = segment.id;
    copy.analysisId = segment.analysisId;
    copy.bookUrl = segment.bookUrl;
    copy.chapterIndex = segment.chapterIndex;
    copy.paragraphIndex = segment.paragraphIndex;
    copy.start = segment.start;
    copy.end = segment.end;
    copy.text = segment.text;
    copy.roleType = segment.roleType;
    copy.characterId = segment.characterId;
    copy.characterName = segment.characterName;
    copy.confidence = segment.confidence;
    copy.source = segment.source;
    copy.userLocked = segment.userLocked;
    return copy;
  }
}
