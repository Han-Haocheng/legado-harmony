/**
 * SpeechVoiceRouter —— 上游 domain/model/readaloud/SpeechVoiceRouter.kt（52 行）逐项复刻。
 *
 * 职责：为「具体播放后端能执行」挑一个声线；候选 = 主声线 + fallback，过滤 enabled/available/未排除/
 * 引擎类型受支持，按 id 去重，再交给 isExecutable 判；都不行时造一个 runtime-default 声线兜底。
 *
 * 形态差异：object -> 静态方法类；Kotlin 函数默认参数 -> ArkTS 可选参数；
 * ReadAloudVoice 来自 model/audio/ReadAloudTypes.ets（产品既有权重类型，不重复落）。
 */
import { ReadAloudVoice } from '../../../model/audio/ReadAloudTypes';
import { ReadAloudPlaybackCue } from './ReadAloudPlaybackQueue';

export class SpeechEngineRoute {
  readonly engineType: string;
  readonly engineId: string;
  readonly speakerId: string;

  constructor(engineType: string, engineId: string, speakerId: string = '') {
    this.engineType = engineType;
    this.engineId = engineId;
    this.speakerId = speakerId;
  }
}

export class RoutedSpeechVoice {
  readonly voice: ReadAloudVoice | null;
  readonly usedFallback: boolean;

  constructor(voice: ReadAloudVoice | null, usedFallback: boolean) {
    this.voice = voice;
    this.usedFallback = usedFallback;
  }
}

/** Selects a voice that a concrete playback backend can execute. */
export class SpeechVoiceRouter {
  static route(cue: ReadAloudPlaybackCue, supportedEngineTypes: Set<string>,
    defaultRoute: SpeechEngineRoute,
    isExecutable: (voice: ReadAloudVoice) => boolean = (voice: ReadAloudVoice) => true): RoutedSpeechVoice {
    const candidates: ReadAloudVoice[] = [];
    if (cue.voice !== null) {
      candidates.push(cue.voice);
    }
    for (const voice of cue.fallbackVoices) {
      candidates.push(voice);
    }
    const filtered: ReadAloudVoice[] = [];
    const seen = new Set<string>();
    for (const voice of candidates) {
      if (!voice.enabled || !voice.available || voice.excluded) {
        continue;
      }
      if (!supportedEngineTypes.has(voice.engineType)) {
        continue;
      }
      if (seen.has(voice.id)) {
        continue;
      }
      seen.add(voice.id);
      filtered.push(voice);
    }
    let selected: ReadAloudVoice | null = null;
    for (const voice of filtered) {
      if (isExecutable(voice)) {
        selected = voice;
        break;
      }
    }
    if (selected !== null) {
      const primaryId = cue.voice === null ? null : cue.voice.id;
      return new RoutedSpeechVoice(selected, selected.id !== primaryId);
    }
    // 产品侧 ReadAloudVoice 是无参构造 + 可变字段的 DTO（model/audio/ReadAloudTypes.ets L147），
    // 不是 Kotlin 那种带全参构造的 data class，所以这里逐字段赋值。
    const runtimeDefault = new ReadAloudVoice();
    runtimeDefault.id = 'runtime-default:' + defaultRoute.engineType + ':' + defaultRoute.engineId + ':' + defaultRoute.speakerId;
    runtimeDefault.engineType = defaultRoute.engineType;
    runtimeDefault.engineId = defaultRoute.engineId;
    runtimeDefault.speakerId = defaultRoute.speakerId;
    runtimeDefault.displayName = '';
    runtimeDefault.managedBy = ReadAloudVoice.MANAGED_BY_USER;
    return new RoutedSpeechVoice(runtimeDefault, true);
  }
}
