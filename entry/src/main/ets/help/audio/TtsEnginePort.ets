/**
 * 语音合成平台端口（capability boundary）。
 *
 * 为什么要有这一层：
 *  本仓库构建用的是 OpenHarmony SDK 26.0.0（build-profile.json5 里 runtimeOS = OpenHarmony），
 *  该 SDK **不包含任何系统语音合成 API**：没有 @kit.CoreSpeechKit，也没有 @ohos.ai.textToSpeech，
 *  连 TextToSpeech 符号都搜不到（实测路径 .ohos-sdk/linux/26.0.0/ets/{api,kits}）。
 *  华为的 HarmonyOS（HMS）SDK 才提供 Core Speech Kit。直接 import 一个不存在的模块会让
 *  整个文件退化成 any（正是 arkts-no-any-unknown 报出来的那种错），而不是一个明确的
 *  「该能力不可用」结论。
 *
 *  按仓库约定（AGENTS.md「平台能力不可用时必须显式建模为 capability/unsupported，
 *  不得用静默空实现伪造跨平台支持」），这里做两件事：
 *   1. 定义朗读侧唯一依赖的接口 TtsEnginePort（create/speak/stop/listVoices + 回调）；
 *   2. 用 TtsEngineRegistry 记录「当前 SDK 有没有实现」；没有时 capability().available = false
 *      且 reason 写明原因，朗读服务据此明确失败（打日志 + 不发声），不假报成功。
 *
 * 两个槽位（见 TtsEngineRegistry 的类注释）：
 *   - 系统外壳（入口给 SystemTtsEngine）：启动装配时由 EntryAbility 注册一次，
 *     调用方统一走 TtsEngineRegistry.createShell()，不再直接 new（否则绕过注册表）。
 *   - 平台实现（engine 端口）：当前构建 SDK 没有任何可注册的实现，所以两个槽位分开存，
 *     SystemTtsEngine.create() 只读平台槽位（TtsEngineRegistry.createPlatform()）。
 * 在 HMS SDK 上启用系统 TTS 的方式（等构建环境换成 HarmonyOS SDK 时）：
 *   1. 新建 help/audio/platform/CoreSpeechKitTtsEngine.ets，实现 TtsEnginePort；
 *   2. import { textToSpeech } from '@kit.CoreSpeechKit'；
 *   3. 启动装配调用 TtsEngineRegistry.registerPlatform(() => new CoreSpeechKitTtsEngine(), 'Core Speech Kit')；
 *   4. 其余代码（TTS.ets / TTSReadAloudService.ets / 切块聚合）一行都不用改。
 * Core Speech Kit 的字段映射表见 help/audio/INVENTORY.md §6。
 *
 * 端口形态边界（只读结论，本文件不覆盖、不改接口语义；百度路线 A/B 依赖，见 #407）：
 *   本接口只承载「文本 → 平台自己发声」一种形态（create/speak/stop + 段落粒度回调）。
 *   因此「引擎自带播放」（prepare/start/pause/resume 与进度回调）与「合成落盘」
 *   （拿到合成音频字节并写成文件）两种形态都不被覆盖；需要时必须另开口子
 *   （新立接口或扩展 TtsEnginePort），不在本文件里硬塞字段。
 */

import { SystemTtsEngine } from './SystemTtsEngine';

/** 引擎回调（沿用上游 TTSUtteranceListener 的四个事件）。 */
export interface TtsSpeakListener {
  onStart: (utteranceId: string) => void;
  onComplete: (utteranceId: string) => void;
  onStop: (utteranceId: string) => void;
  onError: (utteranceId: string, errorCode: number, errorMessage: string) => void;
}

/** 引擎原生音色信息（对应 Core Speech Kit 的 VoiceInfo，去掉平台专有字段）。 */
export class TtsNativeEngineInfo {
  /** 音色下标；鸿蒙侧是 person（中文 13/0、21，英文 8）。 */
  person: number = 0;
  /** 语种，如 zh-CN / en-US。 */
  language: string = '';
  /** 平台给的展示名；没有时由 SystemTtsVoiceCatalog 兜底。 */
  displayName: string = '';
}

/** 一次朗读的平台端口。所有方法都与 android.speech.tts.TextToSpeech 同形。 */
export interface TtsEnginePort {
  isCreated(): boolean;
  isSpeaking(): boolean;
  setListener(listener: TtsSpeakListener): void;
  /** 创建（或重建）引擎实例；false = 平台侧创建失败。 */
  create(person: number): Promise<boolean>;
  /**
   * 朗读一句。queueMode 0 = 排队（android QUEUE_ADD），1 = 抢占（QUEUE_FLUSH）。
   * 返回 false = 引擎拒绝/未就绪。
   */
  speak(utteranceId: string, text: string, queueMode: number, speed: number, pitch: number,
    volume: number): boolean;
  stop(): void;
  shutdown(): void;
  listVoices(): Promise<TtsNativeEngineInfo[]>;
}

/** 能力探测结果。available=false 时 reason 必须能直接展示给开发者。 */
export class TtsCapability {
  available: boolean = false;
  reason: string = '';
  /** 提供方名字（平台实现自己填，例如 'Core Speech Kit'）。 */
  providerName: string = '';
}

const DEFAULT_UNAVAILABLE_REASON: string =
  '当前构建 SDK（OpenHarmony 26.0.0）不提供系统语音合成 API：既无 @kit.CoreSpeechKit，' +
    '也无 @ohos.ai.textToSpeech。需要 HarmonyOS(HMS) SDK 或经 TtsEngineRegistry.registerPlatform() ' +
    '注册自研/云端引擎实现（系统外壳已由启动装配注册，但外壳不是平台实现）。';

/**
 * 引擎注册表：朗读侧只认这里注册的实现。
 *
 * 不做「猜 SDK 有没有某个模块」这种运行时探测：ArkTS 是编译期静态链接，模块不存在时
 * 连 import 都过不去，所以「有没有」必须在构建期由注册行为表达。
 */
export class TtsEngineRegistry {
  private static factory: (() => TtsEnginePort | null) | null = null;
  private static providerName: string = '';
  /** 系统外壳槽位：启动装配注册，供 createShell() 取用；与平台槽位分开存，互不递归。 */
  private static shellFactory: (() => SystemTtsEngine | null) | null = null;
  private static unavailableReason: string = DEFAULT_UNAVAILABLE_REASON;

  /** 注册平台实现（幂等；重复注册以后者为准，便于测试替换）。 */
  static register(factory: () => TtsEnginePort | null, providerName: string = ''): void {
    TtsEngineRegistry.factory = factory;
    TtsEngineRegistry.providerName = providerName;
  }
  static unregister(): void {
    TtsEngineRegistry.factory = null;
    TtsEngineRegistry.providerName = '';
  }
  /** 覆盖不可用原因（例如换成「未登录」「音色未下载」）。 */
  static setUnavailableReason(reason: string): void {
    TtsEngineRegistry.unavailableReason = reason;
  }

  /**
   * 注册系统引擎外壳（启动装配调用一次；幂等，重复注册以后者为准，便于测试替换）。
   *
   * 与 register() 分开：register() 是「平台实现」槽位，由 createPlatform() 读取；
   * 这里注册的是系统 TTS 的入口外壳，由 createShell() 读取。两槽位分开存，
   * SystemTtsEngine.create() 取平台实现时不会把自己再取回来，避免无限递归。
   */
  static registerShell(factory: () => SystemTtsEngine | null): void {
    TtsEngineRegistry.shellFactory = factory;
  }

  /** 新建一个系统引擎外壳；启动装配未注册时返回 null（调用方必须显式报原因，不得回落其它实现）。 */
  static createShell(): SystemTtsEngine | null {
    const factory = TtsEngineRegistry.shellFactory;
    if (factory === null) {
      return null;
    }
    return factory();
  }

  /**
   * 注册平台实现（engine 端口）。
   *
   * 只加一个专用入口，不改 register() 的既有语义（register() 的读侧仍是 create()）。
   * 当前构建 SDK 无系统语音合成 API，没有任何实现可注册 —— 这是「能力不可用」的显式表达，
   * 不是遗漏；HMS SDK 上由 CoreSpeechKitTtsEngine 走这里注册。
   */
  static registerPlatform(factory: () => TtsEnginePort | null, providerName: string = ''): void {
    TtsEngineRegistry.register(factory, providerName);
  }

  /**
   * 新建一个平台实现实例；没有注册时返回 null。
   *
   * SystemTtsEngine（外壳）只读这里：外壳自己绝不能走 create() —— 入口侧已把「外壳工厂」
   * 注册给 createShell()，若外壳再调 create() 会取回外壳自身、无限递归。
   */
  static createPlatform(): TtsEnginePort | null {
    return TtsEngineRegistry.create();
  }

  /** 当前不可用原因（能力不可用时供调用方显式报出，不静默回落）。 */
  static unavailableReasonText(): string {
    return TtsEngineRegistry.unavailableReason;
  }
  /** 新建一个平台引擎实例；没有注册时返回 null。 */
  static create(): TtsEnginePort | null {
    const factory = TtsEngineRegistry.factory;
    if (factory === null) {
      return null;
    }
    return factory();
  }
  /** 能力探测：朗读服务与设置页据此显示「当前设备不支持朗读」。 */
  static capability(): TtsCapability {
    const capability = new TtsCapability();
    capability.available = TtsEngineRegistry.factory !== null;
    capability.providerName = TtsEngineRegistry.providerName;
    capability.reason = capability.available ? '' : TtsEngineRegistry.unavailableReason;
    return capability;
  }
}