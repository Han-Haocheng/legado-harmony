import {
  ChapterSpeechSegment, CharacterPerformanceProfile, ReadAloudVoice, SpeechPlanItem, SpeechRoleType
} from '../../model/audio/ReadAloudTypes';
import { BookVoiceBinding } from '../model/readaloud/BookVoiceBinding';

/** 旁白/兜底音色选择（上游 domain/model/readaloud/SpeechVoiceSelection 的最小投影） */
export interface SpeechVoiceSelection {
  /** 上游命名是 voice（不是 primary） */
  voice: ReadAloudVoice | null;
  fallbackVoices: ReadAloudVoice[];
}

/**
 * 音色数据源（上游 domain/gateway/ReadAloudVoiceGateway 的最小投影）。
 *
 * 依赖方向 kept：usecase → 接口；AppModule / help/audio 侧做适配，不直接摸全局单例。
 * W8 的播放侧没有 DI，也可以把这两个方法的返回值直接当参数传（见 buildWithData）。
 */
export interface ReadAloudVoiceSource {
  getEnabledVoices(): Promise<ReadAloudVoice[]>;
  getBindings(bookUrl: string): Promise<BookVoiceBinding[]>;
}

/** 绑定表键：上游用 Pair(subjectType, subjectId)，ArkTS 用带分隔符的字符串 */
const BINDING_KEY_SEPARATOR: string = '|';

/**
 * 上游 domain/usecase/BuildSpeechPlanUseCase.kt（179 行）逐行复刻：音色选择 / 多角色路由。
 *
 * 三处最容易改错、已按上游原样保留的语义：
 *  1. 默认音色只认「朗读引擎与音色」里选中的那一个；配音页的旁白绑定属于多角色那一层，
 *     关掉多角色时不能被它顶替（否则关了多角色，旁白还是配音页那个人）。
 *  2. 关闭多角色时不接管音色：primary = defaultVoice（可能为 null，交给播放侧落引擎默认）；
 *     fallbackVoices 为空。
 *  3. Character / Thought 的优先级：角色专属绑定 > 角色类别音色 > 性别兜底 > unknown > 旁白 > 默认。
 *
 * 数据来源：上游在构造参数收 gateway；本端按 Lead 的口径改成端口接口 ReadAloudVoiceSource，
 * 另提供 buildWithData 纯函数入口给没有 DI 的调用方（W8 的播放侧）。
 */
export class BuildSpeechPlanUseCase {
  private readonly voiceSource: ReadAloudVoiceSource | null;

  constructor(voiceSource: ReadAloudVoiceSource | null = null) {
    this.voiceSource = voiceSource;
  }

  /** 标题用的旁白音色（渲染在正文之外，不参与正则角色覆盖） */
  async narrationVoice(bookUrl: string, preferredDefaultVoiceId: string | null = null,
    useMultiSpeaker: boolean = true): Promise<SpeechVoiceSelection> {
    const source: ReadAloudVoiceSource = this.requireSource();
    const voices: ReadAloudVoice[] = await source.getEnabledVoices();
    const bindings: BookVoiceBinding[] = await source.getBindings(bookUrl);
    return BuildSpeechPlanUseCase.narrationVoiceOf(voices, bindings, preferredDefaultVoiceId, useMultiSpeaker);
  }

  /** 主入口：上游 operator fun invoke(...) */
  async build(bookUrl: string, segments: ChapterSpeechSegment[],
    preferredDefaultVoiceId: string | null = null,
    characterPerformances: Map<string, CharacterPerformanceProfile> = new Map<string, CharacterPerformanceProfile>(),
    useMultiSpeaker: boolean = true): Promise<SpeechPlanItem[]> {
    const source: ReadAloudVoiceSource = this.requireSource();
    const voices: ReadAloudVoice[] = await source.getEnabledVoices();
    const bindings: BookVoiceBinding[] = await source.getBindings(bookUrl);
    return BuildSpeechPlanUseCase.buildWithData(voices, bindings, segments, preferredDefaultVoiceId,
      characterPerformances, useMultiSpeaker);
  }

  /** 纯函数入口：不依赖端口，调用方自己给数据（W8 播放侧用这个） */
  static buildWithData(voices: ReadAloudVoice[], bindings: BookVoiceBinding[],
    segments: ChapterSpeechSegment[], preferredDefaultVoiceId: string | null = null,
    characterPerformances: Map<string, CharacterPerformanceProfile> = new Map<string, CharacterPerformanceProfile>(),
    useMultiSpeaker: boolean = true): SpeechPlanItem[] {
    const voicesById: Map<string, ReadAloudVoice> = BuildSpeechPlanUseCase.indexVoices(voices);
    const bindingMap: Map<string, BookVoiceBinding> = BuildSpeechPlanUseCase.indexBindings(bindings);
    const narrator: ReadAloudVoice | null = BuildSpeechPlanUseCase.boundVoice(bindingMap, voicesById,
      BookVoiceBinding.SUBJECT_NARRATOR, BookVoiceBinding.SUBJECT_NARRATOR);
    const unknown: ReadAloudVoice | null = BuildSpeechPlanUseCase.boundVoice(bindingMap, voicesById,
      BookVoiceBinding.SUBJECT_UNKNOWN, BookVoiceBinding.SUBJECT_UNKNOWN);
    const defaultVoice: ReadAloudVoice | null = preferredDefaultVoiceId === null
      ? null : (voicesById.get(preferredDefaultVoiceId) ?? null);
    const narration: SpeechVoiceSelection = BuildSpeechPlanUseCase.narrationVoiceOf(voices, bindings,
      preferredDefaultVoiceId, useMultiSpeaker);
    const plan: SpeechPlanItem[] = [];
    for (const segment of segments) {
      const performance: CharacterPerformanceProfile | null = segment.characterId === null
        ? null : (characterPerformances.get(segment.characterId) ?? null);
      const roleSubject: string | null = performance === null ? null : BuildSpeechPlanUseCase.roleSubject(performance);
      const roleVoice: ReadAloudVoice | null = roleSubject === null ? null
        : BuildSpeechPlanUseCase.boundVoice(bindingMap, voicesById, roleSubject, roleSubject);
      const gender: string | null = performance === null ? null : BuildSpeechPlanUseCase.resolvedGender(performance);
      const genderFallback: ReadAloudVoice | null = BuildSpeechPlanUseCase.genderVoice(bindingMap, voicesById, gender);
      let primary: ReadAloudVoice | null;
      if (!useMultiSpeaker) {
        primary = defaultVoice;
      } else {
        const characterVoice: ReadAloudVoice | null = segment.characterId === null ? null
          : BuildSpeechPlanUseCase.boundVoice(bindingMap, voicesById, BookVoiceBinding.SUBJECT_CHARACTER,
            segment.characterId);
        if (segment.roleType === SpeechRoleType.Character || segment.roleType === SpeechRoleType.Thought) {
          primary = BuildSpeechPlanUseCase.firstNonNull(characterVoice, roleVoice, genderFallback, unknown,
            narrator, defaultVoice);
        } else if (segment.roleType === SpeechRoleType.Unknown) {
          primary = BuildSpeechPlanUseCase.firstNonNull(unknown, narrator, defaultVoice);
        } else {
          primary = narration.voice;
        }
      }
      const fallbackVoices: ReadAloudVoice[] = BuildSpeechPlanUseCase.fallbackOf(segment, useMultiSpeaker,
        narration, roleVoice, genderFallback, unknown, narrator, defaultVoice, primary);
      const item: SpeechPlanItem = new SpeechPlanItem();
      item.segment = segment;
      item.voice = primary;
      item.fallbackVoices = fallbackVoices;
      item.characterPerformance = performance;
      plan.push(item);
    }
    return plan;
  }

  static narrationVoiceOf(voices: ReadAloudVoice[], bindings: BookVoiceBinding[],
    preferredDefaultVoiceId: string | null, useMultiSpeaker: boolean): SpeechVoiceSelection {
    const voicesById: Map<string, ReadAloudVoice> = BuildSpeechPlanUseCase.indexVoices(voices);
    const bindingMap: Map<string, BookVoiceBinding> = BuildSpeechPlanUseCase.indexBindings(bindings);
    const narrator: ReadAloudVoice | null = BuildSpeechPlanUseCase.boundVoice(bindingMap, voicesById,
      BookVoiceBinding.SUBJECT_NARRATOR, BookVoiceBinding.SUBJECT_NARRATOR);
    const defaultVoice: ReadAloudVoice | null = preferredDefaultVoiceId === null
      ? null : (voicesById.get(preferredDefaultVoiceId) ?? null);
    const primary: ReadAloudVoice | null = useMultiSpeaker
      ? BuildSpeechPlanUseCase.firstNonNull(narrator, defaultVoice) : defaultVoice;
    const fallback: ReadAloudVoice[] = [];
    if (useMultiSpeaker) {
      const candidates: ReadAloudVoice[] = [];
      if (narrator !== null) {
        candidates.push(narrator);
      }
      if (defaultVoice !== null) {
        candidates.push(defaultVoice);
      }
      for (const candidate of BuildSpeechPlanUseCase.distinctById(candidates)) {
        if (primary !== null && candidate.id === primary.id) {
          continue;
        }
        fallback.push(candidate);
      }
    }
    const selection: SpeechVoiceSelection = { voice: primary, fallbackVoices: fallback };
    return selection;
  }

  // ---------- 内部工具（逐条对应上游私有扩展） ----------

  private requireSource(): ReadAloudVoiceSource {
    if (this.voiceSource === null) {
      throw new Error('BuildSpeechPlanUseCase 未注入 ReadAloudVoiceSource；纯函数用法请调 buildWithData');
    }
    return this.voiceSource;
  }

  private static fallbackOf(segment: ChapterSpeechSegment, useMultiSpeaker: boolean,
    narration: SpeechVoiceSelection, roleVoice: ReadAloudVoice | null, genderFallback: ReadAloudVoice | null,
    unknown: ReadAloudVoice | null, narrator: ReadAloudVoice | null, defaultVoice: ReadAloudVoice | null,
    primary: ReadAloudVoice | null): ReadAloudVoice[] {
    if (segment.roleType === SpeechRoleType.Narrator) {
      return narration.fallbackVoices;
    }
    if (!useMultiSpeaker) {
      return [];
    }
    const candidates: ReadAloudVoice[] = [];
    if (roleVoice !== null) {
      candidates.push(roleVoice);
    }
    if (genderFallback !== null) {
      candidates.push(genderFallback);
    }
    if (unknown !== null) {
      candidates.push(unknown);
    }
    if (narrator !== null) {
      candidates.push(narrator);
    }
    if (defaultVoice !== null) {
      candidates.push(defaultVoice);
    }
    const result: ReadAloudVoice[] = [];
    for (const candidate of BuildSpeechPlanUseCase.distinctById(candidates)) {
      if (primary !== null && candidate.id === primary.id) {
        continue;
      }
      result.push(candidate);
    }
    return result;
  }

  private static indexVoices(voices: ReadAloudVoice[]): Map<string, ReadAloudVoice> {
    const map: Map<string, ReadAloudVoice> = new Map<string, ReadAloudVoice>();
    for (const voice of voices) {
      map.set(voice.id, voice);
    }
    return map;
  }

  private static indexBindings(bindings: BookVoiceBinding[]): Map<string, BookVoiceBinding> {
    const map: Map<string, BookVoiceBinding> = new Map<string, BookVoiceBinding>();
    for (const binding of bindings) {
      map.set(binding.subjectType + BINDING_KEY_SEPARATOR + binding.subjectId, binding);
    }
    return map;
  }

  /** 上游 Map.voice(subjectType, subjectId, voicesById)：按绑定取音色，读不到就是 null */
  private static boundVoice(bindings: Map<string, BookVoiceBinding>, voices: Map<string, ReadAloudVoice>,
    subjectType: string, subjectId: string): ReadAloudVoice | null {
    const binding: BookVoiceBinding | undefined = bindings.get(subjectType + BINDING_KEY_SEPARATOR + subjectId);
    if (binding === undefined) {
      return null;
    }
    return voices.get(binding.voiceId) ?? null;
  }

  private static genderVoice(bindings: Map<string, BookVoiceBinding>, voices: Map<string, ReadAloudVoice>,
    gender: string | null): ReadAloudVoice | null {
    if (gender === 'male') {
      return BuildSpeechPlanUseCase.boundVoice(bindings, voices, BookVoiceBinding.SUBJECT_UNKNOWN_MALE,
        BookVoiceBinding.SUBJECT_UNKNOWN_MALE);
    }
    if (gender === 'female') {
      return BuildSpeechPlanUseCase.boundVoice(bindings, voices, BookVoiceBinding.SUBJECT_UNKNOWN_FEMALE,
        BookVoiceBinding.SUBJECT_UNKNOWN_FEMALE);
    }
    return null;
  }

  /** 上游 CharacterPerformanceProfile.roleSubject()：只有四类主要角色才有类别音色 */
  private static roleSubject(profile: CharacterPerformanceProfile): string | null {
    const role: string = profile.role;
    if (role === BookVoiceBinding.SUBJECT_MALE_LEAD || role === BookVoiceBinding.SUBJECT_FEMALE_LEAD
      || role === BookVoiceBinding.SUBJECT_MALE_SUPPORTING || role === BookVoiceBinding.SUBJECT_FEMALE_SUPPORTING) {
      return role;
    }
    return null;
  }

  /** 上游 CharacterPerformanceProfile.resolvedGender()：先看显式性别，再看角色类别兜底 */
  private static resolvedGender(profile: CharacterPerformanceProfile): string | null {
    if (profile.voiceGender === 'male' || profile.voiceGender === 'female') {
      return profile.voiceGender;
    }
    const role: string = profile.role;
    if (role === BookVoiceBinding.SUBJECT_MALE_LEAD || role === BookVoiceBinding.SUBJECT_MALE_SUPPORTING) {
      return 'male';
    }
    if (role === BookVoiceBinding.SUBJECT_FEMALE_LEAD || role === BookVoiceBinding.SUBJECT_FEMALE_SUPPORTING) {
      return 'female';
    }
    return null;
  }

  private static firstNonNull(...candidates: (ReadAloudVoice | null)[]): ReadAloudVoice | null {
    for (const candidate of candidates) {
      if (candidate !== null) {
        return candidate;
      }
    }
    return null;
  }

  private static distinctById(voices: ReadAloudVoice[]): ReadAloudVoice[] {
    const seen: Set<string> = new Set<string>();
    const result: ReadAloudVoice[] = [];
    for (const voice of voices) {
      if (seen.has(voice.id)) {
        continue;
      }
      seen.add(voice.id);
      result.push(voice);
    }
    return result;
  }
}
