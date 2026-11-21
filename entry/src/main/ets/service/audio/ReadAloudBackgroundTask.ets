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
 * 失败语义：任一平台调用失败都只记日志并返回 false，不抛给朗读主循环——后台能力拿不到时
 * 前台朗读照常，只是退后台可能被系统挂起（这与「静默假成功后崩掉」相比是更诚实的行为）。
 */
import { avSession as AVSessionManager } from '@kit.AVSessionKit';
import { backgroundTaskManager } from '@kit.BackgroundTasksKit';
import { common, wantAgent, WantAgent } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { Logger } from '../../utils/AppLog';

export class ReadAloudBackgroundTask {
  private static readonly TAG: string = 'ReadAloudBackgroundTask';
  private static readonly SESSION_TAG: string = 'legado-read-aloud';

  private context: common.UIAbilityContext | null = null;
  private session: AVSessionManager.AVSession | null = null;
  private running: boolean = false;

  /** EntryAbility 创建时注入 context（唯一需要 context 的地方）。 */
  setContext(context: common.UIAbilityContext): void {
    this.context = context;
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
      await this.activate();
      return true;
    } catch (e) {
      const error = e as BusinessError;
      Logger.error(ReadAloudBackgroundTask.TAG + ': 创建 AVSession 失败 code=' +
        error.code.toString() + ' message=' + error.message);
      return false;
    }
  }

  private async activate(): Promise<void> {
    const session = this.session;
    if (session === null) {
      return;
    }
    try {
      await session.activate();
    } catch (e) {
      const error = e as BusinessError;
      Logger.error(ReadAloudBackgroundTask.TAG + ': activate 失败 ' + error.message);
    }
  }

  /** 更新播控中心元数据（章节标题 + 正在念的一句）。 */
  async updateMetadata(title: string, text: string, bookTitle: string): Promise<void> {
    const session = this.session;
    if (session === null) {
      return;
    }
    const metadata: AVSessionManager.AVMetadata = {
      assetId: 'legado-read-aloud',
      title: title,
      artist: bookTitle,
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
