import { fileIo as fs } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { Logger } from '../../../utils/AppLog';
import { FileUtils } from '../../../utils/FileUtils';
import {
  SYSTEM_TTS_ERROR,
  SYSTEM_TTS_SUCCESS,
  SystemTtsFileEngine,
  SystemTtsFilePlatform,
  SystemTtsFileVoice,
  SystemTtsUtteranceListener,
} from './SystemTtsFilePlatform';

/**
 * SystemTtsFileSynthesizer —— 上游 help/readaloud/playback/SystemTtsFileSynthesizer.kt（186 行）转写。
 *
 * 平台替身（档 4）：android.speech.tts.TextToSpeech / Voice / UtteranceProgressListener →
 * SystemTtsFilePlatform（见 SystemTtsFilePlatform.ets；可证/失效范围见 cases 的 README）。
 * 语义照抄：
 *  - 串行锁（Mutex.withLock → 私有 Promise 队列，逐句串行）；
 *  - 同一引擎复用实例，换引擎先 close() 再重建；
 *  - 音色表一个引擎只枚举一次，空表不缓存；
 *  - 初始化 10 秒 / 单句合成 45 秒上限（默认值与上游常量一致），超时按失败处理；
 *  - 失败原因写 Logger（上游 AppLog.put），返回 false 不抛。
 *
 * 与上游的必要差异（平台边界）：
 *  - 上游构造参数 Context 由平台工厂取代（本端构造参数为可选超时注入，缺省 45000/10000）；
 *  - java.io.File → 路径字符串 + @kit.CoreFileKit fileIo；
 *  - kotlin.uuid.Uuid.random() → util.generateRandomUUID(true)；
 *  - 协程取消（invokeOnCancellation → instance.stop()）未建模，close() 仍会 stop/shutdown。
 */
export class SystemTtsFileSynthesizer {
  /** 单次整句合成文件的等待上限：引擎不按约定回调时用它兜底。 */
  static readonly SYNTHESIZE_TIMEOUT_MS: number = 45000;
  /** 引擎初始化的等待上限（OnInitListener 不保证一定回调）。 */
  static readonly ENGINE_INIT_TIMEOUT_MS: number = 10000;

  private readonly synthesizeTimeoutMs: number;
  private readonly engineInitTimeoutMs: number;
  private queue: Promise<void> = Promise.resolve();
  private tts: SystemTtsFileEngine | null = null;
  private activeEngine: string = '';
  /** 引擎音色表：一个引擎只枚举一次；空表不缓存，避免引擎未就绪时锁死在默认音色。 */
  private voiceCatalog: SystemTtsFileVoice[] | null = null;

  constructor(synthesizeTimeoutMs: number = SystemTtsFileSynthesizer.SYNTHESIZE_TIMEOUT_MS,
    engineInitTimeoutMs: number = SystemTtsFileSynthesizer.ENGINE_INIT_TIMEOUT_MS) {
    this.synthesizeTimeoutMs = synthesizeTimeoutMs;
    this.engineInitTimeoutMs = engineInitTimeoutMs;
  }

  synthesize(engine: string, voiceName: string, text: string, output: string, speechRate: number,
    pitch: number = 1): Promise<boolean> {
    const run: Promise<boolean> = this.queue.then((): Promise<boolean> => {
      return this.doSynthesize(engine, voiceName, text, output, speechRate, pitch);
    });
    this.queue = run.then((): void => {}, (_error: Object): void => {});
    return run;
  }

  private async doSynthesize(engine: string, voiceName: string, text: string, output: string,
    speechRate: number, pitch: number): Promise<boolean> {
    const instance: SystemTtsFileEngine | null = await this.ensureEngine(engine);
    if (instance === null) {
      return this.fail(engine, voiceName, '引擎起不来（初始化失败）');
    }
    if (voiceName.trim().length > 0) {
      const voices: SystemTtsFileVoice[] = this.catalog(instance);
      let voice: SystemTtsFileVoice | null = null;
      for (const item of voices) {
        if (item.name === voiceName) {
          voice = item;
          break;
        }
      }
      if (voice === null) {
        return this.fail(engine, voiceName,
          '这个音色不在引擎的音色表里（枚举到 ' + voices.length.toString() + ' 个）');
      }
      if (instance.setVoice(voice) === SYSTEM_TTS_ERROR) {
        return this.fail(engine, voiceName, '引擎拒绝切到这个音色');
      }
    }
    this.mkdirsParent(output);
    if (this.outputExists(output)) {
      this.deleteOutput(output);
    }
    const utteranceId: string = 'legado-file-' + util.generateRandomUUID(true);
    const written: boolean | null = await this.synthesizeWithTimeout(
      instance, engine, voiceName, text, output, speechRate, pitch, utteranceId);
    if (written === null) {
      return this.fail(engine, voiceName,
        '引擎 ' + Math.floor(this.synthesizeTimeoutMs / 1000).toString() + ' 秒没有回调');
    }
    return written;
  }

  /**
   * 合成失败要说得出为什么失败（上游 AppLog.put 两次失败日志都保留）。
   */
  private fail(engine: string, voiceName: string, reason: string): boolean {
    const voice: string = voiceName.trim().length === 0 ? '(默认)' : voiceName;
    Logger.error('系统引擎文件合成失败：' + reason + '\n引擎：' + engine + ' 音色：' + voice);
    return false;
  }

  async close(): Promise<void> {
    const instance: SystemTtsFileEngine | null = this.tts;
    if (instance !== null) {
      instance.stop();
      instance.shutdown();
    }
    this.tts = null;
    this.activeEngine = '';
    this.voiceCatalog = null;
  }

  /** 当前引擎的音色表，只在换引擎后重新枚举。 */
  private catalog(instance: SystemTtsFileEngine): SystemTtsFileVoice[] {
    if (this.voiceCatalog !== null) {
      return this.voiceCatalog;
    }
    let loaded: SystemTtsFileVoice[] | null = null;
    try {
      loaded = instance.voices();
    } catch (_error) {
      loaded = null;
    }
    if (loaded === null || loaded.length === 0) {
      return [];
    }
    this.voiceCatalog = loaded;
    return loaded;
  }

  private async ensureEngine(engine: string): Promise<SystemTtsFileEngine | null> {
    if (this.tts !== null && this.activeEngine === engine) {
      return this.tts;
    }
    await this.close();
    const instance: SystemTtsFileEngine | null = await this.createEngine(engine);
    if (instance === null) {
      this.fail(engine, '',
        '引擎 ' + Math.floor(this.engineInitTimeoutMs / 1000).toString() + ' 秒没有初始化回调');
    }
    return instance;
  }

  private createEngine(engine: string): Promise<SystemTtsFileEngine | null> {
    if (!SystemTtsFilePlatform.isAvailable()) {
      this.fail(engine, '', '系统 TTS 平台未注册（当前构建无 android.speech.tts 等价实现）');
      return Promise.resolve(null);
    }
    return new Promise<SystemTtsFileEngine | null>(
      (resolve: (value: SystemTtsFileEngine | null) => void): void => {
        let settled: boolean = false;
        let creating: SystemTtsFileEngine | null = null;
        let pendingStatus: number | null = null;
        let timer: number = -1;
        const settle = (value: SystemTtsFileEngine | null): void => {
          if (settled) {
            return;
          }
          settled = true;
          if (timer >= 0) {
            clearTimeout(timer);
          }
          resolve(value);
        };
        const onInit = (status: number): void => {
          if (settled) {
            return;
          }
          if (creating === null) {
            pendingStatus = status;
            return;
          }
          if (status === SYSTEM_TTS_SUCCESS) {
            this.tts = creating;
            this.activeEngine = engine;
            this.voiceCatalog = null;
            settle(creating);
          } else {
            creating.shutdown();
            settle(null);
          }
        };
        timer = setTimeout((): void => {
          if (creating !== null) {
            creating.shutdown();
          }
          settle(null);
        }, this.engineInitTimeoutMs);
        creating = SystemTtsFilePlatform.create(engine, onInit);
        if (creating === null) {
          settle(null);
          return;
        }
        if (pendingStatus !== null) {
          const status: number = pendingStatus;
          pendingStatus = null;
          onInit(status);
        }
      });
  }

  private synthesizeWithTimeout(instance: SystemTtsFileEngine, engine: string, voiceName: string,
    text: string, output: string, speechRate: number, pitch: number,
    utteranceId: string): Promise<boolean | null> {
    return new Promise<boolean | null>((resolve: (value: boolean | null) => void): void => {
      let settled: boolean = false;
      const timer: number = setTimeout((): void => {
        if (settled) {
          return;
        }
        settled = true;
        resolve(null);
      }, this.synthesizeTimeoutMs);
      const finish = (value: boolean): void => {
        if (settled) {
          return;
        }
        settled = true;
        clearTimeout(timer);
        resolve(value);
      };
      const listener: SystemTtsUtteranceListener = {
        onStart: (_utteranceId: string): void => {},
        onDone: (completedId: string): void => {
          if (completedId === utteranceId && !settled) {
            const written: boolean = this.outputExists(output) && this.outputLength(output) > 0;
            if (!written) {
              this.fail(engine, voiceName, '引擎说合成完了，但没写出文件');
            }
            finish(written);
          }
        },
        onError: (failedId: string): void => {
          if (failedId === utteranceId && !settled) {
            this.fail(engine, voiceName, '引擎回调 onError（未带错误码）');
            finish(false);
          }
        },
        onErrorWithCode: (failedId: string, errorCode: number): void => {
          if (failedId === utteranceId) {
            this.fail(engine, voiceName, '引擎报错 errorCode=' + errorCode.toString());
            if (!settled) {
              finish(false);
            }
          }
        },
      };
      instance.setOnUtteranceProgressListener(listener);
      if (instance.setSpeechRate(speechRate) === SYSTEM_TTS_ERROR ||
        instance.setPitch(pitch) === SYSTEM_TTS_ERROR) {
        this.fail(engine, voiceName, '引擎拒绝设置语速/音高');
        finish(false);
        return;
      }
      const result: number = instance.synthesizeToFile(text, output, utteranceId);
      if (result === SYSTEM_TTS_ERROR && !settled) {
        this.fail(engine, voiceName, 'synthesizeToFile 直接返回 ERROR');
        finish(false);
      }
    });
  }

  private mkdirsParent(output: string): void {
    const parent: string = FileUtils.parentOf(output);
    if (parent.length === 0 || this.outputExists(parent)) {
      return;
    }
    try {
      fs.mkdirSync(parent, true);
    } catch (_error) {
      // 上游 File.mkdirs() 返回值被忽略：创建失败留给后续写入失败暴露
    }
  }

  private outputExists(path: string): boolean {
    try {
      return fs.accessSync(path);
    } catch (_error) {
      return false;
    }
  }

  private deleteOutput(path: string): void {
    try {
      fs.unlinkSync(path);
    } catch (_error) {
      // 上游 File.delete() 返回值被忽略
    }
  }

  private outputLength(path: string): number {
    try {
      return fs.statSync(path).size;
    } catch (_error) {
      return 0;
    }
  }
}
