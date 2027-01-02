/**
 * 听书的后台播放支撑：AVSession（播控中心）+ 长时任务（AUDIO_PLAYBACK）—— 上游 service/AudioPlayService.kt
 * 的 MediaSessionCompat/NotificationCompat/前台服务那一套的鸿蒙侧落法。
 *
 * 形态沿用 service/audio/ReadAloudBackgroundTask.ets（同一套平台 API、同样的失败语义：只记日志不抛），
 * 差异是听书需要「上一章/下一章/进度拖拽」三个播控指令，所以这里注册 on('play'/'pause'/'stop'/
 * 'playNext'/'playPrevious'/'seek') 回调，交给控制层执行。
 *
 * 上游逐条对照（判据：已落 / 未落）：
 *  - initMediaSession(:537-587)        → 已落：createAVSession + activate + 六个媒体回调（本文件 ensureSession/registerCallbacks）
 *  - upMediaSessionPlaybackState(:513) → 已落：updatePlaybackState（PLAY/PAUSE/STOP + position + speed）
 *  - upMediaMetadata(:397-410)         → 部分落：AVMetadata 有 title/artist/album，**没有** MediaMetadataCompat 的
 *                                        METADATA_KEY_DURATION/ALBUM_ART 语义；封面图未接（AVSession 需 avQueue/封面接口，本轮不做）
 *  - createNotification(:638-700)      → 未落（Android NotificationCompat.MediaStyle 不存在对应物）；
 *                                        AVSession 由系统播控中心呈现，**不产生通知栏**。属平台不可用，不是本轮偷懒。
 *  - upAudioPlayNotification(:711-724) → 未落：同上（无通知对象可更新）
 *  - startForegroundNotification(:725-739) → 部分落：等价能力 = 长时任务 AUDIO_PLAYBACK（startBackgroundRunning）
 *  - choiceMediaStyle(:701-710)        → 未落：MEDIA_STYLE_* 是 Android 通知样式，平台无对应
 *
 * C 类替身范围：
 *  - 可证：会话创建/激活/元数据与播放态写入的调用序列、媒体键回调分发到控制层、长时任务申请/释放
 *  - 失效：通知栏呈现（本端无通知）、锁屏封面的清晰度/圆角、媒体键长按快进（AVSession 的 fastForward 未接）、
 *          通知渠道/前台服务类型（Android 特有）、亮屏/锁屏媒体面板的平台差异
 *
 * 需要模块权限：ohos.permission.KEEP_BACKGROUND_RUNNING（module.json5 声明，属入口配置，不在本文件域）。
 */
import { avSession as AVSessionManager } from '@kit.AVSessionKit';
import { backgroundTaskManager } from '@kit.BackgroundTasksKit';
import { common, wantAgent, WantAgent } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { Logger } from '../../utils/AppLog';
import { Status } from '../../constant/Status';

/** 播控中心指令出口（控制层实现；上游 MediaSessionCompat.Callback） */
export interface AudioPlayMediaControlListener {
  onPlay: () => void;
  onPause: () => void;
  onStop: () => void;
  onPlayNext: () => void;
  onPlayPrevious: () => void;
  onSeek: (positionMs: number) => void;
}

export class AudioPlayBackgroundTask {
  private static readonly TAG: string = 'AudioPlayBackgroundTask';
  /** 会话 tag 与朗读区分，避免两个会话抢同一个播控面板 */
  private static readonly SESSION_TAG: string = 'legado-audio-play';

  private context: common.UIAbilityContext | null = null;
  private session: AVSessionManager.AVSession | null = null;
  private running: boolean = false;
  private listener: AudioPlayMediaControlListener | null = null;

  setContext(context: common.UIAbilityContext): void {
    this.context = context;
  }

  setListener(listener: AudioPlayMediaControlListener | null): void {
    this.listener = listener;
  }

  isActive(): boolean {
    return this.session !== null;
  }

  isBackgroundRunning(): boolean {
    return this.running;
  }

  /** 上游 initMediaSession：建会话 + 激活 + 注册媒体回调（幂等） */
  async ensureSession(): Promise<boolean> {
    if (this.session !== null) {
      return true;
    }
    const context: common.UIAbilityContext | null = this.context;
    if (context === null) {
      Logger.warn(AudioPlayBackgroundTask.TAG + ': 未注入 context，跳过 AVSession');
      return false;
    }
    try {
      const session: AVSessionManager.AVSession =
        await AVSessionManager.createAVSession(context, AudioPlayBackgroundTask.SESSION_TAG, 'audio');
      this.session = session;
      this.registerCallbacks(session);
      await session.activate();
      return true;
    } catch (e) {
      const error = e as BusinessError;
      Logger.error(AudioPlayBackgroundTask.TAG + ': 创建 AVSession 失败 code=' +
        error.code.toString() + ' message=' + error.message);
      return false;
    }
  }

  /** 上游 onMediaButtonEvent(:546-587) 的替身：播控中心六个指令 */
  private registerCallbacks(session: AVSessionManager.AVSession): void {
    session.on('play', () => {
      const listener: AudioPlayMediaControlListener | null = this.listener;
      if (listener !== null) {
        listener.onPlay();
      }
    });
    session.on('pause', () => {
      const listener: AudioPlayMediaControlListener | null = this.listener;
      if (listener !== null) {
        listener.onPause();
      }
    });
    session.on('stop', () => {
      const listener: AudioPlayMediaControlListener | null = this.listener;
      if (listener !== null) {
        listener.onStop();
      }
    });
    session.on('playNext', () => {
      const listener: AudioPlayMediaControlListener | null = this.listener;
      if (listener !== null) {
        listener.onPlayNext();
      }
    });
    session.on('playPrevious', () => {
      const listener: AudioPlayMediaControlListener | null = this.listener;
      if (listener !== null) {
        listener.onPlayPrevious();
      }
    });
    session.on('seek', (timeMs: number) => {
      const listener: AudioPlayMediaControlListener | null = this.listener;
      if (listener !== null) {
        listener.onSeek(timeMs);
      }
    });
  }

  /** 上游 upMediaMetadata(:397-410)：标题/作者/副标题（封面未接，见文件头 C 类说明） */
  async updateMetadata(bookName: string, author: string, chapterTitle: string): Promise<void> {
    const session: AVSessionManager.AVSession | null = this.session;
    if (session === null) {
      return;
    }
    const metadata: AVSessionManager.AVMetadata = {
      assetId: 'legado-audio-play',
      title: chapterTitle,
      artist: author,
      album: bookName
    };
    try {
      await session.setAVMetadata(metadata);
    } catch (e) {
      const error = e as BusinessError;
      Logger.warn(AudioPlayBackgroundTask.TAG + ': setAVMetadata 失败 ' + error.message);
    }
  }

  /** 上游 upMediaSessionPlaybackState(:513-535)：PLAY/PAUSE/STOP + 进度 + 倍速 */
  async updatePlaybackState(status: number, positionMs: number, speed: number): Promise<void> {
    const session: AVSessionManager.AVSession | null = this.session;
    if (session === null) {
      return;
    }
    let state: AVSessionManager.PlaybackState = AVSessionManager.PlaybackState.PLAYBACK_STATE_STOP;
    if (status === Status.PLAY) {
      state = AVSessionManager.PlaybackState.PLAYBACK_STATE_PLAY;
    } else if (status === Status.PAUSE) {
      state = AVSessionManager.PlaybackState.PLAYBACK_STATE_PAUSE;
    }
    const playbackState: AVSessionManager.AVPlaybackState = {
      state: state,
      speed: speed,
      position: {
        elapsedTime: Math.max(0, Math.floor(positionMs)),
        updateTime: Date.now()
      }
    };
    try {
      await session.setAVPlaybackState(playbackState);
    } catch (e) {
      const error = e as BusinessError;
      Logger.warn(AudioPlayBackgroundTask.TAG + ': setAVPlaybackState 失败 ' + error.message);
    }
  }

  /** 上游 startForegroundNotification 的等价能力：AUDIO_PLAYBACK 长时任务（退后台继续播） */
  async startBackgroundRunning(): Promise<boolean> {
    if (this.running) {
      return true;
    }
    const context: common.UIAbilityContext | null = this.context;
    if (context === null) {
      Logger.warn(AudioPlayBackgroundTask.TAG + ': 未注入 context，无法申请长时任务');
      return false;
    }
    if (!(await this.ensureSession())) {
      return false;
    }
    try {
      const info: wantAgent.WantAgentInfo = {
        wants: [{
          bundleName: context.abilityInfo.bundleName,
          abilityName: context.abilityInfo.name
        }],
        actionType: wantAgent.OperationType.START_ABILITY,
        requestCode: 0
      };
      const agent: WantAgent = await wantAgent.getWantAgent(info);
      await backgroundTaskManager.startBackgroundRunning(context,
        backgroundTaskManager.BackgroundMode.AUDIO_PLAYBACK, agent);
      this.running = true;
      Logger.info(AudioPlayBackgroundTask.TAG + ': 已申请 AUDIO_PLAYBACK 长时任务');
      return true;
    } catch (e) {
      const error = e as BusinessError;
      Logger.error(AudioPlayBackgroundTask.TAG + ': startBackgroundRunning 失败 code=' +
        error.code.toString() + ' message=' + error.message);
      return false;
    }
  }

  /** 上游 onDestroy/stopSelf：结束长时任务 + 销毁会话 */
  async stop(): Promise<void> {
    const context: common.UIAbilityContext | null = this.context;
    if (this.running && context !== null) {
      try {
        await backgroundTaskManager.stopBackgroundRunning(context);
      } catch (e) {
        const error = e as BusinessError;
        Logger.warn(AudioPlayBackgroundTask.TAG + ': stopBackgroundRunning 失败 ' + error.message);
      }
      this.running = false;
    }
    const session: AVSessionManager.AVSession | null = this.session;
    this.session = null;
    if (session !== null) {
      try {
        await session.destroy();
      } catch (e) {
        const error = e as BusinessError;
        Logger.warn(AudioPlayBackgroundTask.TAG + ': session.destroy 失败 ' + error.message);
      }
    }
  }
}
