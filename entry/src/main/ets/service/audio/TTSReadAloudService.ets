import { Logger } from '../../utils/AppLog';
import { SystemTtsEngine, SystemTtsListener } from '../../help/audio/SystemTtsEngine';
import { TtsEngineRegistry } from '../../help/audio/TtsEnginePort';
import { ReadAloudSettingsAccess } from '../../help/audio/ReadAloudSettingsAccess';
import { BaseReadAloudService, ReadAloudChapterLoader } from './BaseReadAloudService';

/**
 * 本地（系统引擎）朗读服务。
 *
 * 上游对照：service/TTSReadAloudService.kt（1042 行）里「没有语音队列（hasSpeechPlaybackQueue
 * 为 false）时走的那条老路径」—— 即 enqueueChapter() 一次入队整章 + 回调推进 + 段落间隔。
 * 该路径是上游仍在维护的正式分支（多角色/预取窗口那条新路径见未移植清单），不是废弃代码。
 *
 * 已搬：
 *   onCreate/initTts 的引擎初始化与失败提示；play() 的入口判断（未就绪先初始化、列表空先准备）；
 *   enqueueChapter 的 FLUSH/ADD 排队与「空段落跳过」；onComplete 推进；
 *   pauseReadAloud 的 playStop、resumeReadAloud 的重新起播；upSpeechRate；段落间隔。
 *
 * 未搬（见 INVENTORY.md §5）：speechWindow 预取窗口、completedAhead/respeak 补念、
 *   onRangeStart 偏移还原、音色路由与变声器、媒体会话/AudioFocus、读不到引擎进度时的
 *   「读到一半收尾」判定。这些都需要 Android 引擎回调细节，鸿蒙侧只有段落粒度回调，
 *   强行实现会变成「看起来像、行为不对」，所以标记为后续切片而不是塞假实现。
 */
export class TTSReadAloudService extends BaseReadAloudService {
  private static readonly TAG: string = 'TTSReadAloudService';

  private engine: SystemTtsEngine | null = null;
  private ttsInitFinish: boolean = false;
  /** 播放会话号：每次真正发声/停止/暂停/换章递增，用于拒收旧会话的回调。 */
  private speakSession: number = 0;
  /** 最近一次已推进的 utteranceId：同一句的重复回调只推进一次。 */
  private advancedUtteranceId: string = '';
  private speechRateSetting: number = 5;
  private pauseTimer: number = -1;

  constructor(loader: ReadAloudChapterLoader | null = null) {
    super();
    if (loader !== null) {
      this.setChapterLoader(loader);
    }
    this.speechRateSetting =
      ReadAloudSettingsAccess.shared().currentSettings.ttsSpeechRate;
    ReadAloudSettingsAccess.shared().subscribe((settings) => {
      this.speechRateSetting = settings.ttsSpeechRate;
    });
  }

  /** 上游 onCreate()：初始化 TTS 引擎（异步）。 */
  async init(): Promise<void> {
    await this.initTts();
  }

  private async initTts(): Promise<void> {
    this.ttsInitFinish = false;
    const engine: SystemTtsEngine | null = TtsEngineRegistry.createShell();
    if (engine === null) {
      // 系统外壳未注册（启动装配缺失）：显式报原因，不静默回落
      Logger.error(TTSReadAloudService.TAG + ': 系统语音外壳未注册 —— ' +
        TtsEngineRegistry.unavailableReasonText());
      this.engine = null;
      return;
    }
    this.engine = engine;
    engine.setListener(this.buildListener());
    const ok: boolean = await engine.create();
    if (!ok) {
      Logger.error(TTSReadAloudService.TAG + ': 系统 TTS 初始化失败');
      this.engine = null;
      return;
    }
    this.ttsInitFinish = true;
    this.upSpeechRate(false);
    // 上游 onTtsInitialized：初始化成功后直接 play()。起播被引擎初始化延迟时（play() 先返回），
    // 靠这一句补上；已有正文或已选书才补，避免空跑 preparePlayback。
    if (this.getContentList().length > 0 || this.bookUrl.length > 0) {
      this.play();
    }
  }

  /** 上游 clearTTS()：会话号自增 + 停引擎 + 清状态。 */
  clearTts(): void {
    this.speakSession++;
    this.advancedUtteranceId = '';
    const engine = this.engine;
    if (engine !== null) {
      engine.stop();
      engine.shutdown();
    }
    this.engine = null;
    this.ttsInitFinish = false;
  }

  /** 上游 play()：入口判断与起播。 */
  play(): void {
    const engine = this.engine;
    if (engine === null || !this.ttsInitFinish) {
      // 上游：没就绪就先初始化，初始化完成回调里再 play()。
      this.initTts();
      return;
    }
    if (this.getContentList().length === 0) {
      Logger.info(TTSReadAloudService.TAG + ': 朗读列表为空，重新准备');
      this.preparePlayback();
      return;
    }
    super.play();
    const session: number = ++this.speakSession;
    engine.stop();
    // 上游：ttsParagraphInterval > 0 时走「单段播放」路径（一段念完再延迟起下一段），
    // 否则一次入队整章由引擎自己排队。
    const interval: number =
      ReadAloudSettingsAccess.shared().currentSettings.ttsParagraphInterval;
    this.enqueueChapter(engine, session, interval > 0);
  }

  /** 上游 preparePlayback()：朗读列表为空时按当前位置重跑本章准备。 */
  private preparePlayback(): void {
    this.newReadAloud(!BaseReadAloudService.pause, Math.max(this.getChapterIndex(), 0),
      BaseReadAloudService.currentProgress);
  }

  /**
   * 上游 enqueueChapter(tts, session)：一次入队整章；每段一条请求，第一条 FLUSH、其余 ADD。
   *
   * 用 Promise/回调串起来而不是 for 循环硬塞：鸿蒙引擎单次文本上限 10000 字符，
   * 且暂停/换章必须能在任意段之间打断（session 号变化即放弃）。
   */
  private enqueueChapter(engine: SystemTtsEngine, session: number, singleCue: boolean): void {
    const contentList: string[] = this.getContentList();
    if (session !== this.speakSession || BaseReadAloudService.pause) {
      return;
    }
    let index: number = this.getNowSpeak();
    let isAddedText: boolean = false;
    while (index < contentList.length) {
      if (session !== this.speakSession || BaseReadAloudService.pause) {
        return;
      }
      const storedStart: number = index === this.getNowSpeak() ? this.getParagraphStartPos() : 0;
      const storedTail: string = contentList[index].substring(storedStart);
      if (storedTail.trim().length === 0) {
        // 上游：段落全是标点/标记时引擎不出声，直接按「念完」推进，不进引擎。
        index++;
        continue;
      }
      const utteranceId: string = this.utteranceId(session, index);
      const queueMode: number = isAddedText ? SystemTtsEngine.QUEUE_MODE_ADD
        : SystemTtsEngine.QUEUE_MODE_FLUSH;
      const ok: boolean = engine.speak(utteranceId, storedTail, queueMode,
        this.speechRate(), this.pitch(), 1);
      if (!ok) {
        Logger.error(TTSReadAloudService.TAG + ': tts朗读出错 ' + storedTail);
      }
      isAddedText = true;
      index++;
      if (singleCue) {
        // 段落间隔模式：这一句已经在引擎里，剩下的等它念完由回调推进。
        break;
      }
    }
    if (!isAddedText) {
      // 上游：整章都没有可念内容 -> 停在章末，按章末流程处理。
      this.completeCurrentChapter();
    }
  }

  /** 朗读监听：引擎回调 -> 推进。 */
  private buildListener(): SystemTtsListener {
    const serviceListener: SystemTtsListener = {
      onStart: (utteranceId: string): void => {
        this.cancelPauseTimer();
      },
      onComplete: (utteranceId: string): void => {
        this.onUtteranceDone(utteranceId);
      },
      onStop: (utteranceId: string): void => {
        // 停止是主动行为（暂停/换章/停止），不推进。
      },
      onError: (utteranceId: string, errorCode: number, errorMessage: string): void => {
        Logger.error(TTSReadAloudService.TAG + ': 引擎错误 code=' + errorCode +
          ' message=' + errorMessage);
        // 上游 TTSUtteranceListener.onError 是空实现；鸿蒙侧 onError 是唯一失败出口，
        // 照抄空实现会让朗读永久停在当前段，所以按「本段念完」推进，并只记日志。
        this.onUtteranceDone(utteranceId);
      }
    };
    return serviceListener;
  }

  private onUtteranceDone(utteranceId: string): void {
    const parts: string[] = utteranceId.split('_');
    if (parts.length < 3) {
      return;
    }
    const session: number = Number.parseInt(parts[1]);
    const index: number = Number.parseInt(parts[2]);
    if (session !== this.speakSession) {
      return;
    }
    if (this.advancedUtteranceId === utteranceId) {
      // 同一句的重复回调只推进一次（上游 advancedUtteranceId 的用途）。
      return;
    }
    this.advancedUtteranceId = utteranceId;
    if (index < this.getNowSpeak()) {
      return;
    }
    // 一次入队整章时引擎自己按顺序播，回调只负责推进游标与进度，不再重新 speak。
    this.advanceTo(index);
  }

  /** 把游标推进到 index 之后一段；本章读完则走章末流程。 */
  private advanceTo(index: number): void {
    if (index + 1 < this.getContentList().length) {
      this.setNowSpeak(index + 1);
      this.setParagraphStartPos(0);
      this.upTtsProgress(this.progressAtNowSpeak());
      if (BaseReadAloudService.pause) {
        return;
      }
      const interval: number =
        ReadAloudSettingsAccess.shared().currentSettings.ttsParagraphInterval;
      if (interval > 0) {
        // 单段入队模式下引擎队列里没有下一段，等 interval 再起；整章入队模式不用等。
        this.schedulePlayAfter(interval);
      }
      return;
    }
    this.setNowSpeak(index);
    this.setParagraphStartPos(this.getContentList()[index].length);
    this.upTtsProgress(this.progressAtNowSpeak());
    this.completeCurrentChapter();
  }

  /** 上游 IntentAction.nextParagraph 的落地：手动下一段（不是引擎回调推进）。 */
  nextParagraph(): void {
    if (this.getContentList().length === 0) {
      return;
    }
    if (this.getNowSpeak() + 1 >= this.getContentList().length) {
      this.completeCurrentChapter();
      return;
    }
    this.playStop();
    this.setNowSpeak(this.getNowSpeak() + 1);
    this.setParagraphStartPos(0);
    this.upTtsProgress(this.progressAtNowSpeak());
    this.play();
  }

  /** 段落间隔模式的重起定时器（单段播放时用）。 */
  private schedulePlayAfter(intervalMs: number): void {
    this.cancelPauseTimer();
    this.pauseTimer = setTimeout(() => {
      this.pauseTimer = -1;
      if (BaseReadAloudService.pause) {
        return;
      }
      this.play();
    }, intervalMs);
  }

  /** 取消重起定时（暂停/停止/换句时调用，避免旧定时把新会话顶掉）。 */
  private cancelPauseTimer(): void {
    if (this.pauseTimer >= 0) {
      clearTimeout(this.pauseTimer);
      this.pauseTimer = -1;
    }
  }

  /** 上游 playStop()：会话号自增、停引擎、清推进标记。 */
  playStop(): void {
    this.speakSession++;
    this.advancedUtteranceId = '';
    this.cancelPauseTimer();
    const engine = this.engine;
    if (engine !== null) {
      engine.stop();
    }
  }

  /** 上游 upSpeechRate(reset)：语速设置变了就按当前段重起。 */
  upSpeechRate(reset: boolean): void {
    this.speechRateSetting =
      ReadAloudSettingsAccess.shared().currentSettings.ttsSpeechRate;
    if (reset && !BaseReadAloudService.pause) {
      this.play();
    }
  }

  /** 上游 pauseReadAloud(abandonFocus)：先切暂停态，再停引擎。 */
  pauseReadAloud(abandonFocus: boolean = true): void {
    super.pauseReadAloud(abandonFocus);
    this.playStop();
  }

  /** 上游 resumeReadAloud()：先恢复状态，再重新起播（从当前段/半句继续）。 */
  resumeReadAloud(): void {
    super.resumeReadAloud();
    this.play();
  }

  /**
   * 语速换算：上游 (ttsSpeechRate + 5) / 10（0..80 -> 0.5..8.5），ttsFollowSys 时固定 1。
   * 鸿蒙系统引擎只接受 [0.5, 2]，超出范围会被引擎拒绝或播报异常，因此按平台上限收敛。
   */
  private speechRate(): number {
    const settings = ReadAloudSettingsAccess.shared().currentSettings;
    if (settings.ttsFollowSys) {
      return 1;
    }
    const rate: number = (this.speechRateSetting + 5) / 10;
    return Math.min(Math.max(rate, 0.5), 2);
  }

  private pitch(): number {
    return 1;
  }

  private utteranceId(session: number, index: number): string {
    return 'legado_' + session + '_' + index;
  }
}