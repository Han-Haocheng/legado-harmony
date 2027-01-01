import { CloudTtsAudio, CloudTtsEngine, CloudTtsProviderType, CloudTtsSynthesisRequest, CloudTtsVoiceDescriptor } from '../../../domain/model/readaloud/CloudTtsModels';
import { CloudTtsHttpRequest, CloudTtsProvider, decodeBase64, pcm16MonoToWav, requireCloudTtsHttpClient, requireCloudTtsSuccessful, utf8Decode, utf8Encode } from './CloudTtsProvider';

/**
 * MimoCloudTtsProvider —— 上游 help/readaloud/playback/MimoCloudTtsProvider.kt（89 行）逐项复刻。
 * SSE 流式响应：上游 okio source.readUtf8Line 逐行读；本端对 response.body 解码后按 '\n' 切行，
 * 行尾空白统一 trim（与上游 readUtf8Line + trim 等价）。Base64 分片累积 -] WAV 包装。
 */
export class MimoCloudTtsProvider implements CloudTtsProvider {
  readonly type: string = CloudTtsProviderType.Mimo;

  private static readonly DEFAULT_BASE_URL: string = 'https://api.xiaomimimo.com/v1';
  private static readonly SAMPLE_RATE: number = 24000;
  private static readonly STYLES: string[] = ['开心', '悲伤', '愤怒', '惊讶', '恐惧', '厌恶', '小声', '平静'];

  private static voice(id: string, displayName: string, locale: string, gender: string): CloudTtsVoiceDescriptor {
    return new CloudTtsVoiceDescriptor(id, displayName, locale, gender, MimoCloudTtsProvider.STYLES, [], [], MimoCloudTtsProvider.SAMPLE_RATE);
  }

  private static readonly BUILT_IN_VOICES: CloudTtsVoiceDescriptor[] = [
    MimoCloudTtsProvider.voice('mimo_default', 'MiMo 默认', '', ''),
    MimoCloudTtsProvider.voice('冰糖', '冰糖', 'zh-CN', 'Female'),
    MimoCloudTtsProvider.voice('茉莉', '茉莉', 'zh-CN', 'Female'),
    MimoCloudTtsProvider.voice('苏打', '苏打', 'zh-CN', 'Male'),
    MimoCloudTtsProvider.voice('白桦', '白桦', 'zh-CN', 'Male'),
    MimoCloudTtsProvider.voice('Mia', 'Mia', 'en', 'Female'),
    MimoCloudTtsProvider.voice('Chloe', 'Chloe', 'en', 'Female'),
    MimoCloudTtsProvider.voice('Milo', 'Milo', 'en', 'Male'),
    MimoCloudTtsProvider.voice('Dean', 'Dean', 'en', 'Male'),
  ];

  async fetchVoices(engine: CloudTtsEngine): Promise<CloudTtsVoiceDescriptor[]> {
    return MimoCloudTtsProvider.BUILT_IN_VOICES;
  }

  async synthesize(engine: CloudTtsEngine, request: CloudTtsSynthesisRequest): Promise<CloudTtsAudio> {
    if (engine.apiKey.trim() === '') throw new Error('MiMo API Key 不能为空');
    if (engine.model.trim() === '') throw new Error('MiMo 模型不能为空');
    if (request.text.trim() === '') throw new Error('朗读文本不能为空');
    const expression = request.style.trim() !== '' ? '(' + request.style + ')' : '';
    const messages: Array<Record<string, string>> = [];
    if (request.instructions.trim() !== '') {
      messages.push({ 'role': 'user', 'content': request.instructions });
    }
    messages.push({ 'role': 'assistant', 'content': expression + request.text });
    const audio: Record<string, Object> = { 'format': 'pcm16', 'voice': request.voiceId };
    const body: Record<string, Object> = {
      'model': engine.model,
      'messages': messages,
      'audio': audio,
      'stream': true,
    };
    const rawBaseUrl = engine.baseUrl.trim() === '' ? MimoCloudTtsProvider.DEFAULT_BASE_URL : engine.baseUrl;
    const baseUrl = rawBaseUrl.replace(/\/+$/, '');
    const httpRequest: CloudTtsHttpRequest = {
      url: baseUrl + '/chat/completions',
      method: 'POST',
      headers: { 'api-key': engine.apiKey, 'Content-Type': 'application/json' },
      body: utf8Encode(JSON.stringify(body)),
    };
    const response = await requireCloudTtsHttpClient().newCall(httpRequest);
    requireCloudTtsSuccessful(response, 'MiMo TTS');
    const lines = utf8Decode(response.body).split('\n');
    const chunks: number[] = [];
    for (const rawLine of lines) {
      const line = rawLine.trim();
      if (!line.startsWith('data:')) continue;
      const payload = line.substring('data:'.length).trim();
      if (payload === '[DONE]') break;
      let audioData = '';
      try {
        const json = JSON.parse(payload) as Record<string, Object>;
        const choices = json['choices'] as Array<Record<string, Object>> | undefined;
        const delta = choices !== undefined && choices.length > 0 ? choices[0]['delta'] as Record<string, Object> | undefined : undefined;
        const audio = delta !== undefined ? delta['audio'] as Record<string, Object> | undefined : undefined;
        if (audio !== undefined && typeof audio['data'] === 'string') {
          audioData = audio['data'] as string;
        }
      } catch (error) {
        audioData = '';
      }
      if (audioData.trim() !== '') {
        const decoded = decodeBase64(audioData);
        for (const byte of decoded) { chunks.push(byte); }
      }
    }
    const bytes = new Uint8Array(chunks);
    if (bytes.length === 0) {
      throw new Error('MiMo TTS 没有返回音频数据');
    }
    return new CloudTtsAudio(pcm16MonoToWav(bytes, MimoCloudTtsProvider.SAMPLE_RATE), 'wav', MimoCloudTtsProvider.SAMPLE_RATE);
  }
}
