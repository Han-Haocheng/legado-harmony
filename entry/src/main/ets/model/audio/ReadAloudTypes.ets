import { ReadAloudContentSplitMode } from '../../help/config/settings/SettingsEnums';

/**
 * 朗读 / TTS 领域模型（ArkTS 侧）。
 *
 * 上游对照（逐字段搬运，字段名 / 默认值 / 语义一致）：
 *   domain/model/readaloud/ReadAloudSpeechModels.kt
 *   domain/model/readaloud/SpeechEmotion.kt
 *   domain/model/readaloud/ReadAloudSessionState.kt
 *   domain/model/readaloud/ReadAloudPlaybackQueue.kt（ReadAloudPlaybackInfo / Cue / Cursor）
 *   domain/model/readaloud/ReadAloudStartPosition.kt
 *   domain/model/ReadAloud.kt（PlaybackTimer）
 *   domain/model/settings/ReadAloudSettings.kt（ReadAloudContentSplitMode / ReadAloudTimerMode）
 *
 * 为什么这些类型放在 model/audio 而不是 domain/model/readaloud：
 *   本批次（W7）的文件域是 service/audio、model/audio、help/audio、model/tts；domain/ 还没有
 *   朗读类型的所有者。为了不越域、也不让朗读侧被阻塞，先在本文件里落一份与上游同形同名的
 *   类型；等 domain/model/readaloud 有 owner 时整文件平移到 domain/model/readaloud/*.ets，
 *   文件名与类名都不用改（导入路径除外）。切换点见 INVENTORY.md §6。
 *
 * 与上游的三处差异，都是平台边界：
 *   1. Kotlin data class 的 copy(...) 在 ArkTS 里用 clone() + 就地赋值代替；调用点等价。
 *   2. Long 一律是 number（ArkTS 无 64 位整型）；时间戳仍取 Date.now()。
 *   3. 上游 enum 的 storageValue 继续保留：它要落库、要进 JSON，不能改成枚举序号。
 */

/** 上游 domain/model/readaloud/SpeechEmotion.kt */
export enum SpeechEmotion {
  Neutral = 'neutral',
  Cheerful = 'cheerful',
  Sad = 'sad',
  Angry = 'angry',
  Fearful = 'fearful',
  Surprised = 'surprised',
  Disgusted = 'disgusted',
  Whispering = 'whispering',
  Calm = 'calm',
}

/** 上游 SpeechEmotion.Companion.fromStorage：大小写不敏感，未知值回中性。 */
export function speechEmotionFromStorage(value: string): SpeechEmotion {
  const all: SpeechEmotion[] = [
    SpeechEmotion.Neutral, SpeechEmotion.Cheerful, SpeechEmotion.Sad, SpeechEmotion.Angry,
    SpeechEmotion.Fearful, SpeechEmotion.Surprised, SpeechEmotion.Disgusted,
    SpeechEmotion.Whispering, SpeechEmotion.Calm,
  ];
  for (const item of all) {
    if (item.toLowerCase() === value.toLowerCase()) {
      return item;
    }
  }
  return SpeechEmotion.Neutral;
}

/** 上游 ReadAloudSpeechModels.kt: enum SpeechRoleType */
export enum SpeechRoleType {
  Narrator = 'narrator',
  Character = 'character',
  Thought = 'thought',
  Unknown = 'unknown',
}

/** 上游 SpeechRoleType.Companion.fromStorage */
export function speechRoleTypeFromStorage(value: string): SpeechRoleType {
  switch (value) {
    case 'narrator':
      return SpeechRoleType.Narrator;
    case 'character':
      return SpeechRoleType.Character;
    case 'thought':
      return SpeechRoleType.Thought;
    default:
      return SpeechRoleType.Unknown;
  }
}

/** 上游 ReadAloudSpeechModels.kt: enum SpeechResolutionSource */
export enum SpeechResolutionSource {
  Rule = 'rule',
  Local = 'local',
  Ai = 'ai',
  User = 'user',
  Fallback = 'fallback',
}

/** 上游 SpeechResolutionSource.Companion.fromStorage */
export function speechResolutionSourceFromStorage(value: string): SpeechResolutionSource {
  switch (value) {
    case 'rule':
      return SpeechResolutionSource.Rule;
    case 'local':
      return SpeechResolutionSource.Local;
    case 'ai':
      return SpeechResolutionSource.Ai;
    case 'user':
      return SpeechResolutionSource.User;
    default:
      return SpeechResolutionSource.Fallback;
  }
}

/** 上游 ReadAloudSpeechModels.kt: enum SpeechAnalysisStatus */
export enum SpeechAnalysisStatus {
  Pending = 'pending',
  Running = 'running',
  Success = 'success',
  Partial = 'partial',
  Failed = 'failed',
}

/** 上游 SpeechAnalysisStatus.Companion.fromStorage */
export function speechAnalysisStatusFromStorage(value: string): SpeechAnalysisStatus {
  switch (value) {
    case 'pending':
      return SpeechAnalysisStatus.Pending;
    case 'running':
      return SpeechAnalysisStatus.Running;
    case 'success':
      return SpeechAnalysisStatus.Success;
    case 'partial':
      return SpeechAnalysisStatus.Partial;
    default:
      return SpeechAnalysisStatus.Failed;
  }
}

/** 上游 ReadAloudSpeechModels.kt: enum SpeechAnalysisMode */
export enum SpeechAnalysisMode {
  Rule = 'rule',
  RuleWithAi = 'rule_with_ai',
  AiUnderstanding = 'ai_understanding',
}

/** 上游 SpeechAnalysisMode.Companion.fromStorage */
export function speechAnalysisModeFromStorage(value: string): SpeechAnalysisMode {
  switch (value) {
    case 'rule_with_ai':
      return SpeechAnalysisMode.RuleWithAi;
    case 'ai_understanding':
      return SpeechAnalysisMode.AiUnderstanding;
    default:
      return SpeechAnalysisMode.Rule;
  }
}

/** 上游 ReadAloudSpeechModels.kt: data class ReadAloudVoice */
export class ReadAloudVoice {
  static readonly ENGINE_SYSTEM: string = 'system';
  static readonly ENGINE_HTTP: string = 'http';
  static readonly ENGINE_CLOUD: string = 'cloud_tts';
  static readonly MANAGED_BY_USER: string = 'user';
  static readonly MANAGED_BY_CONFIGURED_TTS: string = 'configured_tts';
  static readonly MANAGED_BY_HTTP_SOURCE_CATALOG: string = 'http_source_catalog';

  id: string = '';
  engineType: string = ReadAloudVoice.ENGINE_SYSTEM;
  engineId: string = '';
  speakerId: string = '';
  displayName: string = '';
  traitsJson: string = '[]';
  emotionCatalogJson: string = '[]';
  managedBy: string = ReadAloudVoice.MANAGED_BY_USER;
  enabled: boolean = true;
  available: boolean = true;
  /** 用户主动排除：不进候选、不参与选音，但行要留着。 */
  excluded: boolean = false;
  revision: number = 0;
  createdAt: number = Date.now();
  updatedAt: number = Date.now();

  clone(): ReadAloudVoice {
    const v = new ReadAloudVoice();
    v.id = this.id;
    v.engineType = this.engineType;
    v.engineId = this.engineId;
    v.speakerId = this.speakerId;
    v.displayName = this.displayName;
    v.traitsJson = this.traitsJson;
    v.emotionCatalogJson = this.emotionCatalogJson;
    v.managedBy = this.managedBy;
    v.enabled = this.enabled;
    v.available = this.available;
    v.excluded = this.excluded;
    v.revision = this.revision;
    v.createdAt = this.createdAt;
    v.updatedAt = this.updatedAt;
    return v;
  }
}

/** 上游 ReadAloudSpeechModels.kt: data class ReadAloudEngineSelection */
export class ReadAloudEngineSelection {
  engineType: string = ReadAloudVoice.ENGINE_SYSTEM;
  engineId: string = '';
  speakerId: string = '';
  displayName: string = '';

}

/** 上游 ReadAloudPlaybackQueue.kt: data class ReadAloudPlaybackInfo */
export class ReadAloudPlaybackInfo {
  chapterPosition: number = 0;
  chapterLength: number = 0;
  text: string = '';
  engineName: string = '';
  characterName: string = '';
  roleType: SpeechRoleType = SpeechRoleType.Narrator;
  chapterTitle: string = '';
  chapterIndex: number = -1;
}

/** 上游 ReadAloudPlaybackQueue.kt: data class ReadAloudPlaybackCursor */
export class ReadAloudPlaybackCursor {
  cueIndex: number = 0;
  offset: number = 0;

  constructor(cueIndex: number = 0, offset: number = 0) {
    this.cueIndex = cueIndex;
    this.offset = offset;
  }
}

/** 上游 ReadAloudSessionState.kt: enum ReadAloudSessionStatus */
export enum ReadAloudSessionStatus {
  Idle = 'idle',
  Playing = 'playing',
  Paused = 'paused',
}

/** 上游 ReadAloudSessionState.kt: data class ReadAloudSessionState */
export class ReadAloudSessionState {
  status: ReadAloudSessionStatus = ReadAloudSessionStatus.Idle;
  playback: ReadAloudPlaybackInfo = new ReadAloudPlaybackInfo();
  timerMinutes: number = 0;
  timerChapters: number = 0;
  /** 朗读位置是否跟随当前显示页；用户手动翻页/跳章后脱离，回到朗读位置或新会话时恢复。 */
  followReadAloudPosition: boolean = true;
}

/** 上游 ReadAloudSpeechModels.kt: data class CanonicalSpeechParagraph */
export class CanonicalSpeechParagraph {
  index: number = 0;
  text: string = '';
  chapterPosition: number = 0;

  constructor(index: number = 0, text: string = '', chapterPosition: number = 0) {
    this.index = index;
    this.text = text;
    this.chapterPosition = chapterPosition;
  }
}

/** 上游 ReadAloudSpeechModels.kt: data class SpeechSegmentDraft */
export class SpeechSegmentDraft {
  paragraphIndex: number = 0;
  start: number = 0;
  end: number = 0;
  chapterPosition: number = 0;
  text: string = '';
  roleType: SpeechRoleType = SpeechRoleType.Narrator;
  confidence: number = 0;
  emotion: string = '';
  source: SpeechResolutionSource = SpeechResolutionSource.Rule;
}

/** 上游 ReadAloudSpeechModels.kt: data class ChapterSpeechSegment */
export class ChapterSpeechSegment {
  id: string = '';
  analysisId: string = '';
  bookUrl: string = '';
  chapterIndex: number = 0;
  paragraphIndex: number = 0;
  start: number = 0;
  end: number = 0;
  chapterPosition: number = 0;
  text: string = '';
  roleType: SpeechRoleType = SpeechRoleType.Narrator;
  characterId: string | null = null;
  characterName: string = '';
  emotion: string = '';
  /** 只作用于这一段的变声器预设名（正文胶囊那一栏设的），空 = 跟随角色全局。 */
  voiceEffect: string = '';
  confidence: number = 0;
  source: SpeechResolutionSource = SpeechResolutionSource.Rule;
  userLocked: boolean = false;
  createdAt: number = Date.now();
  updatedAt: number = Date.now();
}

/** 上游 ReadAloudSpeechModels.kt: data class SpeechPlanItem（朗读计划的一项）。 */
export class SpeechPlanItem {
  segment: ChapterSpeechSegment = new ChapterSpeechSegment();
  voice: ReadAloudVoice | null = null;
  fallbackVoices: ReadAloudVoice[] = [];
  characterPerformance: CharacterPerformanceProfile | null = null;
  /** 正则角色「命中不念、改放音频」带下来的音效串；空 = 不放。 */
  soundEffect: string = '';
}

/** 上游 ReadAloudSpeechModels.kt: data class CharacterPerformanceProfile */
export class CharacterPerformanceProfile {
  characterId: string = '';
  role: string = '';
  voiceGender: string = 'unknown';
  voiceAgeBand: string = 'unknown';
  personality: string = '';
  updatedAt: number = 0;
}

/** 上游 ReadAloudStartPosition.kt: data class ReadAloudStartPosition */
export class ReadAloudStartPosition {
  pageIndex: number = 0;
  offsetInPage: number = 0;

  constructor(pageIndex: number = 0, offsetInPage: number = 0) {
    this.pageIndex = pageIndex;
    this.offsetInPage = offsetInPage;
  }
}

/** 上游 ReadAloudContentSplit.kt: data class ReadAloudSplitUnit（一个朗读划分单元）。 */
export class ReadAloudSplitUnit {
  text: string = '';
  /** 在章节语义文本里的绝对位置；模型侧唯一坐标来源，不能用累加偏移推算。 */
  chapterPosition: number = 0;

  constructor(text: string = '', chapterPosition: number = 0) {
    this.text = text;
    this.chapterPosition = chapterPosition;
  }
}

/**
 * 上游 ReadAloudContentSplit.kt: data class ContentSplitPolicy。
 *
 * symbols 是 Char 集合，ArkTS 侧用 Set<string>（单字符字符串）表达，取值仍是同一个字符。
 * allowRoleSplits 为 false 表示「一个划分单元内不再按引号/冒号拆成多个片段」。
 */
export class ContentSplitPolicy {
  mode: string = ReadAloudContentSplitMode.Default;
  symbols: Set<string> = new Set<string>();
  allowRoleSplits: boolean = true;

  constructor(mode: string = ReadAloudContentSplitMode.Default,
    symbols: Set<string> = new Set<string>(), allowRoleSplits: boolean = true) {
    this.mode = mode;
    this.symbols = symbols;
    this.allowRoleSplits = allowRoleSplits;
  }

  /** 设置或缓存失效用的稳定标识，不参与切分计算。 */
  get identifier(): string {
    const sorted: string[] = Array.from(this.symbols);
    sorted.sort();
    return this.mode + ':' + (this.allowRoleSplits ? '1' : '0') + ':' + sorted.join('');
  }

  /**
   * 上游 ContentSplitPolicy.Companion.SentenceLevel：默认策略（句末标点划分 + 允许段内角色切分）。
   *
   * 这是「默认」划分方式的原语义，供不经过设置读取的调用方（单测、脚本）沿用。
   */
  static sentenceLevel(): ContentSplitPolicy {
    const symbols = new Set<string>();
    symbols.add('\u3002');
    symbols.add('\uFF01');
    symbols.add('\uFF1F');
    symbols.add('\u2026');
    return new ContentSplitPolicy(ReadAloudContentSplitMode.Default, symbols, true);
  }
}

/** 上游 domain/model/readaloud/TtsCatalogModels.kt: enum TtsEngineKind */
export enum TtsEngineKind {
  System = 'System',
  Cloud = 'Cloud',
  Http = 'Http',
}

/** 一个已配置的合成引擎（原生音色单独发现，不在这里）。 */
export class TtsEngineDescriptor {
  id: string = '';
  kind: TtsEngineKind = TtsEngineKind.System;
  sourceId: string = '';
  displayName: string = '';
  providerName: string = '';
  supportsVoiceDiscovery: boolean = false;
  loginUrl: string = '';
}

/** 引擎提供的原生音色；落库成 ReadAloudVoice 预设后才有 id。 */
export class TtsNativeVoice {
  id: string = '';
  engineId: string = '';
  displayName: string = '';
  locale: string = '';
  gender: string = '';
  quality: number | null = null;
  latency: number | null = null;
  requiresNetwork: boolean = false;
  styles: string[] = [];
  roles: string[] = [];
  supportedModels: string[] = [];
  sampleRate: number | null = null;
}

/** 上游 HttpTtsCatalogDraft.kt: 源自带的发言人 / 情绪目录草稿（只活在导入流程里）。 */
export class HttpTtsSpeakerDraft {
  speakerName: string = '';
  toneID: string = '';
  tags: string[] = [];
}

/** 注意构造顺序与上游一致：emotionName 在前、emotionTag 在后（HttpTtsEmotionMapper 按位置构造）。 */
export class HttpTtsEmotionDraft {
  emotionName: string = '';
  emotionTag: string = '';

  constructor(emotionName: string = '', emotionTag: string = '') {
    this.emotionName = emotionName;
    this.emotionTag = emotionTag;
  }
}

/** 上游 HttpTtsCatalogDraft.kt: data class HttpTtsCatalogDraft */
export class HttpTtsCatalogDraft {
  speakers: HttpTtsSpeakerDraft[] = [];
  emotions: HttpTtsEmotionDraft[] = [];

  get isEmpty(): boolean {
    return this.speakers.length === 0 && this.emotions.length === 0;
  }
}