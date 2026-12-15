/**
 * 朗读的后台播放支撑：AVSession（播控中心）+ 长时任务（AUDIO_PLAYBACK）。
 *
 * 上游对照：BaseReadAloudService 里的 MediaSessionCompat + 前台服务 + 通知那一套。
 * 鸿蒙侧按平台要求落地（MCP 知识库 avsession-background-scene / avsession-access-scene）：
 *   1. 需要一个长期持有的 AVSession 实例（放局部变量会被回收，系统会强制暂停音频）；
 *   2. 设置 AVMetadata（标题/作者）与 AVPlaybackState（播放/暂停/进度），播控中心据此展示；
 *   3. 退后台要继续播，必须申请长时任务 BackgroundMode.AUDIO_PLAYBACK（= 2）；
 *   4. 长时任务需要 wantAgent 指向本应用 ability。
 *
 * 需要模块权限：ohos.permission.KEEP_BACKGROUND_RUNNING（在 entry/src/main/module.json5 的
 * requestPermissions 里声明；那属于入口配置，不在本批文件域，已在 INVENTORY §7 标注）。
 *
 * 失败语义：任一平台调用失败都只记日志并返回 false，不抛给朗读主循环——后台能力拿不到时，
 * 前台朗读照常，只是退后台可能被系统挂起（这与「静默假成功后崩掉」相比是更诚实的行为）。
 *
 * 通知栏条目 / 媒体键 / 锁屏控制（上游 BaseReadAloudService.kt:1607-1805 + receiver/MediaButtonReceiver.kt）：
 *   - 通知栏条目 = 播控中心的 AVSession 媒体卡片（元数据 + 播放态 + 点按回到应用），
 *     对应上游 createNotification / createAndroidMediaControlNotification；
 *   - 媒体键与锁屏键 = AVSession 的 'play'/'pause'/'stop'/'playNext'/'playPrevious'/'handleKeyEvent'
 *     回调，对应上游 MediaSessionCompat.Callback（:1464-1508）与 MediaButtonReceiver；
 *   - 上游的「通知点回来开阅读页」（readAloudActivityPendingIntent）在鸿蒙侧只能拉起同一个
 *     UIAbility，没有等价的「带 bookUrl 直开阅读页」入口 → 登记为平台替身（见 docs/known-deviations.md）。
 */
import { avSession as AVSessionManager } from '@kit.AVSessionKit';
import { backgroundTaskManager } from '@kit.BackgroundTasksKit';
import { common, wantAgent, WantAgent } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { Logger } from '../../utils/AppLog';

/**
 * 接收播控中心 / 锁屏 / 蓝牙耳机按键回调（上游 MediaSessionCompat.Callback + MediaButtonReceiver 的等价物）。
 *
 * 实现方（ReadAloud/阅读模型）自己决定：按键要展开成「段级还是章级」（mediaButtonPerNext）、
 * 要不要启动朗读（readAloudByMediaButton / mediaButtonOnExit）——本类只做平台回调转发，
 * 决策与其三条偏好消费者见 service/audio/ReadAloudMediaControl.ets。
 */
export interface ReadAloudMediaControlListener {
  onPlay(): void;
  onPause(): void;
  onStop(): void;
  onPlayNext(): void;
  onPlayPrevious(): void;
  onMediaKey(keyCode: number): void;
}

/**
 * 按键值归一（上游 KeyEvent.KEYCODE_* → 本端判定用的按键名）。
 * 数值取自 @ohos.multimodalInput.keyCode.d.ts:74-98,773-781（与 Android KeyEvent 同名常量一致）。
 */
export function mediaKeyFromKeyCode(keyCode: number): string {
  if (keyCode === 10 || keyCode === 2085 || keyCode === 2086) {
    return 'PLAY_PAUSE';
  }
  if (keyCode === 11) {
    return 'STOP';
  }
  if (keyCode === 12) {
    return 'NEXT';
  }
  if (keyCode === 13) {
    return 'PREVIOUS';
  }
  return 'OTHER';
}

/** 把六个播控中心回调转成注入的函数（ArkTS 不接受对象字面量赋给接口类型）。 */
export class ReadAloudMediaControlTarget implements ReadAloudMediaControlListener {
  private play: () => void = (): void => {};
  private pause: () => void = (): void => {};
  private stopFn: () => void = (): void => {};
  private next: () => void = (): void => {};
  private previous: () => void = (): void => {};
  private mediaKey: (keyCode: number) => void = (keyCode: number): void => {};

  setPlay(fn: () => void): void { this.play = fn; }
  setPause(fn: () => void): void { this.pause = fn; }
  setStop(fn: () => void): void { this.stopFn = fn; }
  setNext(fn: () => void): void { this.next = fn; }
  setPrevious(fn: () => void): void { this.previous = fn; }
  setMediaKey(fn: (keyCode: number) => void): void { this.mediaKey = fn; }

  onPlay(): void { this.play(); }
  onPause(): void { this.pause(); }
  onStop(): void { this.stopFn(); }
  onPlayNext(): void { this.next(); }
  onPlayPrevious(): void { this.previous(); }
  onMediaKey(keyCode: number): void { this.mediaKey(keyCode); }
}

export class ReadAloudBackgroundTask {
  private static readonly TAG: string = 'ReadAloudBackgroundTask';
  private static readonly SESSION_TAG: string = 'legado-read-aloud';

  private context: common.UIAbilityContext | null = null;
  private session: AVSessionManager.AVSession | null = null;
  private running: boolean = false;
  private listener: ReadAloudMediaControlListener | null = null;

  /** EntryAbility 创建时注入 context（唯一需要 context 的地方）。 */
  setContext(context: common.UIAbilityContext): void {
    this.context = context;
  }

  /** 注入播控中心回调消费者（幂等；会话已建时立即注册）。 */
  setMediaControlListener(listener: ReadAloudMediaControlListener): void {
    this.listener = listener;
    const session = this.session;
    if (session !== null) {
      this.registerMediaControl(session);
    }
  }

  isActive(): boolean {
    return this.session !== null;
  }

  isBackgroundRunning(): boolean {
    return this.running;
  }

  /** 建会话并激活（幂等）。 */
  async ensureSession(): Promise<boolean> {
    if (this.session !== null) {
      return true;
    }
    const context = this.context;
    if (context === null) {
      Logger.warn(ReadAloudBackgroundTask.TAG + ': 未注入 context，跳过 AVSession');
      return false;
    }
    try {
      const session: AVSessionManager.AVSession =
        await AVSessionManager.createAVSession(context, ReadAloudBackgroundTask.SESSION_TAG, 'audio');
      this.session = session;
      this.registerMediaControl(session);
      await this.activate();
      return true;
    } catch (e) {
      const error = e as BusinessError;
      Logger.error(ReadAloudBackgroundTask.TAG + ': 创建 AVSession 失败 code=' +
        error.code.toString() + ' message=' + error.message);
      return false;
    }
  }

  /**
   * 注册播控中心 / 锁屏 / 耳机键回调（上游 MediaSessionCompat.Callback :1464-1506 +
   * MediaButtonReceiver.handleIntent :42-74）。
   *
   * 每条 play/pause/... 只做一次转发；「按段还是按章」的判定不在这里（见 ReadAloudMediaControl）。
   */
  private registerMediaControl(session: AVSessionManager.AVSession): void {
    try {
      session.on('play', () => {
        const listener = this.listener;
        if (listener !== null) {
          listener.onPlay();
        }
      });
      session.on('pause', () => {
        const listener = this.listener;
        if (listener !== null) {
          listener.onPause();
        }
      });
      session.on('stop', () => {
        const listener = this.listener;
        if (listener !== null) {
          listener.onStop();
        }
      });
      session.on('playNext', () => {
        const listener = this.listener;
        if (listener !== null) {
          listener.onPlayNext();
        }
      });
      session.on('playPrevious', () => {
        const listener = this.listener;
        if (listener !== null) {
          listener.onPlayPrevious();
        }
      });
      // 锁屏 / 蓝牙耳机 / 有线耳机键：上游 onMediaButtonEvent -> MediaButtonReceiver.handleIntent。
      session.on('handleKeyEvent', (event: object) => {
        const listener = this.listener;
        if (listener !== null) {
          const raw = event as Record<string, Object>;
          const keyCode = typeof raw['keyCode'] === 'number' ? raw['keyCode'] as number : -1;
          listener.onMediaKey(keyCode);
        }
      });
    } catch (e) {
      const error = e as BusinessError;
      Logger.warn(ReadAloudBackgroundTask.TAG + ': 注册媒体键回调失败 ' + error.message);
    }
  }

  /**
   * 通知栏点按回跳（上游 setContentIntent / readAloudActivityPendingIntent）。
   *
   * 鸿蒙侧通知卡片点击只能拉起本 UIAbility 的 WantAgent；上游「带 bookUrl 直开阅读页」没有
   * 等价入口，本端只保证「点通知回到本应用」（平台替身，登记见 known-deviations）。
   */
  private async setLaunchAbility(session: AVSessionManager.AVSession): Promise<void> {
    const context = this.context;
    if (context === null) {
      return;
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
      await session.setLaunchAbility(agent);
    } catch (e) {
      const error = e as BusinessError;
      Logger.warn(ReadAloudBackgroundTask.TAG + ': setLaunchAbility 失败 ' + error.message);
    }
  }

  private async activate(): Promise<void> {
    const session = this.session;
    if (session === null) {
      return;
    }
    await this.setLaunchAbility(session);
    try {
      await session.activate();
    } catch (e) {
      const error = e as BusinessError;
      Logger.error(ReadAloudBackgroundTask.TAG + ': activate 失败 ' + error.message);
    }
  }

  /**
   * 更新播控中心元数据（上游 upMediaMetadata(BaseReadAloudService.kt:800-806) 的等价物）。
   *
   * 展示口径对齐上游 createAndroidMediaControlNotification：标题=书名、副标题=章节标题、
   * 正文=当前朗读句；配合 setLaunchAbility 实现通知卡片点按回跳。
   */
  async updateMetadata(bookName: string, chapterTitle: string, text: string): Promise<void> {
    const session = this.session;
    if (session === null) {
      return;
    }
    const metadata: AVSessionManager.AVMetadata = {
      assetId: 'legado-read-aloud',
      title: bookName,
      artist: chapterTitle,
      album: text
    };
    try {
      await session.setAVMetadata(metadata);
    } catch (e) {
      const error = e as BusinessError;
      Logger.warn(ReadAloudBackgroundTask.TAG + ': setAVMetadata 失败 ' + error.message);
    }
  }

  /** 更新播放状态（播/暂停 + 进度）。 */
  async updatePlaybackState(playing: boolean, positionMs: number): Promise<void> {
    const session = this.session;
    if (session === null) {
      return;
    }
    const state: AVSessionManager.AVPlaybackState = {
      state: playing
        ? AVSessionManager.PlaybackState.PLAYBACK_STATE_PLAY
        : AVSessionManager.PlaybackState.PLAYBACK_STATE_PAUSE,
      position: {
        elapsedTime: positionMs,
        updateTime: Date.now()
      }
    };
    try {
      await session.setAVPlaybackState(state);
    } catch (e) {
      const error = e as BusinessError;
      Logger.warn(ReadAloudBackgroundTask.TAG + ': setAVPlaybackState 失败 ' + error.message);
    }
  }

  /**
   * 申请 AUDIO_PLAYBACK 长时任务（退后台继续播）。
   * wantAgent 指向本 ability；bundleName/abilityName 从 context.abilityInfo 取。
   */
  async startBackgroundRunning(): Promise<boolean> {
    if (this.running) {
      return true;
    }
    const context = this.context;
    if (context === null) {
      Logger.warn(ReadAloudBackgroundTask.TAG + ': 未注入 context，无法申请长时任务');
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
      Logger.info(ReadAloudBackgroundTask.TAG + ': 已申请 AUDIO_PLAYBACK 长时任务');
      return true;
    } catch (e) {
      const error = e as BusinessError;
      Logger.error(ReadAloudBackgroundTask.TAG + ': startBackgroundRunning 失败 code=' +
        error.code.toString() + ' message=' + error.message);
      return false;
    }
  }

  /** 结束长时任务并销毁会话（停止朗读时调用）。 */
  async stop(): Promise<void> {
    const context = this.context;
    if (this.running && context !== null) {
      try {
        await backgroundTaskManager.stopBackgroundRunning(context);
      } catch (e) {
        const error = e as BusinessError;
        Logger.warn(ReadAloudBackgroundTask.TAG + ': stopBackgroundRunning 失败 ' + error.message);
      }
      this.running = false;
    }
    const session = this.session;
    this.session = null;
    if (session !== null) {
      try {
        await session.destroy();
      } catch (e) {
        const error = e as BusinessError;
        Logger.warn(ReadAloudBackgroundTask.TAG + ': session.destroy 失败 ' + error.message);
      }
    }
  }
}
