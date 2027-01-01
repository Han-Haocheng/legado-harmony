import { CloudTtsAudio, CloudTtsEngine, CloudTtsProviderType, CloudTtsSynthesisRequest, CloudTtsVoiceDescriptor } from '../../../domain/model/readaloud/CloudTtsModels';
import { CloudTtsHttpRequest, CloudTtsProvider, decodeBase64, requireCloudTtsHttpClient, requireCloudTtsSuccessful, utf8Decode, utf8Encode } from './CloudTtsProvider';
import { util } from '@kit.ArkTS';

/**
 * VolcengineCloudTtsProvider —— 上游 help/readaloud/playback/VolcengineCloudTtsProvider.kt（86 行）逐项复刻。
 * 火山引擎 TTS HTTP 接口：optionsJson 提供 cluster/uid 覆盖；Uuid.random -> util.generateRandomUUID(true)。
 */
export class VolcengineCloudTtsProvider implements CloudTtsProvider {
  readonly type: string = CloudTtsProviderType.Volcengine;

  private static readonly DEFAULT_ENDPOINT: string = 'https://openspeech.bytedance.com/api/v1/tts';
  private static readonly FORMATS: string[] = ['mp3', 'ogg_opus', 'wav', 'pcm'];
  private static readonly BUILT_IN_VOICES: CloudTtsVoiceDescriptor[] = [
    new CloudTtsVoiceDescriptor('BV001_streaming', '通用女声', 'zh-CN', 'Female'),
    new CloudTtsVoiceDescriptor('BV002_streaming', '通用男声', 'zh-CN', 'Male'),
    new CloudTtsVoiceDescriptor('BV700_streaming', '灿灿', 'zh-CN', 'Female'),
    new CloudTtsVoiceDescriptor('BV701_streaming', '擎苍', 'zh-CN', 'Male'),
  ];

  async fetchVoices(engine: CloudTtsEngine): Promise<CloudTtsVoiceDescriptor[]> {
    return VolcengineCloudTtsProvider.BUILT_IN_VOICES;
  }

  async synthesize(engine: CloudTtsEngine, request: CloudTtsSynthesisRequest): Promise<CloudTtsAudio> {
    if (engine.appId.trim() === '') throw new Error('火山引擎 App ID 不能为空');
    if (engine.apiKey.trim() === '') throw new Error('火山引擎 Access Token 不能为空');
    if (!(isFinite(request.speed) && request.speed >= 0.2 && request.speed <= 3)) {
      throw new Error('火山引擎语速必须在 0.2 到 3.0 之间');
    }
    if (!(isFinite(request.pitch) && request.pitch >= 0.1 && request.pitch <= 3)) {
      throw new Error('火山引擎音调必须在 0.1 到 3.0 之间');
    }
    if (!(isFinite(request.volume) && request.volume >= 0.1 && request.volume <= 3)) {
      throw new Error('火山引擎音量必须在 0.1 到 3.0 之间');
    }
    const format = request.format.toLowerCase();
    if (!VolcengineCloudTtsProvider.FORMATS.includes(format)) {
      throw new Error('火山引擎不支持音频格式：' + format);
    }
    const options = VolcengineCloudTtsProvider.parseJsonObject(engine.optionsJson);
    const audio: Record<string, Object> = {
      'voice_type': request.voiceId,
      'encoding': format,
      'speed_ratio': request.speed as Object,
      'volume_ratio': request.volume as Object,
      'pitch_ratio': request.pitch as Object,
    };
    if (request.style.trim() !== '') { audio['emotion'] = request.style; }
    const appPayload: Record<string, Object> = {
      'appid': engine.appId,
      'token': engine.apiKey,
      'cluster': VolcengineCloudTtsProvider.optString(options, 'cluster', 'volcano_tts'),
    };
    const userPayload: Record<string, Object> = { 'uid': VolcengineCloudTtsProvider.optString(options, 'uid', 'legado') };
    const requestPayload: Record<string, Object> = {
      'reqid': util.generateRandomUUID(true),
      'text': request.text,
      'text_type': 'plain',
      'operation': 'query',
    };
    const body: Record<string, Object> = {
      'app': appPayload,
      'user': userPayload,
      'audio': audio,
      'request': requestPayload,
    };
    const endpoint = engine.baseUrl.trim() !== '' ? engine.baseUrl : VolcengineCloudTtsProvider.DEFAULT_ENDPOINT;
    const httpRequest: CloudTtsHttpRequest = {
      url: endpoint,
      method: 'POST',
      headers: { 'Authorization': 'Bearer;' + engine.apiKey, 'Content-Type': 'application/json' },
      body: utf8Encode(JSON.stringify(body)),
    };
    const response = await requireCloudTtsHttpClient().newCall(httpRequest);
    requireCloudTtsSuccessful(response, '火山引擎 TTS');
    const json = JSON.parse(utf8Decode(response.body)) as Record<string, Object>;
    const code = VolcengineCloudTtsProvider.optInt(json, 'code');
    if (code !== 0 && code !== 3000) {
      throw new Error('火山引擎 TTS 请求失败（' + code + '）：' + VolcengineCloudTtsProvider.optString(json, 'message', ''));
    }
    const data = VolcengineCloudTtsProvider.optString(json, 'data', '');
    if (data.trim() === '') throw new Error('火山引擎 TTS 没有返回音频数据');
    return new CloudTtsAudio(decodeBase64(data), format);
  }

  private static parseJsonObject(text: string): Record<string, Object> {
    try {
      const parsed = JSON.parse(text) as Object;
      if (parsed !== null && typeof parsed === 'object' && !Array.isArray(parsed)) {
        return parsed as Record<string, Object>;
      }
    } catch (error) {
      // 上游 runCatching { JSONObject(engine.optionsJson) }.getOrElse { JSONObject() }
    }
    return {};
  }

  private static optString(obj: Record<string, Object>, key: string, fallback: string): string {
    const value = obj[key];
    if (value === undefined || value === null) return fallback;
    if (typeof value === 'string') return value as string;
    if (typeof value === 'number' || typeof value === 'boolean') return String(value);
    return fallback;
  }

  private static optInt(obj: Record<string, Object>, key: string): number {
    const value = obj[key];
    if (typeof value === 'number') return Math.trunc(value);
    if (typeof value === 'string') {
      const trimmed = (value as string).trim();
      if (/^[+-]?[0-9]+$/.test(trimmed)) return Number(trimmed);
      return 0;
    }
    if (typeof value === 'boolean') return (value as boolean) ? 1 : 0;
    return 0;
  }
}
