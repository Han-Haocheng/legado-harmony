import { ReadAloudContentSplitMode } from '../../help/config/settings/SettingsEnums';
import { SpeechRoleType } from '../../domain/model/readaloud/ReadAloudSpeechModels';

/**
 * 朗读 / TTS 领域模型（model/audio 侧聚合文件）。
 *
 * 上游对照（逐字段搬运，字段名 / 默认值 / 语义一致）：
 *   domain/model/readaloud/SpeechEmotion.kt（SpeechEmotion）
 *   domain/model/readaloud/ReadAloudPlaybackQueue.kt（ReadAloudPlaybackInfo / ReadAloudPlaybackCursor）
 *   domain/model/readaloud/ReadAloudSessionState.kt（ReadAloudSessionStatus / ReadAloudSessionState）
 *   domain/model/readaloud/ReadAloudStartPosition.kt（ReadAloudStartPosition）
 *   domain/model/readaloud/ReadAloudContentSplit.kt（ContentSplitPolicy / ReadAloudSplitUnit）
 *   domain/model/readaloud/TtsCatalogModels.kt（TtsEngineKind / TtsEngineDescriptor / TtsNativeVoice）
 *
 * ReadAloudSpeechModels.kt 的 17 个类型与 HttpTtsCatalogDraft.kt 的 3 个类型已归位到
 * domain/model/readaloud/ReadAloudSpeechModels.ets 与 domain/model/readaloud/HttpTtsCatalogDraft.ets，
 * 本文件不再声明它们；消费方 import 指向规范路径。
 *
 * 与上游的差异，都是平台边界：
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

