/**
 * 朗读 UI 的契约层（状态 / 意图 / 效果）。
 *
 * 上游对照：
 *   ui/book/readaloud/ReadAloudPlayerContract.kt（108 行：UiState / Intent / Effect）
 *   ui/book/readaloud/ReadAloudSettingsUiState.kt（61 行）
 *   ui/book/readaloud/ReadAloudTimerSheet.kt / ReadAloudVoiceSheet.kt 的入参形状
 *
 * 与上游的差异（ArkTS 侧统一约定，与 ui/main/MainContract 相同）：
 *   - 上游是 sealed interface 的 data class/data object；这里用一个 Intent 类 + kind 枚举表达，
 *     避免跨文件强转；
 *   - 上游 UiState 里有 Media3 的 PlaybackState/媒体会话字段，本端没有 ExoPlayer 会话，
 *     只保留朗读服务真正能给出的字段（章节/进度/当前句/状态）。
 */

export enum ReadAloudSessionStatusKind {
  Idle = 'idle',
  Playing = 'playing',
  Paused = 'paused',
}

/** 音色列表项（上游 ReadAloudVoiceSheet 的行）。字段与 ReadAloudVoiceEntity 对齐。 */
export class ReadAloudVoiceItem {
  id: string = '';
  engineType: string = '';
  engineId: string = '';
  speakerId: string = '';
  displayName: string = '';
  enabled: boolean = true;
  available: boolean = true;
  excluded: boolean = false;
  revision: number = 0;
}

/** 角色绑定行（上游 CastCharacter + 绑定）。 */
export class ReadAloudCastItem {
  id: string = '';
  name: string = '';
  poolLabel: string = '';
  voiceId: string = '';
  voiceEffect: string = '';
}

/** 听书下载进度（对应 ReadAloudAudioProgress 的 UI 投影）。 */
export class ReadAloudDownloadView {
  running: boolean = false;
  chapterTotal: number = 0;
  chapterDone: number = 0;
  sentenceTotal: number = 0;
  sentenceDone: number = 0;
  failed: number = 0;
  currentChapter: string = '';

  get chapterFraction(): number {
    return this.chapterTotal <= 0 ? 0 : this.chapterDone / this.chapterTotal;
  }

  get sentenceFraction(): number {
    return this.sentenceTotal <= 0 ? 0 : this.sentenceDone / this.sentenceTotal;
  }
}

/**
 * 朗读页状态。
 *
 * 能力字段单独一组：本 SDK 没有系统 TTS（见 help/audio/TtsEnginePort.ets 文件头），UI 必须
 * 显式呈现这个边界，而不是给一个点了没反应的开关。
 */
export class ReadAloudUiState {
  /** 数据层/正文来源是否已接线（ReadAloudDeps.configure） */
  depsReady: boolean = false;
  loading: boolean = false;
  /** 系统语音合成能力（本 SDK 恒 false） */
  systemTtsAvailable: boolean = false;
  systemTtsReason: string = '';
  /** 当前引擎：system / http / cloud_tts */
  engineType: string = 'system';
  engineId: string = '';
  engineLabel: string = '';
  /** 书籍 */
  bookUrl: string = '';
  bookTitle: string = '';
  /** 章节 */
  chapterTitle: string = '';
  chapterIndex: number = -1;
  chapterPosition: number = 0;
  chapterLength: number = 0;
  currentText: string = '';
  /** 会话状态 */
  status: string = ReadAloudSessionStatusKind.Idle;
  /** 语速设置：ttsSpeechRate 0..80（对应倍速 (v+5)/10），ttsFollowSys 时跟系统 */
  speechRate: number = 5;
  followSystemRate: boolean = true;
  /** 定时 */
  timerMinutes: number = 0;
  timerChapters: number = 0;
  /** 音色 */
  voices: ReadAloudVoiceItem[] = [];
  selectedVoiceId: string = '';
  /** 角色 */
  casts: ReadAloudCastItem[] = [];
  /** 听书下载 */
  download: ReadAloudDownloadView = new ReadAloudDownloadView();

  get foregroundAvailable(): boolean {
    // 引擎不是系统 TTS 时（HTTP/云端）前台可用；系统 TTS 要看能力位。
    return this.engineType !== 'system' || this.systemTtsAvailable;
  }

  get progressFraction(): number {
    return this.chapterLength <= 0 ? 0 : this.chapterPosition / this.chapterLength;
  }

  get statusLabel(): string {
    if (this.status === ReadAloudSessionStatusKind.Playing) {
      return '朗读中';
    }
    if (this.status === ReadAloudSessionStatusKind.Paused) {
      return '已暂停';
    }
    return '未开始';
  }
}

/** 用户动作的唯一入口（对应上游 ReadAloudPlayerIntent）。 */
export enum ReadAloudIntentKind {
  Load = 'load',
  TogglePlay = 'togglePlay',
  PrevParagraph = 'prevParagraph',
  NextParagraph = 'nextParagraph',
  PrevChapter = 'prevChapter',
  NextChapter = 'nextChapter',
  SetSpeechRate = 'setSpeechRate',
  SetFollowSystemRate = 'setFollowSystemRate',
  SetTimerMinutes = 'setTimerMinutes',
  SetTimerChapters = 'setTimerChapters',
  SelectVoice = 'selectVoice',
  BindCastVoice = 'bindCastVoice',
  StartDownload = 'startDownload',
  CancelDownload = 'cancelDownload',
}

export class ReadAloudIntent {
  kind: string = ReadAloudIntentKind.Load;
  /** 数值载荷（语速/定时/章节区间起点） */
  value: number = 0;
  /** 字符串载荷（选中音色 id / 角色 id / 书籍 url） */
  text: string = '';
  /** 第二个字符串载荷（用户名/角色 id 之外的文本，如书名） */
  text2: string = '';
  /** 布尔载荷（跟随系统语速） */
  flag: boolean = false;
  /** 第二个数值（下载区间终点） */
  value2: number = 0;
}

/** 一次性效果（toast/返回），对应上游 ReadAloudPlayerEffect。 */
export enum ReadAloudEffectKind {
  None = 'none',
  Toast = 'toast',
}

export class ReadAloudEffect {
  kind: string = ReadAloudEffectKind.None;
  message: string = '';

  static toast(message: string): ReadAloudEffect {
    const effect = new ReadAloudEffect();
    effect.kind = ReadAloudEffectKind.Toast;
    effect.message = message;
    return effect;
  }
}
