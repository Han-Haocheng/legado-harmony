/**
 * 播放胶囊网关适配器（逻辑面 1:1）。上游：app/src/main/java/io/legado/app/service/playback/PlaybackCapsuleGatewayAdapter.kt
 * （164 行），pin 2e2c63c3a7d2786719919fd0b11a197af9cf29bd。
 *
 * 职责：既有两种播放引擎（朗读 ReadAloud / 听书 AudioPlay）→ 胶囊状态投影。
 * 对齐口径：类名、状态投影字段、判定顺序、selectPlaybackCapsule/runningFold 语义、setSessionAvailable/
 * prepareAudioBook/clearPreparedAudioBook/togglePause/stop/ownsSelectedSession 逐行对齐。
 *
 * 平台边界（B 档替身，可证/失效范围见 docs/known-deviations.md「其余逻辑根批 M-5a」）：
 *  - 上游 CoroutineScope + combine/runningFold/stateIn/callbackFlow → 同步字段 + refresh() 重算 + subscribe 回调；
 *    等值状态不通知（等价 StateFlow 等值合并）；
 *  - 上游 LiveEventBus 6 个键 → AppEventBus（既有事件总线，EventBus.kt 常量经 APP_EVENT_* 兼容别名）；
 *  - 上游 `ReadAloud.bookSession.book` → 构造注入 `readAloudBook` 提供者（本端会话存储只带 bookUrl）；
 *  - 上游对象单例 AudioPlay/AudioPlayService/ReadAloud/BaseReadAloudService → 本端实例/单例
 *    （audioPlay / audioPlayService / ReadAloud.shared() / BaseReadAloudService）；
 *  - 上游 Status.STOP/PLAY/PAUSE（constant/Status.kt）→ 本文件内同值常量（M-1 未合入 main，待改引 constant/Status）；
 *  - 5 个同步方法按 domain/gateway/PlaybackCapsuleGateway.ets 约定返回 Promise；实现类逐字保持上游逻辑。
 */
import { Book } from '../../data/entities/Book';
import { audioPlay } from '../../model/audio/AudioPlay';
import { ReadAloud } from '../../model/audio/ReadAloud';
import { ReadAloudSessionStore } from '../../model/audio/ReadAloudSessionStore';
import { ReadAloudSessionStatus } from '../../model/audio/ReadAloudTypes';
import { audioPlayService } from '../audio/AudioPlayService';
import { BaseReadAloudService } from '../audio/BaseReadAloudService';
import { PlaybackCapsuleSource, PlaybackCapsuleState, selectPlaybackCapsule } from '../../domain/model/PlaybackCapsuleState';
import { PlaybackCapsuleGateway } from '../../domain/gateway/PlaybackCapsuleGateway';
import {
  APP_EVENT_ALOUD_STATE,
  APP_EVENT_AUDIO_PROGRESS,
  APP_EVENT_AUDIO_SIZE,
  APP_EVENT_AUDIO_STATE,
  APP_EVENT_AUDIO_SUB_TITLE,
  APP_EVENT_TTS_PROGRESS,
  AppEventBus
} from '../../utils/AppEventBus';
import type { AppEventType } from '../../utils/AppEventBus';

/** 上游 constant/Status.kt（STOP=0/PLAY=1/PAUSE=3）；M-1 合入后改引 constant/Status */
const STATUS_STOP: number = 0;
const STATUS_PLAY: number = 1;
const STATUS_PAUSE: number = 3;

function suspendProgress(position: number, length: number): number {
  const divisor: number = length < 1 ? 1 : length;
  const value: number = position / divisor;
  if (value < 0) {
    return 0;
  }
  if (value > 1) {
    return 1;
  }
  return value;
}

function sameState(previous: PlaybackCapsuleState, next: PlaybackCapsuleState): boolean {
  return previous.source === next.source && previous.bookUrl === next.bookUrl
    && previous.bookName === next.bookName && previous.author === next.author
    && previous.coverPath === next.coverPath && previous.sourceOrigin === next.sourceOrigin
    && previous.isPaused === next.isPaused && previous.progress === next.progress
    && previous.inBookshelf === next.inBookshelf && previous.chapterTitle === next.chapterTitle
    && previous.chapterIndex === next.chapterIndex;
}

function copyClearedSource(previous: PlaybackCapsuleState): PlaybackCapsuleState {
  return new PlaybackCapsuleState(null, previous.bookUrl, previous.bookName, previous.author,
    previous.coverPath, previous.sourceOrigin, true, previous.progress, previous.inBookshelf,
    previous.chapterTitle, previous.chapterIndex);
}

export class PlaybackCapsuleGatewayAdapter implements PlaybackCapsuleGateway {
  private readonly sessionStore: ReadAloudSessionStore;
  private readonly readAloudBook: (() => Book | null) | null;
  private availabilityReadAloud: boolean = BaseReadAloudService.isRun;
  private availabilityAudioBook: boolean = audioPlayService.isRun;
  private preparedAudioBookUrl: string | null = null;
  /** 服务建立时记录归属；模型换书后晚到的旧服务销毁不能清掉新书准备会话。 */
  private serviceAudioBookUrl: string | null = null;
  private current: PlaybackCapsuleState;
  private listeners: Array<() => void> = [];
  private readonly unsubscribers: Array<() => void> = [];

  constructor(sessionStore: ReadAloudSessionStore, readAloudBook: (() => Book | null) | null = null) {
    this.sessionStore = sessionStore;
    this.readAloudBook = readAloudBook;
    const initialBook: Book | null = audioPlay.book;
    this.serviceAudioBookUrl = audioPlayService.isRun && initialBook !== null ? initialBook.bookUrl : null;
    this.current = selectPlaybackCapsule(this.readAloudSnapshot(), this.audioBookSnapshot(), null);
    const keys: AppEventType[] = [APP_EVENT_AUDIO_STATE, APP_EVENT_AUDIO_PROGRESS, APP_EVENT_AUDIO_SIZE,
      APP_EVENT_AUDIO_SUB_TITLE, APP_EVENT_ALOUD_STATE, APP_EVENT_TTS_PROGRESS];
    for (const key of keys) {
      this.unsubscribers.push(AppEventBus.subscribe(key, (): void => { this.refresh(); }));
    }
    this.unsubscribers.push(this.sessionStore.subscribe((): void => { this.refresh(); }));
  }

  get state(): PlaybackCapsuleState {
    return this.current;
  }

  subscribe(listener: () => void): () => void {
    this.listeners.push(listener);
    listener();
    return (): void => {
      const index: number = this.listeners.indexOf(listener);
      if (index >= 0) {
        this.listeners.splice(index, 1);
      }
    };
  }

  private notify(): void {
    for (const listener of this.listeners.slice()) {
      listener();
    }
  }

  private refresh(): void {
    const readAloud: PlaybackCapsuleState = this.readAloudSnapshot();
    const audioBook: PlaybackCapsuleState = this.audioBookSnapshot();
    const previous: PlaybackCapsuleState = this.current;
    const selected: PlaybackCapsuleState = selectPlaybackCapsule(readAloud, audioBook, previous.source);
    const next: PlaybackCapsuleState = selected.source === null ? copyClearedSource(previous) : selected;
    if (!sameState(previous, next)) {
      this.current = next;
      this.notify();
    }
  }

  async setSessionAvailable(source: PlaybackCapsuleSource, available: boolean): Promise<void> {
    let changed: boolean = false;
    if (source === PlaybackCapsuleSource.AudioBook) {
      if (available) {
        const book: Book | null = audioPlay.book;
        this.serviceAudioBookUrl = book !== null ? book.bookUrl : null;
      } else {
        if (this.serviceAudioBookUrl !== null) {
          changed = this.clearPreparedInner(this.serviceAudioBookUrl) || changed;
        }
        this.serviceAudioBookUrl = null;
      }
    }
    if (source === PlaybackCapsuleSource.ReadAloud) {
      if (this.availabilityReadAloud !== available) {
        this.availabilityReadAloud = available;
        changed = true;
      }
    } else {
      if (this.availabilityAudioBook !== available) {
        this.availabilityAudioBook = available;
        changed = true;
      }
    }
    if (changed) {
      this.refresh();
    }
  }

  async prepareAudioBook(bookUrl: string): Promise<void> {
    if (this.preparedAudioBookUrl !== bookUrl) {
      this.preparedAudioBookUrl = bookUrl;
      this.refresh();
    }
  }

  async clearPreparedAudioBook(bookUrl: string): Promise<void> {
    if (this.clearPreparedInner(bookUrl)) {
      this.refresh();
    }
  }

  private clearPreparedInner(bookUrl: string): boolean {
    if (this.preparedAudioBookUrl === bookUrl) {
      this.preparedAudioBookUrl = null;
      return true;
    }
    return false;
  }

  private readAloudSnapshot(): PlaybackCapsuleState {
    // 上一个服务的延迟销毁可能在新服务启动后清掉 availability；仍在跑的会话拥有胶囊，保持可见。
    if (!BaseReadAloudService.isRun) {
      return new PlaybackCapsuleState();
    }
    const provider: (() => Book | null) | null = this.readAloudBook;
    const book: Book | null = provider === null ? null : provider();
    const session = this.sessionStore.state;
    const bookUrl: string = book === null ? '' : book.bookUrl;
    const bookName: string = book === null ? '' : book.name;
    const author: string = book === null ? '' : book.author;
    const coverPath: string | null = book === null ? null : book.getDisplayCover();
    const sourceOrigin: string | null = book === null ? null : book.origin;
    return new PlaybackCapsuleState(PlaybackCapsuleSource.ReadAloud, bookUrl, bookName, author,
      coverPath, sourceOrigin, session.status !== ReadAloudSessionStatus.Playing,
      suspendProgress(session.playback.chapterPosition, session.playback.chapterLength), true,
      session.playback.chapterTitle, session.playback.chapterIndex);
  }

  private audioBookSnapshot(): PlaybackCapsuleState {
    const book: Book | null = audioPlay.book;
    if (book === null) {
      return new PlaybackCapsuleState();
    }
    if (!this.availabilityAudioBook && this.preparedAudioBookUrl !== book.bookUrl) {
      return new PlaybackCapsuleState();
    }
    const durChapter = audioPlay.durChapter;
    const chapterTitle: string = durChapter !== null && durChapter.bookUrl === book.bookUrl
      && durChapter.index === audioPlay.durChapterIndex ? durChapter.title : '';
    return new PlaybackCapsuleState(PlaybackCapsuleSource.AudioBook, book.bookUrl, book.name,
      book.author, book.getDisplayCover(), book.origin,
      !this.availabilityAudioBook || audioPlay.status !== STATUS_PLAY,
      suspendProgress(audioPlay.durChapterPos, audioPlay.durAudioSize), audioPlay.inBookshelf,
      chapterTitle, audioPlay.durChapterIndex);
  }

  async togglePause(source: PlaybackCapsuleSource): Promise<void> {
    if (!this.ownsSelectedSession(source)) {
      return;
    }
    if (source === PlaybackCapsuleSource.ReadAloud) {
      if (BaseReadAloudService.pause) {
        ReadAloud.shared().resume();
      } else {
        ReadAloud.shared().pause();
      }
    } else {
      const status: number = audioPlayService.isRun ? audioPlay.status : STATUS_STOP;
      if (status === STATUS_PLAY) {
        audioPlayService.pause();
      } else if (status === STATUS_PAUSE) {
        audioPlayService.resume();
      } else {
        audioPlay.loadOrUpPlayUrl();
      }
    }
  }

  async stop(source: PlaybackCapsuleSource): Promise<void> {
    if (!this.ownsSelectedSession(source)) {
      return;
    }
    if (source === PlaybackCapsuleSource.ReadAloud) {
      ReadAloud.shared().stop();
    } else {
      const book: Book | null = audioPlay.book;
      if (book !== null) {
        if (this.clearPreparedInner(book.bookUrl)) {
          this.refresh();
        }
      }
      void audioPlayService.stop();
    }
  }

  /** 拦截来自旧胶囊的点击，已准备的有声书可以恢复，停止且没有准备会话时不再接受动作。 */
  private ownsSelectedSession(source: PlaybackCapsuleSource): boolean {
    if (this.current.source !== source) {
      return false;
    }
    if (source === PlaybackCapsuleSource.ReadAloud) {
      return BaseReadAloudService.isRun;
    }
    const book: Book | null = audioPlay.book;
    const bookUrl: string | null = book === null ? null : book.bookUrl;
    return (this.availabilityAudioBook && audioPlayService.isRun)
      || (bookUrl !== null && this.preparedAudioBookUrl === bookUrl);
  }
}
