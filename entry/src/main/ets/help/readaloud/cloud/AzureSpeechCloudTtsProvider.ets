import { CloudTtsAudio, CloudTtsEngine, CloudTtsProviderType, CloudTtsSynthesisRequest, CloudTtsVoiceDescriptor } from '../../../domain/model/readaloud/CloudTtsModels';
import { CloudTtsHttpRequest, CloudTtsProvider, escapeXml, requireCloudTtsHttpClient, requireCloudTtsSuccessful, utf8Decode, utf8Encode } from './CloudTtsProvider';

/**
 * AzureSpeechCloudTtsProvider —— 上游 help/readaloud/playback/AzureSpeechCloudTtsProvider.kt（96 行）逐项复刻。
 * SSML 构造 + 远程音色表（StyleList/RolePlayList/SampleRateHertz 解析）；Float 百分比按 Kotlin Float 运算模拟。
 */
export class AzureSpeechCloudTtsProvider implements CloudTtsProvider {
  readonly type: string = CloudTtsProviderType.AzureSpeech;

  async fetchVoices(engine: CloudTtsEngine): Promise<CloudTtsVoiceDescriptor[]> {
    if (engine.apiKey.trim() === '') throw new Error('Azure Speech Key 不能为空');
    const url = (await this.endpoint(engine)) + '/cognitiveservices/voices/list';
    const httpRequest: CloudTtsHttpRequest = {
      url: url,
      method: 'GET',
      headers: { 'Ocp-Apim-Subscription-Key': engine.apiKey },
      body: null,
    };
    const response = await requireCloudTtsHttpClient().newCall(httpRequest);
    requireCloudTtsSuccessful(response, 'Azure Speech');
    const parsed = JSON.parse(utf8Decode(response.body)) as Object;
    if (!Array.isArray(parsed)) throw new Error('Azure Speech 音色响应不是 JSON 数组');
    const voices = parsed as Array<Record<string, Object>>;
    const result: CloudTtsVoiceDescriptor[] = [];
    for (const voice of voices) {
      const shortName = AzureSpeechCloudTtsProvider.getString(voice, 'ShortName');
      const localName = AzureSpeechCloudTtsProvider.optString(voice, 'LocalName', '');
      const displayName = localName.trim() !== ''
        ? localName
        : AzureSpeechCloudTtsProvider.optString(voice, 'DisplayName', shortName);
      const styles = AzureSpeechCloudTtsProvider.toStringList(voice['StyleList']);
      const roles = AzureSpeechCloudTtsProvider.toStringList(voice['RolePlayList']);
      const sampleRateText = AzureSpeechCloudTtsProvider.optString(voice, 'SampleRateHertz', '');
      result.push(new CloudTtsVoiceDescriptor(
        shortName, displayName,
        AzureSpeechCloudTtsProvider.optString(voice, 'Locale', ''),
        AzureSpeechCloudTtsProvider.optString(voice, 'Gender', ''),
        styles, roles, [], AzureSpeechCloudTtsProvider.toIntOrNull(sampleRateText)));
    }
    return result;
  }

  async synthesize(engine: CloudTtsEngine, request: CloudTtsSynthesisRequest): Promise<CloudTtsAudio> {
    if (engine.apiKey.trim() === '') throw new Error('Azure Speech Key 不能为空');
    if (request.voiceId.trim() === '') throw new Error('Azure 音色不能为空');
    let locale = request.locale;
    if (locale.trim() === '') {
      const parts = request.voiceId.split('-').slice(0, 2).join('-');
      locale = parts.trim() !== '' ? parts : 'zh-CN';
    }
    const prosody = '<prosody rate="' + AzureSpeechCloudTtsProvider.floatText(request.speed) +
      '" pitch="' + AzureSpeechCloudTtsProvider.percentText(request.pitch) +
      '" volume="' + AzureSpeechCloudTtsProvider.percentText(request.volume) +
      '">' + escapeXml(request.text) + '</prosody>';
    let expressed = prosody;
    if (request.style.trim() !== '' || request.role.trim() !== '') {
      const style = request.style.trim() !== '' ? request.style : 'general';
      let roleAttr = '';
      if (request.role.trim() !== '') { roleAttr = ' role="' + escapeXml(request.role) + '"'; }
      expressed = '<mstts:express-as style="' + escapeXml(style) + '"' + roleAttr + '>' + prosody + '</mstts:express-as>';
    }
    const ssml = '<speak version="1.0" xmlns="http://www.w3.org/2001/10/synthesis" xmlns:mstts="https://www.w3.org/2001/mstts" xml:lang="' +
      escapeXml(locale) + '"><voice name="' + escapeXml(request.voiceId) + '">' + expressed + '</voice></speak>';
    const lowerFormat = request.format.toLowerCase();
    let outputFormat = 'audio-24khz-48kbitrate-mono-mp3';
    if (lowerFormat === 'wav') {
      outputFormat = 'riff-24khz-16bit-mono-pcm';
    } else if (lowerFormat === 'ogg' || lowerFormat === 'opus') {
      outputFormat = 'ogg-24khz-16bit-mono-opus';
    }
    const httpRequest: CloudTtsHttpRequest = {
      url: (await this.endpoint(engine)) + '/cognitiveservices/v1',
      method: 'POST',
      headers: {
        'Ocp-Apim-Subscription-Key': engine.apiKey,
        'X-Microsoft-OutputFormat': outputFormat,
        'User-Agent': 'Legado',
        'Content-Type': 'application/ssml+xml',
      },
      body: utf8Encode(ssml),
    };
    const response = await requireCloudTtsHttpClient().newCall(httpRequest);
    requireCloudTtsSuccessful(response, 'Azure Speech');
    if (response.body.length === 0) {
      throw new Error('Azure Speech 没有返回音频数据');
    }
    return new CloudTtsAudio(response.body, lowerFormat);
  }

  private async endpoint(engine: CloudTtsEngine): Promise<string> {
    const trimmed = engine.baseUrl.trim().replace(/\/+$/, '');
    if (trimmed !== '') return trimmed;
    if (engine.region.trim() === '') throw new Error('Azure 区域不能为空');
    return 'https://' + engine.region + '.tts.speech.microsoft.com';
  }

  private static optString(obj: Record<string, Object>, key: string, fallback: string): string {
    const value = obj[key];
    if (value === undefined || value === null) return fallback;
    if (typeof value === 'string') return value as string;
    if (typeof value === 'number' || typeof value === 'boolean') return String(value);
    return fallback;
  }

  private static getString(obj: Record<string, Object>, key: string): string {
    const value = obj[key];
    if (value === undefined || value === null) throw new Error('Azure Speech 缺少字段 ' + key);
    if (typeof value === 'string') return value as string;
    if (typeof value === 'number' || typeof value === 'boolean') return String(value);
    throw new Error('Azure Speech 字段不是字符串：' + key);
  }

  private static toStringList(value: Object | undefined): string[] {
    if (value === undefined || value === null || !Array.isArray(value)) return [];
    const out: string[] = [];
    for (const item of value as Array<Object>) {
      if (item === null || item === undefined) throw new Error('Azure Speech 列表元素为空');
      out.push(typeof item === 'string' ? item as string : String(item));
    }
    return out;
  }

  /** Kotlin String.toIntOrNull()：十进制可选正负号，越界/非数字回 null。 */
  private static toIntOrNull(text: string): number | null {
    if (!/^[+-]?[0-9]+$/.test(text)) return null;
    const value = Number(text);
    if (!Number.isFinite(value)) return null;
    if (value < -2147483648 || value > 2147483647) return null;
    return Math.trunc(value);
  }

  /** Kotlin Float.toString()（SSML rate）：整数值带 .0，非整数按最小十进制表示。 */
  private static floatText(value: number): string {
    if (Number.isInteger(value)) return value.toFixed(1);
    return String(value);
  }

  /** 上游 Float.toAzurePitch()/toAzureVolume()：(f - 1f) * 100 的 Float 运算截断，再钳 [-100,100]。 */
  private static percentText(value: number): string {
    const f32 = Math.fround(value);
    const diff = Math.fround(f32 - 1);
    const product = Math.fround(diff * 100);
    let rounded = Math.trunc(product);
    if (rounded < -100) rounded = -100;
    if (rounded > 100) rounded = 100;
    return String(rounded) + '%';
  }
}
