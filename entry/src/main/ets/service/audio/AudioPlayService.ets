/**
 * 听书播放服务（控制层）—— 上游 service/AudioPlayService.kt(755 行)，pin 2e2c63c3。
 *
 * 判层：控制层（**不产 golden**，判据=功能点 + 可操作结果；Lead 2026-12-03 裁定）。
 * 本文件只落「状态/动作/分支/调用顺序」；播放器复用 help/audio/readaloud/playback/ReadAloudAudioPlayer
 * 的 AVPlayer 包装（不另造一套），媒体会话/通知/长时任务走 service/audio/AudioPlayBackgroundTask.ets（③ 已接）。
 *
 * 平台替身（C 类）：
 *  - Android Service/Intent/AudioFocus/WakeLock → 无对应；本类以 isRun/paused 状态位 + 调用方驱动的生命周期表达，
 *    可证 = 状态位与动作顺序；失效 = 系统级前台服务、音频焦点仲裁、唤醒锁、进程被回收后的恢复。
 *  - ExoPlayer.setPlaybackSpeed(Float 任意值) → AVPlayer.setSpeed(PlaybackSpeed 10 档)；
 *    可证 = 10 档映射表（ReadAloudAudioPlayer.toPlaybackSpeed）；失效 = 任意倍速（如 1.1x）。
 *  - LoudnessEnhancer(mB) → AVPlayer.setVolume(0..1)；可证 = 衰减方向与 0..1 限幅；失效 = 正增益放大量、频响。
 *  - AudioPlayService 的 @JvmStatic companion 字段按类静态语义落在实例字段上（进程内单例 audioPlayService）。
 */
import { audioPlay } from '../../model/audio/AudioPlay';
import { Book } from '../../data/entities/Book';
import { ReadAloudAudioPlayer } from '../../help/audio/readaloud/playback/ReadAloudAudioPlayer';
import { AudioPlayBackgroundTask } from './AudioPlayBackgroundTask';
import { BusinessError } from '@kit.BasicServicesKit';
import { Logger } from '../../utils/AppLog';

/** 上游 constant/Status.kt：STOP=0、PLAY=1、PAUSE=3（上游没有 2，原样保留） */
export class AudioPlayStatus {
  static readonly STOP: number = 0;
  static readonly PLAY: number = 1;
  static readonly PAUSE: number = 3;
}

/**
 * 控制层出口（替身上游的 EventBus + 回调 + Context.startService 指令）。
 * 属性式函数类型：ArkTS 对「带方法的接口」的对象字面量更严格，属性式最稳。
 */
export interface AudioPlayServiceListener {
  onStateChanged: (status: number) => void;
  onProgress: (positionMs: number) => void;
  onChapterCompleted: () => void;
  onError: (message: string) => void;
  /** 上游 resume() 里 url 为空 → AudioPlay.loadOrUpPlayUrl()；本端把「重新取流」交回控制方 */
  onNeedReload: () => void;
}

export class AudioPlayService {
  private static readonly TAG: string = 'AudioPlayService';
  /** 上游 companion：isRun */
  isRun: boolean = false;
  /** 上游 companion：pause = true（字段名加 d：pause() 已是方法名，ArkTS 同名会 Duplicate identifier） */
  paused: boolean = true;
  /** 上游 companion：timeMinute（定时停止的分钟数） */
  timeMinute: number = 0;
  /** 上游 field：url */
  url: string = '';
  /** 上游 field：position（毫秒） */
  position: number = 0;
  /** 上游 field：playSpeed */
  playSpeed: number = 1;
  /** 上游 field：gain（LoudnessEnhancer 的 mB，-6000..6000） */
  gain: number = 0;

  private durationMs: number = 0;
  private completionEmitted: boolean = false;
  private player: ReadAloudAudioPlayer = new ReadAloudAudioPlayer();
  private listener: AudioPlayServiceListener | null = null;
  /** ③ 媒体会话/长时任务（EntryAbility 注入 context 后由接线方 attach；null = 未接，服务照常前台播） */
  private backgroundTask: AudioPlayBackgroundTask | null = null;
  /** 定时停止的计时器 id（-1 = 未设置）；上游 PlaybackTimer 未移植，见 setTimer */
  private timerId: number = -1;

  constructor() {
    this.bindPlayer();
  }

  setListener(listener: AudioPlayServiceListener | null): void {
    this.listener = listener;
  }

  /**
   * ③ 挂载媒体会话/后台任务（上游 initMediaSession(:537) + startForegroundNotification(:725)）。
   * 同时把播控中心六个指令接到本服务的动作上；重复调用幂等（覆盖旧任务）。
   */
  attachBackgroundTask(task: AudioPlayBackgroundTask): void {
    this.backgroundTask = task;
    task.setListener({
      onPlay: () => {
        this.resume();
      },
      onPause: () => {
        this.pause();
      },
      onStop: () => {
        this.stop().catch((e: BusinessError) => {
          Logger.warn(AudioPlayService.TAG + ': 播控 stop 失败 ' + (e as Error).message);
        });
      },
      onPlayNext: () => {
        this.onChapterCompleted();
      },
      onPlayPrevious: () => {
        audioPlay.prev();
      },
      onSeek: (positionMs: number) => {
        this.seekTo(positionMs);
      }
    });
  }

  /** 上游 startForegroundNotification(:725-739) 的等价能力：申请 AUDIO_PLAYBACK 长时任务 */
  async startBackgroundRunning(): Promise<boolean> {
    const task: AudioPlayBackgroundTask | null = this.backgroundTask;
    if (task === null) {
      return false;
    }
    return task.startBackgroundRunning();
  }

  /**
   * 上游 play() :269-272 的片头跳过：
   *   skipStartMs = book.getOpenCredits() * 1000
   *   playtime = if (position == 0) skipStartMs else position
   */
  resolveStartPosition(book: Book | null, position: number): number {
    if (position !== 0) {
      return position;
    }
    const openCredits: number = book === null ? 0 : book.getOpenCredits();
    return openCredits * 1000;
  }

  /**
   * 上游 play()：把 url 交给播放器并起播（上游先 AnalyzeUrl.getMediaItem，再 seekTo(playtime)）。
   * 本端 url 由调用方（章节加载/书源解析）给好；返回是否起播成功。
   */
  async playUrl(url: string, startPositionMs: number): Promise<boolean> {
    this.url = url;
    this.position = Math.max(0, Math.floor(startPositionMs));
    this.completionEmitted = false;
    this.isRun = true;
    const ok: boolean = await this.player.playUrl(url, null);
    if (!ok) {
      this.setStatus(AudioPlayStatus.STOP);
      return false;
    }
    this.paused = false;
    if (this.position > 0) {
      this.player.seekTo(this.position);
    }
    if (this.playSpeed !== 1) {
      this.player.setSpeed(this.playSpeed);
    }
    this.player.setVolume(AudioPlayService.volumeOfGain(this.gain));
    this.player.resume();
    this.setStatus(AudioPlayStatus.PLAY);
    // ③ 起播后把书目/章节推到播控中心（上游 play() 里 upAudioPlayNotification + upMediaMetadata）
    this.syncMetadata();
    return true;
  }

  /** 上游 play() 的完整入口：按片头设置决定起播位置 */
  async playChapter(book: Book | null, url: string): Promise<boolean> {
    return this.playUrl(url, this.resolveStartPosition(book, this.position));
  }

  /** 上游 pause() :283-306：记住当前位置、暂停、状态置 PAUSE */
  pause(): void {
    this.position = this.player.getPositionMs();
    this.player.pause();
    this.paused = true;
    this.setStatus(AudioPlayStatus.PAUSE);
  }

  /** 上游 resume() :309-335：url 为空则回退到「重新取流」 */
  resume(): boolean {
    if (this.url.length === 0) {
      const listener: AudioPlayServiceListener | null = this.listener;
      if (listener !== null) {
        listener.onNeedReload();
      }
      return false;
    }
    this.player.resume();
    this.paused = false;
    this.setStatus(AudioPlayStatus.PLAY);
    return true;
  }

  /** 上游 stop()/onDestroy：释放播放器、清空 url 与进度 */
  async stop(): Promise<void> {
    await this.player.release();
    this.isRun = false;
    this.url = '';
    this.position = 0;
    this.durationMs = 0;
    this.paused = true;
    this.setStatus(AudioPlayStatus.STOP);
  }

  /** 上游 adjustProgress() :337-341：position = 目标；exoPlayer.seekTo(position) */
  seekTo(positionMs: number): void {
    const target: number = Math.max(0, Math.floor(positionMs));
    this.position = target;
    this.completionEmitted = false;
    this.player.seekTo(target);
  }

  /**
   * 上游 AudioPlay.setTimer(:375-390) → IntentAction.setTimer → PlaybackTimer.normalize(minute)。
   * PlaybackTimer 未移植：本端 clamp 0..120 分钟后用 setTimeout 到点停播；0 = 取消。
   * 可证 = 到点调 stop() 且 timeMinute 归零；失效 = 跨进程/被系统冻结的计时精度、通知栏倒计时。
   */
  setTimer(minutes: number): void {
    const normalized: number = Math.min(120, Math.max(0, Math.floor(minutes)));
    this.timeMinute = normalized;
    if (this.timerId !== -1) {
      clearTimeout(this.timerId);
      this.timerId = -1;
    }
    if (normalized > 0) {
      this.timerId = setTimeout(() => {
        this.timerId = -1;
        this.timeMinute = 0;
        this.stop().catch((e: BusinessError) => {
          Logger.warn(AudioPlayService.TAG + ': 定时停止失败 ' + (e as Error).message);
        });
      }, normalized * 60000);
    }
  }

  /**
   * 上游 AudioPlay.play()(:226-232) 的服务侧落点：从当前位置续播。
   * 注意：这里**不是** loadOrUpPlayUrl —— 那个公开入口在数据面（AudioPlay.loadOrUpPlayUrl），
   * service 只实现 host 端口 play/playNew，避免跨层调用数据面的 private 方法。
   */
  play(): void {
    this.resume();
  }

  /** 上游 AudioPlay.playNew()(:234-246)：新章节从头播 */
  playNew(): void {
    this.position = 0;
    this.player.seekTo(0);
    this.resume();
  }

  /** 上游 upSpeed() :346-357：playSpeed = speed; setPlaybackSpeed(playSpeed) */
  setSpeed(speed: number): void {
    this.playSpeed = speed;
    audioPlay.speed = speed;
    this.player.setSpeed(speed);
  }

  /** 上游 adjustGain()（AudioPlay.kt:292）+ applyGain() :492-511：持久化 + 立即生效 */
  setGain(gainMb: number, book: Book | null): void {
    this.gain = gainMb;
    if (book !== null) {
      book.setAudioGain(gainMb);
    }
    this.player.setVolume(AudioPlayService.volumeOfGain(gainMb));
  }

  /**
   * 上游 upPlayProgress() :461-490：跑到「时长 - 片尾」即算本章播完 → next / 上报。
   * 片尾 = book.getCloseCredits() * 1000（上游 :463）。
   */
  handleProgress(positionMs: number, durationMs: number, book: Book | null): void {
    this.position = positionMs;
    this.durationMs = durationMs;
    const listener: AudioPlayServiceListener | null = this.listener;
    if (listener !== null) {
      listener.onProgress(positionMs);
    }
    const closeCreditsMs: number = (book === null ? 0 : book.getCloseCredits()) * 1000;
    if (durationMs > 0 && positionMs >= durationMs - closeCreditsMs && !this.completionEmitted) {
      this.completionEmitted = true;
      this.onChapterCompleted();
    }
  }

  /** 上游 onPlaybackStateChanged(ENDED)/doDs ：本章结束 → AudioPlay.next() 的队列推进 */
  onChapterCompleted(): void {
    const move = audioPlay.next();
    const listener: AudioPlayServiceListener | null = this.listener;
    if (move.moved) {
      this.position = 0;
      this.completionEmitted = false;
      if (listener !== null) {
        listener.onChapterCompleted();
      }
    } else {
      this.paused = true;
      this.setStatus(AudioPlayStatus.STOP);
    }
  }

  /** 上游 applyGain 的替身映射：mB → 0..1 线性音量（只保衰减方向） */
  static volumeOfGain(gainMb: number): number {
    const linear: number = 1 + gainMb / 6000;
    return Math.min(1, Math.max(0, linear));
  }

  getDurationMs(): number {
    return this.durationMs;
  }

  private bindPlayer(): void {
    this.player.setListener({
      onComplete: () => {
        this.onChapterCompleted();
      },
      onError: (message: string) => {
        this.isRun = false;
        this.setStatus(AudioPlayStatus.STOP);
        const listener: AudioPlayServiceListener | null = this.listener;
        if (listener !== null) {
          listener.onError(message);
        }
      }
    });
  }

  private setStatus(status: number): void {
    audioPlay.status = status;
    this.syncPlaybackState();
    const listener: AudioPlayServiceListener | null = this.listener;
    if (listener !== null) {
      listener.onStateChanged(status);
    }
  }

  /** ③ 把播放态同步到播控中心（上游 upMediaSessionPlaybackState(:513)）；未接任务时静默 */
  private syncPlaybackState(): void {
    const task: AudioPlayBackgroundTask | null = this.backgroundTask;
    if (task === null) {
      return;
    }
    task.updatePlaybackState(audioPlay.status, this.position, this.playSpeed)
      .catch((e: BusinessError) => {
        Logger.warn(AudioPlayService.TAG + ': 同步播放态失败 ' + (e as Error).message);
      });
  }

  /** ③ 把书目/章节同步到播控中心（上游 upMediaMetadata(:397)）；未接任务时静默 */
  private syncMetadata(): void {
    const task: AudioPlayBackgroundTask | null = this.backgroundTask;
    if (task === null) {
      return;
    }
    const book = audioPlay.book;
    const chapter = audioPlay.durChapter;
    const bookName: string = book === null ? '' : book.name;
    const author: string = book === null ? '' : book.author;
    const chapterTitle: string = chapter === null ? '' : chapter.title;
    task.updateMetadata(bookName, author, chapterTitle).catch((e: BusinessError) => {
      Logger.warn(AudioPlayService.TAG + ': 同步元数据失败 ' + (e as Error).message);
    });
  }
}

/** 上游 object 内 @JvmStatic 的进程级单例 */
export const audioPlayService: AudioPlayService = new AudioPlayService();
