/**
 * SpeechVoiceRouter —— 上游 domain/model/readaloud/SpeechVoiceRouter.kt（52 行）逐项复刻。
 *
 * 选出一个具体播放后端可执行的音色：候选 = cue.voice + cue.fallbackVoices，
 * 过滤（enabled/available/未排除/引擎类型在支持集内）、按 id 去重，取第一个可执行的；
 * 全部不可执行时回退「运行时默认音色」（usedFallback = true）。
 *
 * 形态差异：Kotlin object + 函数 -> 导出函数；isExecutable 默认参数 -> 必填参数
 *（ArkTS 无默认 lambda 参数，调用方传 () => true）。
 * 类型来源：ReadAloudVoice / ReadAloudPlaybackCue 在 model/audio/ReadAloudTypes.ets
 *（上游 ReadAloudSpeechModels.kt / ReadAloudPlaybackQueue.kt 的产品落地）。
 */
import { ReadAloudVoice } from '../../../model/audio/ReadAloudTypes';
import { ReadAloudPlaybackCue } from './ReadAloudPlaybackQueue';

/** 一条路由：引擎类型 + 引擎 id + 可空的说话人 id（上游 SpeechEngineRoute）。 */
export class SpeechEngineRoute {
  engineType: string = '';
  engineId: string = '';
  speakerId: string = '';

  constructor(engineType: string, engineId: string, speakerId: string = '') {
    this.engineType = engineType;
    this.engineId = engineId;
    this.speakerId = speakerId;
  }
}

/** 路由结果：选中的音色 + 是否走了回退（上游 RoutedSpeechVoice）。 */
export class RoutedSpeechVoice {
  voice: ReadAloudVoice | null = null;
  usedFallback: boolean = false;

  constructor(voice: ReadAloudVoice | null, usedFallback: boolean) {
    this.voice = voice;
    this.usedFallback = usedFallback;
  }
}

/** 上游 object SpeechVoiceRouter：route() 函数本体逐行对齐。 */
export function speechVoiceRoute(cue: ReadAloudPlaybackCue, supportedEngineTypes: Set<string>,
  defaultRoute: SpeechEngineRoute, isExecutable: (voice: ReadAloudVoice) => boolean): RoutedSpeechVoice {
  const candidates: ReadAloudVoice[] = [];
  if (cue.voice !== null) {
    candidates.push(cue.voice);
  }
  for (const fallback of cue.fallbackVoices) {
    candidates.push(fallback);
  }
  const filtered = candidates.filter((voice: ReadAloudVoice) => voice.enabled && voice.available
    && !voice.excluded && supportedEngineTypes.has(voice.engineType));
  const deduped: ReadAloudVoice[] = [];
  const seen = new Set<string>();
  for (const voice of filtered) {
    if (!seen.has(voice.id)) {
      seen.add(voice.id);
      deduped.push(voice);
    }
  }

  let selected: ReadAloudVoice | null = null;
  for (const voice of deduped) {
    if (isExecutable(voice)) {
      selected = voice;
      break;
    }
  }
  if (selected !== null) {
    return new RoutedSpeechVoice(selected, selected.id !== (cue.voice === null ? '' : cue.voice.id));
  }
  const runtimeDefault = new ReadAloudVoice();
  runtimeDefault.id = 'runtime-default:' + defaultRoute.engineType + ':' + defaultRoute.engineId
    + ':' + defaultRoute.speakerId;
  runtimeDefault.engineType = defaultRoute.engineType;
  runtimeDefault.engineId = defaultRoute.engineId;
  runtimeDefault.speakerId = defaultRoute.speakerId;
  runtimeDefault.displayName = '';
  runtimeDefault.managedBy = ReadAloudVoice.MANAGED_BY_USER;
  return new RoutedSpeechVoice(runtimeDefault, true);
}
