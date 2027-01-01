/**
 * 朗读引擎清单（系统源 + HTTP 源两源）与「引擎选择 → ttsEngine 偏好」的序列化。
 *
 * 上游对照（UPSTREAM.lock pin 2e2c63c3，legado-with-MD3）：
 *   - 清单来源：ui/book/read/ReadAloudDelegate.kt:142-178 syncConfiguredTtsVoices
 *     （system 缺省项（engineId = ""）+ Android 系统引擎 TextToSpeech.EngineInfo + httpTtsRepository 全量）；
 *     同一份清单在 ui/book/readaloud/player/ReadAloudPlayerCoordinator.kt:87-110 也播种一次。
 *   - 选择落盘：ui/book/readaloud/player/ReadAloudPlayerCoordinator.kt:382-398 selectVoice 的 engineValue
 *     （HTTP -> engineId 原样；SYSTEM 且 engineId 空 -> null；SYSTEM 非空 -> SelectItem JSON（lib/dialogs/SelectItem.kt:4-7
 *     字段是 title / value）；CLOUD -> ReadAloudEngineSelection JSON），
 *     写入点 :424 readAloudSettingsGateway.update { it.copy(ttsEngine = engineValue) }。
 *   - 回读：model/ReadAloud.kt:67-102 getReadAloudClass（JSON 且 engineType = cloud_tts -> 云端；
 *     空 -> 系统；纯数字 -> http 源 id；其余 -> SelectItem.value 当系统引擎 id）。
 *
 * 平台替身（C 类，登记见 docs/known-deviations.md「朗读引擎清单」条）：
 *   本端构建 SDK（OpenHarmony 26.0.0）没有系统语音合成 API（见 help/audio/TtsEnginePort.ets 文件头），
 *   所以「系统源」不是 Android 的 TextToSpeech.getEngines() 枚举，而是
 *   help/audio/TtsEnginePort.ets 的 TtsEngineRegistry.capability() 单条能力项：未注册平台实现时
 *   available = false、engineId 为空串、reason 是完整不可用原因；系统项照旧列在清单首行（不隐藏），
 *   由设置页把 reason 直接展示给用户。
 *
 * 本文件只做「清单装配」与「偏好序列化」两件纯函数事：不起播（起播在 model/audio/ReadAloud.ets
 * play/resolveEngine）、不写库（写库在设置页 ui/book/readaloud/config/ReadAloudConfigContent.ets
 * 走 SettingsGateways.readAloud.update，等价上游 ReadAloudPlayerCoordinator.kt:424）。
 */
import { HttpTtsEngineGateway } from '../../domain/gateway/HttpTtsEngineGateway';
import { TtsEngineDescriptor, TtsEngineKind } from '../../domain/model/readaloud/TtsCatalogModels';
import { TtsCapability, TtsEngineRegistry } from './TtsEnginePort';

/**
 * 清单里的一项引擎。
 *
 * 上游同形对象是 VoiceCatalogEntry（ui/book/read/ReadAloudDelegate.kt:149-172 的构造参数）：
 * engineType（'system' / 'http'，与 domain/model/readaloud/ReadAloudSpeechModels.ets 的
 * ReadAloudVoice.ENGINE_SYSTEM / ENGINE_HTTP 同字面量）/ engineId / displayName。
 * 本端用 domain 模型里的 TtsEngineKind（上游 domain/model/readaloud/TtsCatalogModels.kt）承载
 * engineType，多出的 available / reason / providerName 三项只为把「不可用」显式化（上游没有这一列）。
 */
export class ReadAloudEngineEntry {
  /** 稳定身份：'system' 或上游 TtsEngineDescriptor.id 口径的 'http:<sourceId>'。 */
  id: string = '';
  kind: TtsEngineKind = TtsEngineKind.System;
  /** 落 ttsEngine 偏好时用的引擎 id（http = 源 id 十进制串；system = 平台引擎名，未注册时为空串）。 */
  engineId: string = '';
  displayName: string = '';
  providerName: string = '';
  available: boolean = true;
  /** available = false 时的原因（可直接展示，不许用空实现冒充可用）。 */
  reason: string = '';
}

/** 系统源缺省项的展示名（上游 ReadAloudDelegate.kt:143 systemTtsLabel 默认取 R.string.system_tts）。 */
const SYSTEM_ENGINE_LABEL: string = '系统语音合成';

export class ReadAloudEngineCatalog {
  /**
   * 装配清单：系统源在前，HTTP 源按仓储顺序在后（上游 ReadAloudDelegate.kt:147-173 的 buildList 顺序）。
   *
   * httpEngines 为 null（组合根还没装配 / 数据层不可用）时只返回系统项——不抛错、也不伪造 http 项。
   */
  static async load(httpEngines: HttpTtsEngineGateway | null): Promise<ReadAloudEngineEntry[]> {
    const entries: ReadAloudEngineEntry[] = [];
    entries.push(ReadAloudEngineCatalog.systemEntry());
    if (httpEngines === null) {
      return entries;
    }
    const descriptors: TtsEngineDescriptor[] = await httpEngines.observeAll();
    for (const descriptor of descriptors) {
      const entry = new ReadAloudEngineEntry();
      entry.id = descriptor.id;
      entry.kind = descriptor.kind;
      entry.engineId = descriptor.sourceId;
      entry.displayName = descriptor.displayName.length > 0 ? descriptor.displayName : descriptor.id;
      entry.providerName = descriptor.providerName;
      entries.push(entry);
    }
    return entries;
  }

  /** 系统源单条项（上游缺省项 + TextToSpeech.EngineInfo 的那一组；本端没有可枚举的系统引擎）。 */
  static systemEntry(): ReadAloudEngineEntry {
    const capability: TtsCapability = TtsEngineRegistry.capability();
    const entry = new ReadAloudEngineEntry();
    entry.id = 'system';
    entry.kind = TtsEngineKind.System;
    // 上游缺省项 engineId = ""（ReadAloudDelegate.kt:150-153）；每个平台引擎另有一条 engine.name（:155-163）。
    // 本端没有系统引擎枚举，用注册表给的 providerName 承载「哪个平台实现」，未注册时为空串。
    entry.engineId = capability.available ? capability.providerName : '';
    entry.displayName = SYSTEM_ENGINE_LABEL;
    entry.providerName = capability.providerName;
    entry.available = capability.available;
    entry.reason = capability.reason;
    return entry;
  }

  /**
   * 选择 → ttsEngine 偏好值。上游 ReadAloudPlayerCoordinator.kt:382-398 的 engineValue 映射，逐分支对齐。
   *
   * 返回 null 有两种含义，与上游一致：① 系统缺省引擎（engineId 为空）——落 null 即「用系统引擎」；
   * ② Cloud（上游第三源）不在本清单内：本卡只做 system + http 两源，传进来时不猜值（Cloud 的落盘在
   * ui/book/readaloud/cloudtts/CloudTtsEngineScreen.ets 面走 ReadAloudEngineSelection JSON）。
   */
  static toPreferenceValue(entry: ReadAloudEngineEntry): string | null {
    if (entry.kind === TtsEngineKind.Http) {
      return entry.engineId;
    }
    if (entry.kind === TtsEngineKind.System) {
      if (entry.engineId.length === 0) {
        return null;
      }
      return '{"title":' + jsonString(entry.displayName) + ',"value":' + jsonString(entry.engineId) + '}';
    }
    return null;
  }
}

/** 只转义一个 JSON 字符串（不用对象字面量拼 JSON：ArkTS 禁匿名对象字面量）。 */
function jsonString(value: string): string {
  return JSON.stringify(value);
}
