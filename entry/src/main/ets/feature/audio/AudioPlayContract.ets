/**
 * 听书控制层协议（Contract）—— 上游 ui/book/audio/AudioPlayContract.kt(98 行) 的 ArkTS 版。
 *
 * 判层：控制层（**逻辑一致，不产 golden**；Lead 2026-12-03 裁定）。
 * ArkTS 没有 sealed class / data class / ImmutableList，这里用「类型枚举 + 类 + 静态工厂」表达同一层次：
 *   AudioPlayIntent  = 动作（上游 26 个 sealed 子类，逐个一一对应）
 *   AudioPlayEffect  = 一次性效果（上游 7 个）
 *   AudioPlaySheet   = 播放器内弹窗（上游 6 个）
 *   AudioPlayUiState = 状态（上游 +AudioLyricLine）
 *
 * 落位说明（为什么放 feature/audio/ 而不是 service/audio/）：
 *   - service/audio/ 放平台服务（AVPlayer 包装、AVSession、长时任务），依赖 @kit.*；
 *   - 本协议只描述「状态/动作/效果」，不 import 任何平台 kit，UI 层与 ViewModel 共同依赖它；
 *   - 仓里已有 feature/reader 作为「控制层 + 页面状态」的先例，命名与依赖方向一致（feature → service/model，不反向）。
 */
import { PlayMode } from '../../model/audio/AudioPlay';
import { Status } from '../../constant/Status';

/** 上游 AudioPlayContract.kt:59-84 的 26 个 Intent（顺序与上游一致） */
export enum AudioPlayIntentType {
  INIT = 0,
  REFRESH = 1,
  TOGGLE_PLAY = 2,
  STOP = 3,
  PREVIOUS_CHAPTER = 4,
  NEXT_CHAPTER = 5,
  SELECT_CHAPTER = 6,
  SEEK_TO = 7,
  CHANGE_PLAY_MODE = 8,
  SET_SPEED = 9,
  SET_TIMER = 10,
  SET_OPEN_CREDITS = 11,
  SET_CLOSE_CREDITS = 12,
  SET_AUDIO_GAIN = 13,
  CYCLE_BG_MODE = 14,
  SET_COVER_RATIO = 15,
  OPEN_SHEET = 16,
  DISMISS_SHEET = 17,
  CHANGE_SOURCE = 18,
  LOGIN = 19,
  COPY_PLAY_URL = 20,
  EDIT_SOURCE = 21,
  TOGGLE_WAKE_LOCK = 22,
  TOGGLE_MEDIA_CONTROL = 23,
  SOURCE_EDITED = 24,
  BACK_PRESSED = 25
}

/** 上游 :86-95 的 7 个 Effect */
export enum AudioPlayEffectType {
  FINISH = 0,
  SHOW_TOAST = 1,
  OPEN_CHANGE_SOURCE = 2,
  OPEN_LOGIN = 3,
  COPY_PLAY_URL = 4,
  OPEN_EDIT_SOURCE = 5,
  OPEN_BOOK_READER = 6
}

/** 上游 :47-56 AudioPlaySheet 的 6 个弹窗 */
export enum AudioPlaySheetType {
  SKIP_CREDITS = 0,
  GAIN = 1,
  LOG = 2,
  COVER_RATIO_OPTIONS = 3,
  SPEED = 4,
  TIMER = 5
}

/** 上游 :35-39 AudioLyricLine */
export class AudioLyricLine {
  timestampMs: number;
  text: string;

  constructor(timestampMs: number = 0, text: string = '') {
    this.timestampMs = timestampMs;
    this.text = text;
  }
}

/**
 * 上游 PlayerChapterUi（ui/widget/components/player）。本端 UI 未开工，先落控制层需要的最小字段，
 * 扩展字段（卷标记/选中态）由屏那张卡补，别在这里加 UI 语义。
 */
export class AudioPlayChapterUi {
  index: number;
  title: string;

  constructor(index: number = 0, title: string = '') {
    this.index = index;
    this.title = title;
  }
}

/** 上游 AudioPlayIntent 密封类层次：一个类 + type + 各子类的 payload 字段 */
export class AudioPlayIntent {
  type: AudioPlayIntentType = AudioPlayIntentType.REFRESH;
  bookUrl: string = '';
  inBookshelf: boolean = false;
  chapterIndex: number = 0;
  positionMs: number = 0;
  speed: number = 1;
  minutes: number = 0;
  seconds: number = 0;
  gainMb: number = 0;
  coverRatio: number = 0;
  sheet: number = 0;

  static init(bookUrl: string, inBookshelf: boolean): AudioPlayIntent {
    const intent: AudioPlayIntent = new AudioPlayIntent();
    intent.type = AudioPlayIntentType.INIT;
    intent.bookUrl = bookUrl;
    intent.inBookshelf = inBookshelf;
    return intent;
  }

  static simple(type: AudioPlayIntentType): AudioPlayIntent {
    const intent: AudioPlayIntent = new AudioPlayIntent();
    intent.type = type;
    return intent;
  }

  static selectChapter(index: number): AudioPlayIntent {
    const intent: AudioPlayIntent = new AudioPlayIntent();
    intent.type = AudioPlayIntentType.SELECT_CHAPTER;
    intent.chapterIndex = index;
    return intent;
  }

  static seekTo(positionMs: number): AudioPlayIntent {
    const intent: AudioPlayIntent = new AudioPlayIntent();
    intent.type = AudioPlayIntentType.SEEK_TO;
    intent.positionMs = positionMs;
    return intent;
  }

  static setSpeed(value: number): AudioPlayIntent {
    const intent: AudioPlayIntent = new AudioPlayIntent();
    intent.type = AudioPlayIntentType.SET_SPEED;
    intent.speed = value;
    return intent;
  }

  static setTimer(minutes: number): AudioPlayIntent {
    const intent: AudioPlayIntent = new AudioPlayIntent();
    intent.type = AudioPlayIntentType.SET_TIMER;
    intent.minutes = minutes;
    return intent;
  }

  static setOpenCredits(seconds: number): AudioPlayIntent {
    const intent: AudioPlayIntent = new AudioPlayIntent();
    intent.type = AudioPlayIntentType.SET_OPEN_CREDITS;
    intent.seconds = seconds;
    return intent;
  }

  static setCloseCredits(seconds: number): AudioPlayIntent {
    const intent: AudioPlayIntent = new AudioPlayIntent();
    intent.type = AudioPlayIntentType.SET_CLOSE_CREDITS;
    intent.seconds = seconds;
    return intent;
  }

  static setAudioGain(gainMb: number): AudioPlayIntent {
    const intent: AudioPlayIntent = new AudioPlayIntent();
    intent.type = AudioPlayIntentType.SET_AUDIO_GAIN;
    intent.gainMb = gainMb;
    return intent;
  }

  static setCoverRatio(value: number): AudioPlayIntent {
    const intent: AudioPlayIntent = new AudioPlayIntent();
    intent.type = AudioPlayIntentType.SET_COVER_RATIO;
    intent.coverRatio = value;
    return intent;
  }

  static openSheet(sheet: AudioPlaySheetType): AudioPlayIntent {
    const intent: AudioPlayIntent = new AudioPlayIntent();
    intent.type = AudioPlayIntentType.OPEN_SHEET;
    intent.sheet = sheet;
    return intent;
  }
}

/** 上游 AudioPlayEffect：一次性效果（Toast/跳转/复制） */
export class AudioPlayEffect {
  type: AudioPlayEffectType = AudioPlayEffectType.FINISH;
  message: string = '';
  bookName: string = '';
  author: string = '';
  sourceUrl: string = '';
  bookUrl: string = '';

  static showToast(message: string): AudioPlayEffect {
    const effect: AudioPlayEffect = new AudioPlayEffect();
    effect.type = AudioPlayEffectType.SHOW_TOAST;
    effect.message = message;
    return effect;
  }

  static finish(): AudioPlayEffect {
    return new AudioPlayEffect();
  }

  static openBookReader(bookUrl: string): AudioPlayEffect {
    const effect: AudioPlayEffect = new AudioPlayEffect();
    effect.type = AudioPlayEffectType.OPEN_BOOK_READER;
    effect.bookUrl = bookUrl;
    return effect;
  }
}

/**
 * 上游 AudioPlayUiState（Contract.kt:16-43）。
 * bgMode/coverRatio 的默认值：上游取 ReadAloudBgMode.Blur / CoverRatio.Unrestricted，
 * 本端这两个常量模块未移植（constant/ 下没有 ReadAloudBgMode/CoverRatio），暂用 0 并在接线时对齐。
 */
export class AudioPlayUiState {
  bookUrl: string = '';
  bookName: string = '';
  author: string = '';
  coverPath: string | null = null;
  sourceOrigin: string | null = null;
  chapterIndex: number = 0;
  chapterTitle: string = '';
  chapters: AudioPlayChapterUi[] = [];
  lyricLines: AudioLyricLine[] = [];
  status: number = Status.STOP;
  isLoading: boolean = false;
  position: number = 0;
  duration: number = 0;
  speed: number = 1;
  timerMinutes: number = 0;
  playMode: PlayMode = PlayMode.LIST_END_STOP;
  bgMode: number = 0;
  coverRatio: number = 0;
  canLogin: boolean = false;
  wakeLockEnabled: boolean = false;
  mediaControlEnabled: boolean = false;
  canPrevious: boolean = false;
  canNext: boolean = false;
  openCredits: number = 0;
  closeCredits: number = 0;
  audioGain: number = 0;
  activeSheet: number | null = null;

  /** 上游 :42 val isPlaying: Boolean get() = status == Status.PLAY */
  isPlaying(): boolean {
    return this.status === Status.PLAY;
  }
}
/**
 * 上游 AudioPlayCoordinator.State：ViewModel 的 toUiState 把它 + bgMode/coverRatio/activeSheet
 * 合成 AudioPlayUiState。放 Contract 里让 ViewModel 与 Coordinator 共用同一类型（避免互相 import）。
 */
export class AudioPlayCoordinatorState {
  bookUrl: string = '';
  bookName: string = '';
  author: string = '';
  coverPath: string | null = null;
  sourceOrigin: string | null = null;
  chapterIndex: number = 0;
  chapterTitle: string = '';
  chapters: AudioPlayChapterUi[] = [];
  lyric: string | null = null;
  status: number = Status.STOP;
  isLoading: boolean = false;
  position: number = 0;
  duration: number = 0;
  speed: number = 1;
  timerMinutes: number = 0;
  playMode: PlayMode = PlayMode.LIST_END_STOP;
  canLogin: boolean = false;
  wakeLockEnabled: boolean = false;
  mediaControlEnabled: boolean = false;
  canPrevious: boolean = false;
  canNext: boolean = false;
  openCredits: number = 0;
  closeCredits: number = 0;
  audioGain: number = 0;
}
