/**
 * 系统 TTS 文件合成的平台端口（android.speech.tts 的替身契约）。
 *
 * 上游 SystemTtsFileSynthesizer 直接使用 android.speech.tts.TextToSpeech /
 * UtteranceProgressListener / Voice；当前 OpenHarmony SDK 26.0.0 不含系统语音合成 API
 * （与 help/audio/TtsEnginePort.ets 同一事实），因此按平台替身档 4 把「创建引擎 / 设音色 /
 * 设语速音高 / synthesizeToFile / 音色表 / 停止 / 释放」抽成本接口，由注册表注入实现。
 *
 * 产品默认未注册任何实现：capability 不可用，文件合成显式失败并记日志，不伪造成功。
 * 测试通过 SystemTtsFilePlatform.register() 注入内存替身（可证合成流程，不等于真实 TTS 引擎）。
 */
export const SYSTEM_TTS_SUCCESS: number = 0;
export const SYSTEM_TTS_ERROR: number = -1;

/** 对应 android.speech.tts.Voice（本文件合成只用 name 做精确匹配）。 */
export class SystemTtsFileVoice {
  name: string = '';

  constructor(name: string = '') {
    this.name = name;
  }
}

/** 对应 android.speech.tts.UtteranceProgressListener 的四个回调。 */
export interface SystemTtsUtteranceListener {
  // 回调以箭头属性声明：与 TtsSpeakListener / SystemTtsListener 同形，对象字面量才能实现该接口。
  onStart: (utteranceId: string) => void;
  onDone: (completedId: string) => void;
  onError: (failedId: string) => void;
  onErrorWithCode: (failedId: string, errorCode: number) => void;
}

/** 对应 android.speech.tts.TextToSpeech 的方法子集。 */
export interface SystemTtsFileEngine {
  setOnUtteranceProgressListener(listener: SystemTtsUtteranceListener): void;
  voices(): SystemTtsFileVoice[];
  setVoice(voice: SystemTtsFileVoice): number;
  setSpeechRate(speechRate: number): number;
  setPitch(pitch: number): number;
  synthesizeToFile(text: string, output: string, utteranceId: string): number;
  stop(): void;
  shutdown(): void;
}

/** 对应 TextToSpeech.OnInitListener。 */
export type SystemTtsInitListener = (status: number) => void;

/** 引擎工厂：create(engine, listener) 对应 TextToSpeech(appContext, listener[, engine])。 */
export interface SystemTtsFileEngineFactory {
  create(engine: string, listener: SystemTtsInitListener): SystemTtsFileEngine;
}

export class SystemTtsFilePlatform {
  private static factory: SystemTtsFileEngineFactory | null = null;
  private static providerName: string = '';

  static register(factory: SystemTtsFileEngineFactory, providerName: string = ''): void {
    SystemTtsFilePlatform.factory = factory;
    SystemTtsFilePlatform.providerName = providerName;
  }

  static unregister(): void {
    SystemTtsFilePlatform.factory = null;
    SystemTtsFilePlatform.providerName = '';
  }

  static isAvailable(): boolean {
    return SystemTtsFilePlatform.factory !== null;
  }

  static provider(): string {
    return SystemTtsFilePlatform.providerName;
  }

  static create(engine: string, listener: SystemTtsInitListener): SystemTtsFileEngine | null {
    const factory: SystemTtsFileEngineFactory | null = SystemTtsFilePlatform.factory;
    if (factory === null) {
      return null;
    }
    return factory.create(engine, listener);
  }
}
