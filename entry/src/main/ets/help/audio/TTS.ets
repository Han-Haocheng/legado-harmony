import { Logger } from '../../utils/AppLog';
import { SystemTtsEngine, SystemTtsListener } from './SystemTtsEngine';
import { TtsEngineRegistry } from './TtsEnginePort';

/**
 * 系统 TTS 的通用入口（试听、设置页试音、非朗读服务的临时朗读都走这里）。
 *
 * 上游对照：help/TTS.kt（144 行，逐方法搬运）。逐条对齐如下：
 *   - speak(text)      清掉释放任务、记下文本；初始化中就直接返回（上游 onInit 标志）；
 *                      引擎还没建就建，建好再走 addTextToSpeakList()。
 *   - addTextToSpeakList()  先 QUEUE_FLUSH 清空引擎里的旧内容，再按 splitNotBlank('\n')
 *                      逐行 QUEUE_ADD；任何一行失败就写 AppLog（上游 AppLog.put('tts朗读出错')）。
 *   - 初始化失败        上游 toastOnUi(R.string.tts_init_failed)；鸿蒙侧靠 setErrorReporter
 *                      交给 UI 层弹提示（模型层不该直接拿 UI context）。
 *   - onStart           取消 60 秒释放任务 + 通知 SpeakStateListener.onStart()。
 *   - onDone            60 秒后自动 clearTts()（上游 postDelayed(clearTtsRunnable, 60000L)）
 *                      + 通知 SpeakStateListener.onDone()。
 *   - 引擎与文本都在内存里，没有落库；stop() 只停当前朗读，clearTts() 才释放引擎。
 */
export interface SpeakStateListener {
  onStart(): void;
  onDone(): void;
}

export class TTS {
  private static readonly TAG: string = 'legado_tts';
  /** 上游：一分钟没有朗读释放资源。 */
  private static readonly RELEASE_DELAY_MS: number = 60000;
  private static errorReporter: ((message: string) => void) | null = null;

  /** UI 层注入提示出口；上游这里直接 toastOnUi。 */
  static setErrorReporter(reporter: (message: string) => void): void {
    TTS.errorReporter = reporter;
  }

  private engine: SystemTtsEngine | null = null;
  private speakStateListener: SpeakStateListener | null = null;
  private text: string | null = null;
  private onInit: boolean = false;
  private releaseTimer: number = -1;
  private speaking: boolean = false;
  private requestSeq: number = 0;

  get isSpeaking(): boolean {
    return this.speaking;
  }

  setSpeakStateListener(listener: SpeakStateListener): void {
    this.speakStateListener = listener;
  }

  removeSpeakStateListener(): void {
    this.speakStateListener = null;
  }

  /** 上游 speak(text)：同步入口，真正的合成在引擎就绪后开始。 */
  speak(text: string): void {
    this.cancelRelease();
    this.text = text;
    if (this.onInit) {
      return;
    }
    if (this.engine === null) {
      this.onInit = true;
      this.initEngine();
    } else {
      this.addTextToSpeakList();
    }
  }

  /** 上游：TextToSpeech(appCtx, initListener) + onInit(status)。 */
  private initEngine(): void {
    const engine: SystemTtsEngine | null = TtsEngineRegistry.createShell();
    if (engine === null) {
      // 系统外壳未注册（启动装配缺失）：显式报原因，不静默回落
      Logger.error(TTS.TAG + ': 系统语音外壳未注册 —— ' + TtsEngineRegistry.unavailableReasonText());
      this.engine = null;
      TTS.reportError('语音引擎未注册：' + TtsEngineRegistry.unavailableReasonText());
      return;
    }
    this.engine = engine;
    engine.setListener(this.buildEngineListener());
    engine.create().then((ok: boolean) => {
      this.onInit = false;
      if (!ok) {
        Logger.error(TTS.TAG + ': 初始化失败');
        this.engine = null;
        TTS.reportError('语音引擎初始化失败');
        return;
      }
      this.addTextToSpeakList();
    }).catch((e: Error) => {
      this.onInit = false;
      Logger.error(TTS.TAG + ': 初始化异常 ' + e.message);
      this.engine = null;
      TTS.reportError('语音引擎初始化失败');
    });
  }

  private buildEngineListener(): SystemTtsListener {
    const engineListener: SystemTtsListener = {
      onStart: (utteranceId: string): void => {
        // 开始朗读取消释放资源任务
        this.cancelRelease();
        this.speaking = true;
        const listener = this.speakStateListener;
        if (listener !== null) {
          listener.onStart();
        }
      },
      onComplete: (utteranceId: string): void => {
        // 一分钟没有朗读释放资源
        this.scheduleRelease();
        const listener = this.speakStateListener;
        if (listener !== null) {
          listener.onDone();
        }
      },
      onStop: (utteranceId: string): void => {
        this.speaking = false;
      },
      onError: (utteranceId: string, errorCode: number, errorMessage: string): void => {
        // 上游 TTSUtteranceListener.onError 是空实现（@Deprecated）；鸿蒙侧 onError 是唯一的
        // 失败出口，照抄空实现会让队列永久卡住，所以这里记日志并继续念下一行。
        Logger.error(TTS.TAG + ': 朗读出错 code=' + errorCode + ' message=' + errorMessage);
        this.speaking = false;
        this.scheduleRelease();
      }
    };
    return engineListener;
  }

  /** 上游 splitNotBlank('\n')：按行切、逐行 trim、丢掉空白行。 */
  static splitNotBlankLines(text: string): string[] {
    const raw: string[] = text.split('\n');
    const result: string[] = [];
    for (const line of raw) {
      const trimmed: string = line.trim();
      if (trimmed.length > 0) {
        result.push(trimmed);
      }
    }
    return result;
  }

  private addTextToSpeakList(): void {
    const engine = this.engine;
    if (engine === null) {
      return;
    }
    const source = this.text;
    if (source === null) {
      return;
    }
    const lines: string[] = TTS.splitNotBlankLines(source);
    const session: number = ++this.requestSeq;
    // 上游顺序：先 speak('', QUEUE_FLUSH) 冲掉旧内容，再逐行 QUEUE_ADD。
    // 鸿蒙侧用第一条真实文本带 FLUSH、其余 ADD 表达同一语义（不额外发空串）。
    let sent: number = 0;
    for (let i = 0; i < lines.length; i++) {
      const queueMode: number = sent === 0 ? SystemTtsEngine.QUEUE_MODE_FLUSH
        : SystemTtsEngine.QUEUE_MODE_ADD;
      const ok: boolean = engine.speak('tts_' + session + '_' + i, lines[i], queueMode, 1, 1, 1);
      if (!ok) {
        Logger.error(TTS.TAG + ': tts朗读出错 ' + source);
        continue;
      }
      sent++;
    }
    if (sent === 0) {
      Logger.error(TTS.TAG + ': tts没有可朗读的内容');
    }
  }

  /** 上游 stop()：只停当前朗读，不释放引擎。 */
  stop(): void {
    const engine = this.engine;
    if (engine !== null) {
      engine.stop();
    }
    this.speaking = false;
  }

  /** 上游 clearTts()：stop + shutdown，然后置空实例。 */
  clearTts(): void {
    const engine = this.engine;
    if (engine !== null) {
      engine.stop();
      engine.shutdown();
    }
    this.engine = null;
    this.speaking = false;
    this.cancelRelease();
  }

  private scheduleRelease(): void {
    this.cancelRelease();
    this.releaseTimer = setTimeout(() => {
      this.releaseTimer = -1;
      this.clearTts();
    }, TTS.RELEASE_DELAY_MS);
  }

  private cancelRelease(): void {
    if (this.releaseTimer >= 0) {
      clearTimeout(this.releaseTimer);
      this.releaseTimer = -1;
    }
  }

  private static reportError(message: string): void {
    const reporter = TTS.errorReporter;
    if (reporter !== null) {
      reporter(message);
    }
  }
}