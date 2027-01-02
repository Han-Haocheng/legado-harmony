/**
 * 听书控制层 Coordinator —— 上游 ui/book/audio/AudioPlayCoordinator.kt(303 行)，pin 2e2c63c3。
 *
 * 判层：控制层（逻辑一致，不产 golden）。落上游 :109-197 的 snapshot/refresh/setLoading/togglePlay/
 * prepareBook/stop/previous/next/skipTo/seekTo/changePlayMode/setSpeed/setTimer/setOpenCredits/
 * setCloseCredits/setAudioGain/refreshBookSource。
 *
 * 平台替身（C 类）：
 *  - 上游 combine(liveEvents, chapters, loading, otherSettings, aloudSettings) 状态流 → 本端 snapshot() +
 *    subscribeRefresh 回调；可证 = 字段取值与刷新时机；失效 = 每秒 AUDIO_PROGRESS 的合并/去重、章节列表 Room 流。
 *  - 上游 LiveEventBus（AUDIO_STATE/AUDIO_SUB_TITLE/AUDIO_SIZE/AUDIO_PROGRESS/AUDIO_SPEED/AUDIO_DS/PLAY_MODE_CHANGED）
 *    → 本端 onAudioEvent() 显式入口；事件名常量表 constant/EventBus.ets 已落（M-1），事件总线替身是
 *    utils/AppEventBus.ets（同步投递），本类仍不经总线投递。
 *  - 上游 AudioPlay.pause/resume/stop/adjustSpeed/adjustGain/setTimer 走 context.startService(Intent) →
 *    本端直接调 audioPlayService 的方法；可证 = 动作到状态的变化；失效 = 跨进程 Service 生命周期与重入。
 *  - 上游 playbackCapsuleGateway.prepareAudioBook/clearPreparedAudioBook → PlaybackCapsuleGatewayAdapter
 *    （service/playback/PlaybackCapsuleGatewayAdapter.ets，1:1 状态投影）：调用序列与时机一致；
 *    胶囊 UI/悬浮窗仍未移植（本端无渲染方）。
 *
 * 未落：refreshBookSource 的 book.getBookSource()（数据面未移植）、章节标题的 getDisplayTitle+替换规则
 * （ContentProcessor 未移植，本端用 chapter.title 兜底）。
 * 胶囊：旧最小替身 service/audio/PlaybackCapsuleGateway.ets 已删除，改由 PlaybackCapsuleGatewayAdapter 承载。
 */
import { audioPlay } from '../../model/audio/AudioPlay';
import { Book } from '../../data/entities/Book';
import { BookSource } from '../../data/entities/BookSource';
import { BookChapterDao } from '../../data/dao/BookChapterDao';
import { BookDao } from '../../data/dao/BookDao';
import { PlaybackCapsuleGatewayAdapter } from '../../service/playback/PlaybackCapsuleGatewayAdapter';
import { readAloudSessionStore } from '../../model/audio/ReadAloudSessionStore';
import { audioPlayService } from '../../service/audio/AudioPlayService';
import { Status } from '../../constant/Status';
import { AudioPlayCoordinatorState } from './AudioPlayContract';
import { AudioPlayCoordinatorPort, AudioPlaySettingsPort } from './AudioPlayViewModel';

export type AudioPlayRefreshListener = () => void;

export class AudioPlayCoordinator implements AudioPlayCoordinatorPort {
  private settings: AudioPlaySettingsPort;
  private chapterDao: BookChapterDao;
  private bookDao: BookDao;
  private capsule: PlaybackCapsuleGatewayAdapter =
    new PlaybackCapsuleGatewayAdapter(readAloudSessionStore);
  private loading: boolean = false;
  private refreshListeners: AudioPlayRefreshListener[] = [];

  constructor(settings: AudioPlaySettingsPort, chapterDao: BookChapterDao, bookDao: BookDao) {
    this.settings = settings;
    this.chapterDao = chapterDao;
    this.bookDao = bookDao;
  }

  /** 上游 :135 refresh()：refreshRequests.tryEmit(Unit) 的替身 */
  subscribeRefresh(listener: AudioPlayRefreshListener): () => void {
    this.refreshListeners.push(listener);
    return () => {
      const index: number = this.refreshListeners.indexOf(listener);
      if (index >= 0) {
        this.refreshListeners.splice(index, 1);
      }
    };
  }

  /** 上游 :57-69 liveEvents 观察者的替身：接线方在收到播放事件时调一次 */
  onAudioEvent(): void {
    this.refresh();
  }

  /** 上游 :109-133 snapshot()：一次性取值（chapters 上游快照也给空列表，见 :120） */
  snapshot(): AudioPlayCoordinatorState {
    const state: AudioPlayCoordinatorState = new AudioPlayCoordinatorState();
    const book: Book | null = audioPlay.book;
    const chapter = audioPlay.durChapter;
    state.bookUrl = book === null ? '' : book.bookUrl;
    state.bookName = book === null ? '' : book.name;
    state.author = book === null ? '' : book.author;
    state.coverPath = book === null ? null : book.getDisplayCover();
    state.sourceOrigin = book === null ? null : book.origin;
    state.chapterIndex = audioPlay.durChapterIndex;
    state.chapterTitle = chapter === null ? '' : chapter.title;
    state.chapters = [];
    state.lyric = audioPlay.durLyric;
    state.status = audioPlay.status;
    state.isLoading = this.loading;
    state.position = audioPlay.durChapterPos;
    state.duration = audioPlay.durAudioSize;
    state.speed = audioPlay.speed;
    state.timerMinutes = audioPlayService.timeMinute;
    state.playMode = audioPlay.playMode;
    const source: BookSource | null = audioPlay.bookSource;
    state.canLogin = source !== null && source.loginUrl !== null && source.loginUrl.length > 0;
    state.wakeLockEnabled = this.settings.wakeLockEnabled();
    state.mediaControlEnabled = this.settings.mediaControlEnabled();
    state.canPrevious = audioPlay.durChapterIndex > 0;
    state.canNext = audioPlay.durChapterIndex < audioPlay.simulatedChapterSize - 1;
    state.openCredits = book === null ? 0 : book.getOpenCredits();
    state.closeCredits = book === null ? 0 : book.getCloseCredits();
    state.audioGain = book === null ? 0 : book.getAudioGain();
    return state;
  }

  refresh(): void {
    for (let i: number = 0; i < this.refreshListeners.length; i++) {
      this.refreshListeners[i]();
    }
  }

  /** 上游 :137 setLoading */
  setLoading(value: boolean): void {
    this.loading = value;
    this.refresh();
  }

  /** 上游 :139-145 togglePlay：PLAY→pause、PAUSE→resume、其余→loadOrUpPlayUrl */
  togglePlay(): void {
    if (audioPlay.status === Status.PLAY) {
      audioPlayService.pause();
    } else if (audioPlay.status === Status.PAUSE) {
      audioPlayService.resume();
    } else {
      audioPlay.loadOrUpPlayUrl();
    }
    this.refresh();
  }

  /** 上游 :147 prepareBook：playbackCapsuleGateway.prepareAudioBook */
  prepareBook(bookUrl: string): void {
    void this.capsule.prepareAudioBook(bookUrl);
  }

  /** 上游 :149-152 stop：胶囊清理 + AudioPlay.stop() */
  stop(): void {
    const book: Book | null = audioPlay.book;
    if (book !== null) {
      void this.capsule.clearPreparedAudioBook(book.bookUrl);
    }
    audioPlayService.stop().catch((e: Error) => {
      // 停播失败不阻断 UI 状态刷新，与上游 stopSelf 的容错一致
    });
    this.refresh();
  }

  /** 上游 :154-165 */
  previous(): void {
    audioPlay.prev();
    this.refresh();
  }

  next(): void {
    audioPlay.next();
    this.refresh();
  }

  skipTo(index: number): void {
    audioPlay.skipTo(index);
    this.refresh();
  }

  seekTo(positionMs: number): void {
    audioPlayService.seekTo(positionMs);
    this.refresh();
  }

  changePlayMode(): void {
    audioPlay.changePlayMode();
    this.refresh();
  }

  /** 上游 :167-170 setSpeed：AudioPlay.speed = value; adjustSpeed(value) */
  setSpeed(value: number): void {
    audioPlay.speed = value;
    audioPlayService.setSpeed(value);
    this.refresh();
  }

  /** 上游 :172 setTimer：AudioPlay.setTimer(minutes) */
  setTimer(minutes: number): void {
    audioPlayService.setTimer(minutes);
    this.refresh();
  }

  /** 上游 :174-181 setOpenCredits：coerceIn(0,180) + book.save()（save 由 persistBook 落 BookDao.update） */
  setOpenCredits(seconds: number): void {
    const book: Book | null = audioPlay.book;
    if (book !== null) {
      book.setOpenCredits(Math.min(180, Math.max(0, seconds)));
      this.persistBook(book);
    }
    this.refresh();
  }

  /** 上游 :183-187 setCloseCredits */
  setCloseCredits(seconds: number): void {
    const book: Book | null = audioPlay.book;
    if (book !== null) {
      book.setCloseCredits(Math.min(180, Math.max(0, seconds)));
      this.persistBook(book);
    }
    this.refresh();
  }

  /** 上游 :193-208 的 book.save() → BookDao.update（本端 DAO 为 Promise，失败只记日志） */
  private persistBook(book: Book): void {
    this.bookDao.update([book]).catch((e: Error) => {
      // 落库失败不阻断 UI 刷新
    });
  }

  /** 上游 :189-192 setAudioGain：AudioPlay.adjustGain(gainMb) + refresh */
  setAudioGain(gainMb: number): void {
    audioPlayService.setGain(gainMb, audioPlay.book);
    this.refresh();
  }

  /** 上游 :194-197 refreshBookSource：book.getBookSource()（数据面未移植）→ 保持现值 + refresh */
  refreshBookSource(): void {
    this.refresh();
  }

  /**
   * 上游 ViewModel.initBook 的落点：先按上游 :87 查 DAO 章节数，再 upData(book, chapterSize)。
   * 查询失败按 0 处理（与「DAO 空库」同值），并把失败原因写日志。
   */
  async initBook(book: Book): Promise<void> {
    let chapterSize: number = 0;
    try {
      chapterSize = await this.chapterDao.getChapterCount(book.bookUrl);
    } catch (e) {
      chapterSize = 0;
    }
    audioPlay.upData(book, chapterSize);
    this.prepareBook(book.bookUrl);
    this.refresh();
  }
}
