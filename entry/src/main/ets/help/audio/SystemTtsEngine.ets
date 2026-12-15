import { Logger } from '../../utils/AppLog';
import {
  TtsCapability,
  TtsEnginePort,
  TtsEngineRegistry,
  TtsNativeEngineInfo,
  TtsSpeakListener,
} from './TtsEnginePort';

/**
 * 系统 TTS 的外壳：切块、请求聚合、回调分发。
 *
 * 上游是直接用 android.speech.tts.TextToSpeech（Android 平台自带）。鸿蒙侧平台 API 不在
 * OpenHarmony SDK 里（见 TtsEnginePort.ets 文件头），所以这里把「平台」抽成 TtsEnginePort，
 * 外壳只保留与平台无关、且必须照抄上游语义的部分：
 *
 *  1. queueMode 0/1 = 上游 QUEUE_ADD / QUEUE_FLUSH（Core Speech Kit 的 extraParams.queueMode 同义）。
 *  2. 单次文本上限：上游 Android 由引擎自己吃长文本；Core Speech Kit 文档限制 10000 字符，
 *     所以外壳按标点/换行切块，块间用「排队」入队，但对外仍然只报一次 onStart / 一次 onComplete，
 *     保证调用方按「一句一回调」的模型工作（切分不丢字、不改字）。
 *  3. 回调映射：平台按 requestId 回调，外壳用 requestId -> 块 的登记表折算回逻辑句。
 */
export interface SystemTtsListener {
  onStart: (utteranceId: string) => void;
  onComplete: (utteranceId: string) => void;
  onStop: (utteranceId: string) => void;
  onError: (utteranceId: string, errorCode: number, errorMessage: string) => void;
}

/** 一次逻辑朗读（可能被切成多个引擎请求）的登记项。 */
class SpeechChunk {
  utteranceId: string = '';
  isFirst: boolean = false;
  isLast: boolean = false;

  constructor(utteranceId: string, isFirst: boolean, isLast: boolean) {
    this.utteranceId = utteranceId;
    this.isFirst = isFirst;
    this.isLast = isLast;
  }
}

export class SystemTtsEngine {
  static readonly DEFAULT_PERSON: number = 13;
  /** 聆小珊女声（推荐音色，0 亦可）。 */
  static readonly PERSON_LING_XIAO_SHAN: number = 13;
  /** 凌飞哲男声，需先下载音色模型。 */
  static readonly PERSON_LING_FEI_ZHE: number = 21;
  /** 英语（美国）劳拉女声，需先下载音色模型。 */
  static readonly PERSON_LAURA_EN: number = 8;
  /** Core Speech Kit 单次合成文本上限（文档约束）。 */
  static readonly MAX_TEXT_LENGTH: number = 10000;
  /** 语音播报通道（文档示例口径，息屏不截断）。 */
  static readonly SOUND_CHANNEL_VOICE_ASSISTANT: number = 3;
  /** 有声读物通道；息屏会进低功耗导致截断，需 AVSession 长时任务配套再启用。 */
  static readonly SOUND_CHANNEL_AUDIOBOOK: number = 12;
  /** 对应 android TextToSpeech.QUEUE_ADD。 */
  static readonly QUEUE_MODE_ADD: number = 0;
  /** 对应 android TextToSpeech.QUEUE_FLUSH。 */
  static readonly QUEUE_MODE_FLUSH: number = 1;

  private platform: TtsEnginePort | null = null;
  private listener: SystemTtsListener | null = null;
  private chunks: Map<string, SpeechChunk> = new Map<string, SpeechChunk>();
  private requestSeq: number = 0;
  private person: number = SystemTtsEngine.DEFAULT_PERSON;
  private speaking: boolean = false;

  /** 能力探测：无平台实现时 available=false，reason 写明原因。 */
  static capability(): TtsCapability {
    return TtsEngineRegistry.capability();
  }

  isCreated(): boolean {
    return this.platform !== null;
  }

  isSpeaking(): boolean {
    return this.speaking;
  }

  getPerson(): number {
    return this.person;
  }

  setListener(listener: SystemTtsListener): void {
    this.listener = listener;
  }

  /**
   * 创建引擎。返回是否成功；没有平台实现时返回 false 并记录 capability.reason
   *（对应上游 TextToSpeech 初始化失败，但原因是「该 SDK 没有这个能力」而不是「引擎坏了」）。
   */
  async create(person: number = SystemTtsEngine.DEFAULT_PERSON): Promise<boolean> {
    this.shutdown();
    this.person = person;
    const capability: TtsCapability = TtsEngineRegistry.capability();
    if (!capability.available) {
      Logger.error('SystemTtsEngine: 系统语音合成不可用 —— ' + capability.reason);
      return false;
    }
    // 只读平台槽位：外壳自己已注册给 createShell()，走 create() 会取回外壳自身（无限递归）。
    const platform: TtsEnginePort | null = TtsEngineRegistry.createPlatform();
    if (platform === null) {
      Logger.error('SystemTtsEngine: 平台工厂返回空实例');
      return false;
    }
    platform.setListener(this.buildPlatformListener());
    const ok: boolean = await platform.create(person);
    if (!ok) {
      Logger.error('SystemTtsEngine: 平台引擎创建失败 person=' + person);
      return false;
    }
    this.platform = platform;
    Logger.info('SystemTtsEngine: 引擎就绪 person=' + person +
      ' provider=' + capability.providerName);
    return true;
  }

  /** 平台回调 -> 逻辑句回调的折算。 */
  private buildPlatformListener(): TtsSpeakListener {
    const platformListener: TtsSpeakListener = {
      onStart: (requestId: string): void => {
        this.speaking = true;
        this.dispatchStart(requestId);
      },
      onComplete: (requestId: string): void => {
        this.dispatchComplete(requestId);
      },
      onStop: (requestId: string): void => {
        this.speaking = false;
        this.dispatchStop(requestId);
      },
      onError: (requestId: string, errorCode: number, errorMessage: string): void => {
        this.dispatchError(requestId, errorCode, errorMessage);
      }
    };
    return platformListener;
  }

  private dispatchStart(requestId: string): void {
    const chunk = this.chunks.get(requestId);
    const listener = this.listener;
    if (chunk === undefined || listener === null) {
      return;
    }
    if (chunk.isFirst) {
      listener.onStart(chunk.utteranceId);
    }
  }

  private dispatchComplete(requestId: string): void {
    const chunk = this.chunks.get(requestId);
    this.chunks.delete(requestId);
    const listener = this.listener;
    if (chunk === undefined || listener === null) {
      return;
    }
    if (chunk.isLast) {
      this.speaking = false;
      listener.onComplete(chunk.utteranceId);
    }
  }

  private dispatchStop(requestId: string): void {
    const chunk = this.chunks.get(requestId);
    this.chunks.delete(requestId);
    const listener = this.listener;
    if (chunk !== undefined && listener !== null) {
      listener.onStop(chunk.utteranceId);
    }
  }

  private dispatchError(requestId: string, errorCode: number, errorMessage: string): void {
    const chunk = this.chunks.get(requestId);
    this.chunks.delete(requestId);
    const listener = this.listener;
    if (chunk === undefined || listener === null) {
      return;
    }
    this.speaking = false;
    listener.onError(chunk.utteranceId, errorCode, errorMessage);
  }

  /**
   * 朗读一句（上游 speak(text, queueMode, null, utteranceId)）。
   * 超过平台上限时按标点/换行切块，块间用「排队」入队；回调按整句聚合。
   */
  speak(utteranceId: string, text: string, queueMode: number, speed: number, pitch: number,
    volume: number): boolean {
    const platform = this.platform;
    if (platform === null) {
      Logger.error('SystemTtsEngine.speak: 引擎未创建');
      return false;
    }
    if (text.length === 0) {
      return false;
    }
    const parts: string[] = SystemTtsEngine.splitText(text);
    if (parts.length === 0) {
      return false;
    }
    for (let i = 0; i < parts.length; i++) {
      const requestId: string = 'legado_' + (++this.requestSeq) + '_' + i;
      this.chunks.set(requestId, new SpeechChunk(utteranceId, i === 0, i === parts.length - 1));
      const chunkQueueMode: number = i === 0 ? queueMode : SystemTtsEngine.QUEUE_MODE_ADD;
      const ok: boolean = platform.speak(requestId, parts[i], chunkQueueMode, speed, pitch, volume);
      if (!ok) {
        Logger.error('SystemTtsEngine.speak 被平台拒绝: requestId=' + requestId);
        this.chunks.delete(requestId);
        return false;
      }
    }
    return true;
  }

  /** 停止合成与播报（对应 android stop()）。 */
  stop(): void {
    this.chunks.clear();
    this.speaking = false;
    const platform = this.platform;
    if (platform === null) {
      return;
    }
    platform.stop();
  }

  /** 释放引擎（对应 android shutdown()）。 */
  shutdown(): void {
    const platform = this.platform;
    this.platform = null;
    this.chunks.clear();
    this.speaking = false;
    if (platform === null) {
      return;
    }
    platform.shutdown();
  }

  /** 查询音色表（对应 android tts.voices / listVoices）。无平台实现时返回空表。 */
  async listVoices(): Promise<TtsNativeEngineInfo[]> {
    const platform = this.platform;
    if (platform === null) {
      return [];
    }
    return await platform.listVoices();
  }

  /**
   * 按平台上限切块：优先在换行/句末标点处断开，单块不超过 MAX_TEXT_LENGTH。
   *
   * 切分不丢字、不改字，拼回去与原文逐字相同（纯函数，可单测）。
   */
  static splitText(text: string): string[] {
    const limit: number = SystemTtsEngine.MAX_TEXT_LENGTH;
    if (text.length <= limit) {
      return [text];
    }
    const parts: string[] = [];
    let start: number = 0;
    while (start < text.length) {
      if (text.length - start <= limit) {
        parts.push(text.substring(start));
        break;
      }
      const end: number = start + limit;
      const window: string = text.substring(start, end);
      let cut: number = -1;
      for (let i = window.length - 1; i >= 0; i--) {
        const ch: string = window.charAt(i);
        if (ch === '\n' || ch === '\u3002' || ch === '\uFF01' || ch === '\uFF1F' ||
          ch === '\uFF1B' || ch === '\uFF0C' || ch === '.') {
          cut = start + i + 1;
          break;
        }
      }
      if (cut <= start) {
        cut = end;
      }
      parts.push(text.substring(start, cut));
      start = cut;
    }
    return parts;
  }
}