import {
  TtsEngineDescriptor,
  TtsEngineKind,
  TtsNativeVoice
} from '../../../../model/audio/ReadAloudTypes';
import { SystemTtsEngine } from '../../SystemTtsEngine';
import { ReadAloudVoice } from '../../../../domain/model/readaloud/ReadAloudSpeechModels';


/**
 * 系统 TTS 的引擎 / 音色目录。
 *
 * 上游对照：help/readaloud/playback/SystemTtsVoiceCatalog.kt（98 行）。
 *
 * 平台边界（不是语义缩水，是平台事实）：
 *  - 上游能枚举任意已安装引擎（tts.engines）与任意 Voice（tts.voices），引擎包名可换；
 *    鸿蒙只有系统离线合成引擎一个，音色是 person 数字（13/0 聆小珊女声、21 凌飞哲男声、
 *    8 英语劳拉女声），英文/男声需要先 downloadVoice 才能用。
 *  - 因此引擎列表恒为一项，音色列表由 listVoices() 现场查询（离线模型未下载时不出现）。
 *  - engineId 仍按上游约定拼成 'system:<sourceId>'，sourceId 用固定值 'core-speech-kit'。
 *  - 上游 distinctBy { it.id } 的意图（引擎复用同名 Voice 导致列表 key 撞车）照抄。
 */
export class SystemTtsVoiceCatalog {
  /** 系统离线引擎的 sourceId（上游这里是引擎包名）。 */
  static readonly SOURCE_ID: string = 'core-speech-kit';

  static engineId(sourceId: string = SystemTtsVoiceCatalog.SOURCE_ID): string {
    return 'system:' + sourceId;
  }

  /** 上游 getEngines()：恒一项。 */
  static getEngines(): TtsEngineDescriptor[] {
    const descriptor = new TtsEngineDescriptor();
    descriptor.id = SystemTtsVoiceCatalog.engineId();
    descriptor.kind = TtsEngineKind.System;
    descriptor.sourceId = SystemTtsVoiceCatalog.SOURCE_ID;
    descriptor.displayName = '系统语音合成';
    descriptor.providerName = 'Core Speech Kit';
    descriptor.supportsVoiceDiscovery = true;
    return [descriptor];
  }

  /**
   * 上游 getVoices(enginePackage)：查询引擎原生音色并归一化成 TtsNativeVoice。
   *
   * 需要已创建的引擎实例：调用方负责 create()/shutdown()，这里只查表。
   */
  static async getVoices(engine: SystemTtsEngine): Promise<TtsNativeVoice[]> {
    if (!engine.isCreated()) {
      return [];
    }
    const voices = await engine.listVoices();
    const result: TtsNativeVoice[] = [];
    const seen: Set<string> = new Set<string>();
    for (const voice of voices) {
      const id: string = String(voice.person);
      if (seen.has(id)) {
        continue;
      }
      seen.add(id);
      const native = new TtsNativeVoice();
      native.id = id;
      native.engineId = SystemTtsVoiceCatalog.engineId();
      native.displayName = SystemTtsVoiceCatalog.displayNameOf(voice.person, voice.language);
      native.locale = voice.language;
      native.requiresNetwork = false;
      result.push(native);
    }
    result.sort((a: TtsNativeVoice, b: TtsNativeVoice): number => {
      if (a.locale !== b.locale) {
        return a.locale < b.locale ? -1 : 1;
      }
      return a.displayName < b.displayName ? -1 : (a.displayName > b.displayName ? 1 : 0);
    });
    return result;
  }

  /** person 转展示名（文档里的三个官方音色；未知 person 直接给数字）。 */
  static displayNameOf(person: number, language: string = ''): string {
    if (person === SystemTtsEngine.PERSON_LING_XIAO_SHAN || person === 0) {
      return '聆小珊（女声）';
    }
    if (person === SystemTtsEngine.PERSON_LING_FEI_ZHE) {
      return '凌飞哲（男声）';
    }
    if (person === SystemTtsEngine.PERSON_LAURA_EN) {
      return 'Laura（英文女声）';
    }
    return language.length > 0 ? 'person ' + person + ' (' + language + ')' : 'person ' + person;
  }

  /** 音色下标转系统音色预设（落成 ReadAloudVoice，engineType = system）。 */
  static toVoice(person: number): ReadAloudVoice {
    const voice = new ReadAloudVoice();
    voice.id = SystemTtsVoiceCatalog.engineId() + ':' + person;
    voice.engineType = ReadAloudVoice.ENGINE_SYSTEM;
    voice.engineId = SystemTtsVoiceCatalog.engineId();
    voice.speakerId = String(person);
    voice.displayName = SystemTtsVoiceCatalog.displayNameOf(person);
    voice.managedBy = ReadAloudVoice.MANAGED_BY_CONFIGURED_TTS;
    return voice;
  }
}
