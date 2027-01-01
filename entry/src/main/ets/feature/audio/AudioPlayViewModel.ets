/**
 * 听书控制层 ViewModel —— 上游 ui/book/audio/AudioPlayViewModel.kt(370 行)，pin 2e2c63c3。
 *
 * 判层：控制层（逻辑一致，不产 golden）。本文件落上游 :129-187 的 onIntent when 分支、
 * :81-92 的 init、:94-98 的 onLoadingChanged/onLyricChanged，以及 state/effects 两条出口。
 * Coordinator 的 15 个动作由 AudioPlayCoordinatorPort 注入（下一轮由 AudioPlayCoordinator.ets 实现）。
 *
 * 平台替身（C 类）：
 *  - 上游 combine(...).stateIn(WhileSubscribed(5000)) → 本端「快照 + 订阅回调」：state 是当前值，
 *    subscribeState 只在 refresh() 后回调；可证 = 状态字段与刷新时机；失效 = 上游的背压/去重/5s 停止订阅。
 *  - 上游 MutableSharedFlow<AudioPlayEffect>(extraBufferCapacity = 8) → 本端 listener 数组同步派发；
 *    可证 = 效果类型与顺序；失效 = 缓冲区溢出策略（上游 8 条背压丢弃）、重放（replay=0 一致）。
 *  - 上游 LiveEventBus 媒体键 → 本端显式 onMediaButton(play) 入口；EventBus 未移植。
 *  - 上游 AppConfigStore/OtherSettingsGateway/ReadAloudSettingsGateway → AudioPlaySettingsPort；
 *    可证 = 读写语义；失效 = 上游的设置持久化与多进程同步。
 *
 * 未落（本轮明确不做）：lyricCache（上游按 lyricCacheKey 缓存整篇 LRC，等歌词解析移植后再加）、
 * changeTo/migrateTo（:187 之后，属书籍切换用例，与 Coordinator 一起做）、collectMediaButton 自动订阅
 * （上游挂在 ViewModel init；本端由接线方把媒体键事件转成 onMediaButton 调用）。
 */
import { audioPlay } from '../../model/audio/AudioPlay';
import { Book } from '../../data/entities/Book';
import { BookSource } from '../../data/entities/BookSource';
import {
  AudioLyricLine,
  AudioPlayCoordinatorState,
  AudioPlayEffect,
  AudioPlayEffectType,
  AudioPlayIntent,
  AudioPlayIntentType,
  AudioPlayUiState
} from './AudioPlayContract';

/** Coordinator 的可注入面（上游 AudioPlayCoordinator 的 15 个动作 + snapshot/refresh） */
export interface AudioPlayCoordinatorPort {
  snapshot(): AudioPlayCoordinatorState;
  refresh(): void;
  initBook(book: Book): Promise<void>;
  togglePlay(): void;
  stop(): void;
  previous(): void;
  next(): void;
  skipTo(index: number): void;
  seekTo(positionMs: number): void;
  changePlayMode(): void;
  setSpeed(speed: number): void;
  setTimer(minutes: number): void;
  setOpenCredits(seconds: number): void;
  setCloseCredits(seconds: number): void;
  setAudioGain(gainMb: number): void;
  setLoading(loading: boolean): void;
  refreshBookSource(): void;
}

/** 设置读写面（上游 AppConfigStore + OtherSettingsGateway + ReadAloudSettingsGateway） */
export interface AudioPlaySettingsPort {
  bgMode(): number;
  setBgMode(value: number): void;
  coverRatio(): number;
  setCoverRatio(value: number): void;
  wakeLockEnabled(): boolean;
  toggleWakeLock(): void;
  mediaControlEnabled(): boolean;
  toggleMediaControl(): void;
}

export interface AudioPlayViewModelHost {
  coordinator: AudioPlayCoordinatorPort;
  settings: AudioPlaySettingsPort;
  /** 上游 bookRepository.getBook(effectiveBookUrl) */
  findBook(bookUrl: string): Book | null;
}

export type AudioPlayStateListener = (state: AudioPlayUiState) => void;
export type AudioPlayEffectListener = (effect: AudioPlayEffect) => void;

export class AudioPlayViewModel {
  private host: AudioPlayViewModelHost;
  private stateValue: AudioPlayUiState = new AudioPlayUiState();
  private activeSheet: number | null = null;
  private initialized: boolean = false;
  private stateListeners: AudioPlayStateListener[] = [];
  private effectListeners: AudioPlayEffectListener[] = [];

  constructor(host: AudioPlayViewModelHost) {
    this.host = host;
  }

  get state(): AudioPlayUiState {
    return this.stateValue;
  }

  subscribeState(listener: AudioPlayStateListener): () => void {
    this.stateListeners.push(listener);
    return () => {
      const index: number = this.stateListeners.indexOf(listener);
      if (index >= 0) {
        this.stateListeners.splice(index, 1);
      }
    };
  }

  subscribeEffects(listener: AudioPlayEffectListener): () => void {
    this.effectListeners.push(listener);
    return () => {
      const index: number = this.effectListeners.indexOf(listener);
      if (index >= 0) {
        this.effectListeners.splice(index, 1);
      }
    };
  }

  /** 上游 :81-92 init(bookUrl, inBookshelf) */
  async init(bookUrl: string, inBookshelf: boolean): Promise<void> {
    if (this.initialized) {
      return;
    }
    this.initialized = true;
    audioPlay.inBookshelf = inBookshelf;
    // 兼容通知栏/耳机键等无 bookUrl 的入口：兜底到当前播放的书籍
    const currentBook: Book | null = audioPlay.book;
    const effectiveBookUrl: string = bookUrl.length > 0
      ? bookUrl
      : (currentBook === null ? '' : currentBook.bookUrl);
    const book: Book | null = this.host.findBook(effectiveBookUrl);
    if (book === null) {
      return;
    }
    await this.host.coordinator.initBook(book);
    this.refresh();
  }

  /**
   * 单一实例换书入口（bridge 的 audio.control 用：进程内只建一份 ViewModel，跨书连续调用）。
   * 上游每次进播放页由 Koin 新建 ViewModel（init 只跑一次）；单一实例下换书要重走 init：
   * initialized 仅在目标书与当前书不同时复位，同书重复调用仍幂等（不重复 initBook）。
   */
  async ensureBook(bookUrl: string, inBookshelf: boolean): Promise<void> {
    if (this.initialized) {
      const current: Book | null = audioPlay.book;
      if (current !== null && current.bookUrl !== bookUrl) {
        this.initialized = false;
      }
    }
    await this.init(bookUrl, inBookshelf);
  }

  /** 上游 :94-96 onLoadingChanged */
  onLoadingChanged(loading: boolean): void {
    this.host.coordinator.setLoading(loading);
    this.refresh();
  }

  /** 上游 :99-101 onLyricChanged：歌词回调不带 UI 状态，重新快照即可 */
  onLyricChanged(): void {
    this.host.coordinator.refresh();
    this.refresh();
  }

  /** 上游 :104 media 键：EventBus 未移植，由接线方显式投递 */
  onMediaButton(play: boolean): void {
    if (play) {
      this.host.coordinator.togglePlay();
      this.refresh();
    }
  }

  /** 上游 :129-187 onIntent：26 个分支按上游顺序一一对应 */
  onIntent(intent: AudioPlayIntent): void {
    const coordinator: AudioPlayCoordinatorPort = this.host.coordinator;
    switch (intent.type) {
      case AudioPlayIntentType.INIT:
        this.init(intent.bookUrl, intent.inBookshelf).catch((e: Error) => {
          // 初始化失败（DAO/书源）不阻断 UI，保持当前状态
        });
        return;
      case AudioPlayIntentType.REFRESH:
        coordinator.refresh();
        break;
      case AudioPlayIntentType.TOGGLE_PLAY:
        coordinator.togglePlay();
        break;
      case AudioPlayIntentType.STOP:
        coordinator.stop();
        break;
      case AudioPlayIntentType.PREVIOUS_CHAPTER:
        coordinator.previous();
        break;
      case AudioPlayIntentType.NEXT_CHAPTER:
        coordinator.next();
        break;
      case AudioPlayIntentType.SELECT_CHAPTER:
        coordinator.skipTo(intent.chapterIndex);
        break;
      case AudioPlayIntentType.SEEK_TO:
        coordinator.seekTo(intent.positionMs);
        break;
      case AudioPlayIntentType.CHANGE_PLAY_MODE:
        coordinator.changePlayMode();
        break;
      case AudioPlayIntentType.SET_SPEED:
        coordinator.setSpeed(intent.speed);
        break;
      case AudioPlayIntentType.SET_TIMER:
        coordinator.setTimer(intent.minutes);
        break;
      case AudioPlayIntentType.SET_OPEN_CREDITS:
        coordinator.setOpenCredits(intent.seconds);
        break;
      case AudioPlayIntentType.SET_CLOSE_CREDITS:
        coordinator.setCloseCredits(intent.seconds);
        break;
      case AudioPlayIntentType.SET_AUDIO_GAIN:
        coordinator.setAudioGain(intent.gainMb);
        break;
      case AudioPlayIntentType.CYCLE_BG_MODE:
        this.cycleBgMode();
        break;
      case AudioPlayIntentType.SET_COVER_RATIO:
        this.host.settings.setCoverRatio(intent.coverRatio);
        break;
      case AudioPlayIntentType.OPEN_SHEET:
        this.activeSheet = intent.sheet;
        break;
      case AudioPlayIntentType.DISMISS_SHEET:
        this.activeSheet = null;
        break;
      case AudioPlayIntentType.CHANGE_SOURCE: {
        const book: Book | null = audioPlay.book;
        if (book === null) {
          return;
        }
        const effect: AudioPlayEffect = new AudioPlayEffect();
        effect.type = AudioPlayEffectType.OPEN_CHANGE_SOURCE;
        effect.bookName = book.name;
        effect.author = book.author;
        this.effect(effect);
        return;
      }
      case AudioPlayIntentType.LOGIN: {
        const source: BookSource | null = audioPlay.bookSource;
        if (source === null) {
          return;
        }
        const loginUrl: string | null = source.loginUrl;
        if (loginUrl !== null && loginUrl.length > 0) {
          const effect: AudioPlayEffect = new AudioPlayEffect();
          effect.type = AudioPlayEffectType.OPEN_LOGIN;
          effect.sourceUrl = source.bookSourceUrl;
          this.effect(effect);
        }
        return;
      }
      case AudioPlayIntentType.COPY_PLAY_URL: {
        const effect: AudioPlayEffect = new AudioPlayEffect();
        effect.type = AudioPlayEffectType.COPY_PLAY_URL;
        this.effect(effect);
        return;
      }
      case AudioPlayIntentType.EDIT_SOURCE: {
        const source: BookSource | null = audioPlay.bookSource;
        if (source === null) {
          return;
        }
        const effect: AudioPlayEffect = new AudioPlayEffect();
        effect.type = AudioPlayEffectType.OPEN_EDIT_SOURCE;
        effect.sourceUrl = source.bookSourceUrl;
        this.effect(effect);
        return;
      }
      case AudioPlayIntentType.TOGGLE_WAKE_LOCK:
        this.host.settings.toggleWakeLock();
        break;
      case AudioPlayIntentType.TOGGLE_MEDIA_CONTROL:
        this.host.settings.toggleMediaControl();
        break;
      case AudioPlayIntentType.SOURCE_EDITED:
        coordinator.refreshBookSource();
        break;
      case AudioPlayIntentType.BACK_PRESSED: {
        const effect: AudioPlayEffect = new AudioPlayEffect();
        effect.type = AudioPlayEffectType.FINISH;
        this.effect(effect);
        return;
      }
      default:
        return;
    }
    this.refresh();
  }

  /**
   * 上游 cycleBgMode()：Solid→Blur→FlowingLight→Transparent→Solid 四档循环。
   * ReadAloudBgMode 未移植，按上游枚举序取 0..3（Solid=0/Blur=1/FlowingLight=2/Transparent=3）。
   */
  cycleBgMode(): void {
    const current: number = this.host.settings.bgMode();
    const next: number = (current + 1) % 4;
    this.host.settings.setBgMode(next);
    this.refresh();
  }

  /** 上游 toUiState(source, bgMode, coverRatio, sheet) */
  refresh(): void {
    const source: AudioPlayCoordinatorState = this.host.coordinator.snapshot();
    const next: AudioPlayUiState = new AudioPlayUiState();
    next.bookUrl = source.bookUrl;
    next.bookName = source.bookName;
    next.author = source.author;
    next.coverPath = source.coverPath;
    next.sourceOrigin = source.sourceOrigin;
    next.chapterIndex = source.chapterIndex;
    next.chapterTitle = source.chapterTitle;
    next.chapters = source.chapters;
    next.status = source.status;
    next.isLoading = source.isLoading;
    next.position = source.position;
    next.duration = source.duration;
    next.speed = source.speed;
    next.timerMinutes = source.timerMinutes;
    next.playMode = source.playMode;
    next.bgMode = this.host.settings.bgMode();
    next.coverRatio = this.host.settings.coverRatio();
    next.canLogin = source.canLogin;
    next.wakeLockEnabled = source.wakeLockEnabled;
    next.mediaControlEnabled = source.mediaControlEnabled;
    next.canPrevious = source.canPrevious;
    next.canNext = source.canNext;
    next.openCredits = source.openCredits;
    next.closeCredits = source.closeCredits;
    next.audioGain = source.audioGain;
    next.activeSheet = this.activeSheet;
    next.lyricLines = this.parseLyric(source.lyric);
    this.stateValue = next;
    for (let i: number = 0; i < this.stateListeners.length; i++) {
      this.stateListeners[i](this.stateValue);
    }
  }

  private effect(effect: AudioPlayEffect): void {
    for (let i: number = 0; i < this.effectListeners.length; i++) {
      this.effectListeners[i](effect);
    }
  }

  /**
   * 上游 lyricCache：按 lyricCacheKey 缓存整篇 LRC 的解析结果。
   * 本端歌词解析（LyricParser）未移植 → 先返回空数组并保留说明，避免把「无歌词」写成「已解析」。
   */
  private parseLyric(lyric: string | null): AudioLyricLine[] {
    return [];
  }
}
