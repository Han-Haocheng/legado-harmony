/**
 * ReadAloudSpeechModels —— 上游 domain/model/readaloud/ReadAloudSpeechModels.kt（235 行，17 个类型）逐项复刻。
 *
 * 形态差异：data class -> class（字段名 / 字段序 / 默认值对齐；无参构造供现有按字段赋值的调用点沿用）；
 * Long -> number；Float -> number；Int? -> number | null；String? -> string | null；
 * enum class 带 storageValue 与 companion fromStorage -> 字符串枚举 + 同名导出函数 fromStorage（本仓既有口径）。
 * 静态常量（ENGINE_* / MANAGED_BY_* / SUBJECT_* / SOURCE_*）保留为类的 static readonly。
 */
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

export class ReadAloudEngineSelection {
  engineType: string = ReadAloudVoice.ENGINE_SYSTEM;
  engineId: string = '';
  speakerId: string = '';
  displayName: string = '';
}

export class VoiceCatalogEntry {
  engineType: string;
  engineId: string;
  speakerId: string;
  displayName: string;
  traitsJson: string;
  emotionCatalogJson: string;
  sourceRevision: number;
  managedBy: string;

  constructor(engineType: string = '', engineId: string = '', speakerId: string = '',
    displayName: string = '', traitsJson: string = '[]', emotionCatalogJson: string = '[]',
    sourceRevision: number = 0, managedBy: string = ReadAloudVoice.MANAGED_BY_CONFIGURED_TTS) {
    this.engineType = engineType;
    this.engineId = engineId;
    this.speakerId = speakerId;
    this.displayName = displayName;
    this.traitsJson = traitsJson;
    this.emotionCatalogJson = emotionCatalogJson;
    this.sourceRevision = sourceRevision;
    this.managedBy = managedBy;
  }
}

export class BookVoiceBinding {
  static readonly SUBJECT_CHARACTER: string = 'character';
  static readonly SUBJECT_NARRATOR: string = 'narrator';
  static readonly SUBJECT_UNKNOWN_MALE: string = 'unknown_male';
  static readonly SUBJECT_UNKNOWN_FEMALE: string = 'unknown_female';
  static readonly SUBJECT_MALE_LEAD: string = 'male_lead';
  static readonly SUBJECT_FEMALE_LEAD: string = 'female_lead';
  static readonly SUBJECT_MALE_SUPPORTING: string = 'male_supporting';
  static readonly SUBJECT_FEMALE_SUPPORTING: string = 'female_supporting';
  static readonly SUBJECT_UNKNOWN: string = 'unknown';
  static readonly SOURCE_USER: string = 'user';
  static readonly SOURCE_AUTO: string = 'auto';
  static readonly SOURCE_IMPORT: string = 'import';

  bookUrl: string = '';
  subjectType: string = '';
  subjectId: string = '';
  voiceId: string = '';
  locked: boolean = false;
  /** 上游默认值 SOURCE_USER。 */
  source: string = 'user';
  /** 上游 confidence: Float = 1f */
  confidence: number = 1;
  /** 上游 createdAt: Long = System.currentTimeMillis() */
  createdAt: number = Date.now();
  /** 上游 updatedAt: Long = System.currentTimeMillis() */
  updatedAt: number = Date.now();
}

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

export class SpeechVoiceSelection {
  voice: ReadAloudVoice | null = null;
  fallbackVoices: ReadAloudVoice[] = [];

  constructor(voice: ReadAloudVoice | null = null, fallbackVoices: ReadAloudVoice[] = []) {
    this.voice = voice;
    this.fallbackVoices = fallbackVoices;
  }
}

export class SpeechPlanItem {
  segment: ChapterSpeechSegment = new ChapterSpeechSegment();
  voice: ReadAloudVoice | null = null;
  fallbackVoices: ReadAloudVoice[] = [];
  characterPerformance: CharacterPerformanceProfile | null = null;
  /** 正则角色「命中不念、改放音频」带下来的音效串；空 = 不放。 */
  soundEffect: string = '';
}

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

export class CharacterPerformanceProfile {
  characterId: string = '';
  role: string = '';
  voiceGender: string = 'unknown';
  voiceAgeBand: string = 'unknown';
  personality: string = '';
  updatedAt: number = 0;
}

/** 上游 enum class SpeechAnalysisMode(val storageValue: String) */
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

export class SpeakerCharacter {
  id: string;
  name: string;
  aliases: string[] = [];
  role: string = '';
  voiceGender: string = 'unknown';
  voiceAgeBand: string = 'unknown';
  updatedAt: number = 0;

  constructor(id: string, name: string, aliases: string[] = [], role: string = '',
    voiceGender: string = 'unknown', voiceAgeBand: string = 'unknown', updatedAt: number = 0) {
    this.id = id;
    this.name = name;
    this.aliases = aliases;
    this.role = role;
    this.voiceGender = voiceGender;
    this.voiceAgeBand = voiceAgeBand;
    this.updatedAt = updatedAt;
  }
}

/** 上游 enum class SpeechRoleType(val storageValue: String) */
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

/** 上游 enum class SpeechResolutionSource(val storageValue: String) */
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

/** 上游 enum class SpeechAnalysisStatus(val storageValue: String) */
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
