import { fileIo as fs } from '@kit.CoreFileKit';
import { CloudTtsEngineGateway } from '../../../domain/gateway/CloudTtsEngineGateway';
import { CloudTtsEngine, CloudTtsSynthesisRequest, CloudTtsVoiceDescriptor } from '../../../domain/model/readaloud/CloudTtsModels';
import { CloudTtsVoiceConfig } from '../../../domain/model/readaloud/CloudTtsVoiceConfig';

import { CloudTtsProviderRegistry } from './CloudTtsProviderRegistry';
import { CloudTtsEmotionControl, CloudTtsEmotionMapper } from './CloudTtsEmotionMapper';
import { CloudTtsRoleInstructionMapper } from './CloudTtsRoleInstructionMapper';
import { CharacterPerformanceInstructionBuilder, VoicePoolNamesPort } from './CharacterPerformanceInstructionBuilder';
import {
  CharacterPerformanceProfile,
  ReadAloudVoice,
  SpeechRoleType
} from '../../../domain/model/readaloud/ReadAloudSpeechModels';


/**
 * CloudTtsAudioSynthesizer —— 上游 help/readaloud/playback/CloudTtsAudioSynthesizer.kt（98 行）逐项复刻。
 * 云端 TTS 编排层：音色目录拉取 + 配置驱动的合成（情绪/角色表演/心声指令拼接）+ 落盘。
 *
 * 形态差异（平台替身档 4，见 case readaloud-cloud-tts-synth README §5）：
 *  - java.io.File output -> 路径字符串 + @kit.CoreFileKit fileIo（本仓既有写法，见 CoverAlbumRepository）；
 *    parentFile?.mkdirs() / writeBytes() / length() > 0 分别对应 mkdirSync(parent, true) / open+write+close / statSync.size。
 *  - GSON -> JSON.parse + 逐字段读（缺字段回默认；非法 traitsJson 回 CloudTtsVoiceConfig()，照上游 runCatching 语义）；
 *  - Kotlin 两个同名重载在 ArkTS 无法并存，合并为联合参数（typeof 分流），方法名/参数语义不变：
 *    fetchVoices(engineId) 与 fetchVoices(engine)；synthesize(engine, request, output) 与
 *    synthesize(voice, text, output, styleOverride, characterPerformance, roleType)。
 *  - CharacterPerformanceInstructionBuilder 在本端是实例类（构造要注入 VoicePoolNamesPort，批 7 口径）；
 *    上游该 object 直接读 VoicePoolStore.poolNameOrEmpty。构造第二参可注入端口；未注入时用空端口（池名一律空，不伪造池名）。
 */

/** 未注入 VoicePoolNamesPort 时的默认端口：池名一律空（产品接线须注入真实 VoicePoolStore 适配）。 */
class EmptyVoicePoolNames implements VoicePoolNamesPort {
  poolNameOrEmpty(_raw: string | null): string {
    return '';
  }
}

export class CloudTtsAudioSynthesizer {
  private readonly engineGateway: CloudTtsEngineGateway;
  private readonly registry: CloudTtsProviderRegistry;
  private readonly characterPerformance: CharacterPerformanceInstructionBuilder;

  constructor(engineGateway: CloudTtsEngineGateway,
    voicePoolNames: VoicePoolNamesPort = new EmptyVoicePoolNames()) {
    this.engineGateway = engineGateway;
    this.registry = new CloudTtsProviderRegistry();
    this.characterPerformance = new CharacterPerformanceInstructionBuilder(voicePoolNames);
  }

  /**
   * 上游 fetchVoices(engineId: String)：网关查引擎（不存在/停用 throw）后转给提供商拉音色。
   * 上游 fetchVoices(engine: CloudTtsEngine)：不查网关、不校验 enabled，直接转给提供商。
   */
  async fetchVoices(engineOrId: string | CloudTtsEngine): Promise<CloudTtsVoiceDescriptor[]> {
    if (typeof engineOrId === 'string') {
      const engine: CloudTtsEngine | null = await this.engineGateway.get(engineOrId);
      if (engine === null || engine === undefined) {
        throw new Error('云 TTS 引擎不存在');
      }
      if (!engine.enabled) {
        throw new Error('云 TTS 引擎已停用');
      }
      return this.registry.get(engine.provider).fetchVoices(engine);
    }
    const engine: CloudTtsEngine = engineOrId as CloudTtsEngine;
    return this.registry.get(engine.provider).fetchVoices(engine);
  }

  /**
   * 上游 synthesize(engine, request, output)：直接按 request 合成并写 output，返回文件非空。
   * 上游 synthesize(voice, text, output, styleOverride="", characterPerformance=null, roleType=Unknown)：
   * 读 voice.engineId 对应引擎（查不到/停用返回 false），解析 traitsJson/emotionCatalogJson，
   * 拼接 instructions（配置 -> 角色表演 -> 心声 -> 情绪，逐项非空才进），写 output，返回文件非空。
   */
  async synthesize(
    engineOrVoice: CloudTtsEngine | ReadAloudVoice,
    requestOrText: CloudTtsSynthesisRequest | string,
    output: string,
    styleOverride: string = '',
    characterPerformance: CharacterPerformanceProfile | null = null,
    roleType: SpeechRoleType = SpeechRoleType.Unknown,
  ): Promise<boolean> {
    if (typeof requestOrText !== 'string') {
      const engine: CloudTtsEngine = engineOrVoice as CloudTtsEngine;
      const request: CloudTtsSynthesisRequest = requestOrText as CloudTtsSynthesisRequest;
      const audio = await this.registry.get(engine.provider).synthesize(engine, request);
      return writeAudioOutput(output, audio.bytes);
    }
    const voice: ReadAloudVoice = engineOrVoice as ReadAloudVoice;
    const text: string = requestOrText as string;
    const engine: CloudTtsEngine | null = await this.engineGateway.get(voice.engineId);
    if (engine === null || engine === undefined) {
      return false;
    }
    if (!engine.enabled) {
      return false;
    }
    const config: CloudTtsVoiceConfig = parseVoiceConfig(voice.traitsJson);
    const supportedStyles: Set<string> = parseEmotionCatalog(voice.emotionCatalogJson);
    const emotionControl: CloudTtsEmotionControl = config.automaticEmotion !== false
      ? CloudTtsEmotionMapper.map(engine.provider, styleOverride)
      : new CloudTtsEmotionControl();
    const mappedStyle: string | null = supportedStyles.has(emotionControl.style) ? emotionControl.style : null;
    const characterInstruction: string = config.characterPersonality !== false
      ? this.characterPerformance.build(engine.provider, characterPerformance)
      : '';
    const roleInstruction: string = config.thoughtPerformance !== false
      ? CloudTtsRoleInstructionMapper.map(engine.provider, roleType)
      : '';
    const instructionParts: string[] = [];
    if (isNotBlank(config.instructions)) {
      instructionParts.push(config.instructions);
    }
    if (isNotBlank(characterInstruction)) {
      instructionParts.push(characterInstruction);
    }
    if (isNotBlank(roleInstruction)) {
      instructionParts.push(roleInstruction);
    }
    if (isNotBlank(emotionControl.instruction)) {
      instructionParts.push(emotionControl.instruction);
    }
    const instructions: string = instructionParts.join(' ');
    const request = new CloudTtsSynthesisRequest(
      text, voice.speakerId, config.locale,
      mappedStyle !== null ? mappedStyle : config.style,
      config.role, instructions, config.speed, config.pitch, config.volume, config.format, config.sampleRate);
    const audio = await this.registry.get(engine.provider).synthesize(engine, request);
    return writeAudioOutput(output, audio.bytes);
  }
}

/** Kotlin String.isNotBlank：至少一个非空白字符。 */
function isNotBlank(text: string): boolean {
  return text.trim().length > 0;
}

function parentPathOf(path: string): string {
  const index: number = path.lastIndexOf('/');
  if (index < 0) {
    return '';
  }
  if (index === 0) {
    return '/';
  }
  return path.substring(0, index);
}

/** 上游 output.parentFile?.mkdirs() + output.writeBytes(bytes) + output.length() > 0。 */
function writeAudioOutput(path: string, bytes: Uint8Array): boolean {
  const parent: string = parentPathOf(path);
  if (parent.length > 0) {
    try {
      fs.mkdirSync(parent, true);
    } catch (error) {
      // 目录已存在时 mkdirSync 抛错，忽略（与 File.mkdirs() 返回 false 同语义）
    }
  }
  const file = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
  try {
    const buffer: ArrayBuffer = new ArrayBuffer(bytes.byteLength);
    new Uint8Array(buffer).set(bytes);
    fs.writeSync(file.fd, buffer);
  } finally {
    fs.closeSync(file);
  }
  return fs.statSync(path).size > 0;
}

/** 上游 runCatching { GSON.fromJson(traitsJson, CloudTtsVoiceConfig) }.getOrNull() ?: CloudTtsVoiceConfig()。 */
function parseVoiceConfig(traitsJson: string): CloudTtsVoiceConfig {
  const config = new CloudTtsVoiceConfig();
  let parsed: Object | null = null;
  try {
    parsed = JSON.parse(traitsJson) as Object | null;
  } catch (error) {
    return config;
  }
  if (parsed === null || typeof parsed !== 'object' || Array.isArray(parsed)) {
    return config;
  }
  const obj: Record<string, Object> = parsed as Record<string, Object>;
  config.locale = optString(obj, 'locale', config.locale);
  config.style = optString(obj, 'style', config.style);
  config.role = optString(obj, 'role', config.role);
  config.instructions = optString(obj, 'instructions', config.instructions);
  config.automaticEmotion = optBoolean(obj, 'automaticEmotion');
  config.characterPersonality = optBoolean(obj, 'characterPersonality');
  config.thoughtPerformance = optBoolean(obj, 'thoughtPerformance');
  config.speed = optNumber(obj, 'speed', config.speed);
  config.pitch = optNumber(obj, 'pitch', config.pitch);
  config.volume = optNumber(obj, 'volume', config.volume);
  config.format = optString(obj, 'format', config.format);
  config.sampleRate = optInt(obj, 'sampleRate');
  return config;
}

/** 上游 runCatching { GSON.fromJson(emotionCatalogJson, Array<String>) }.toSet() 失败回空集。 */
function parseEmotionCatalog(emotionCatalogJson: string): Set<string> {
  const out = new Set<string>();
  let parsed: Object | null = null;
  try {
    parsed = JSON.parse(emotionCatalogJson) as Object | null;
  } catch (error) {
    return out;
  }
  if (parsed === null || !Array.isArray(parsed)) {
    return out;
  }
  const items: Object[] = parsed as Object[];
  for (const item of items) {
    if (typeof item === 'string') {
      out.add(item as string);
    } else if (typeof item === 'number' || typeof item === 'boolean') {
      out.add(String(item));
    }
  }
  return out;
}

function optString(obj: Record<string, Object>, key: string, fallback: string): string {
  const value = obj[key];
  if (value === undefined || value === null) return fallback;
  if (typeof value === 'string') return value as string;
  if (typeof value === 'number' || typeof value === 'boolean') return String(value);
  return fallback;
}

function optBoolean(obj: Record<string, Object>, key: string): boolean | null {
  const value = obj[key];
  if (typeof value === 'boolean') return value as boolean;
  if (typeof value === 'string') {
    const lower = (value as string).trim().toLowerCase();
    if (lower === 'true') return true;
    if (lower === 'false') return false;
  }
  return null;
}

function optNumber(obj: Record<string, Object>, key: string, fallback: number): number {
  const value = obj[key];
  if (typeof value === 'number') return value as number;
  if (typeof value === 'string') {
    const trimmed = (value as string).trim();
    const parsed = Number(trimmed);
    if (trimmed !== '' && isFinite(parsed)) return parsed;
  }
  return fallback;
}

function optInt(obj: Record<string, Object>, key: string): number | null {
  const value = obj[key];
  if (typeof value === 'number') return Math.trunc(value as number);
  if (typeof value === 'string') {
    const trimmed = (value as string).trim();
    if (/^[+-]?[0-9]+$/.test(trimmed)) return Number(trimmed);
  }
  return null;
}
