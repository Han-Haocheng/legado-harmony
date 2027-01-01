import { CloudTtsAudio, CloudTtsEngine, CloudTtsProviderType, CloudTtsSynthesisRequest, CloudTtsVoiceDescriptor } from '../../../domain/model/readaloud/CloudTtsModels';
import { CloudTtsHttpRequest, CloudTtsProvider, requireCloudTtsHttpClient, requireCloudTtsSuccessful, utf8Encode } from './CloudTtsProvider';

/**
 * OpenAiCloudTtsProvider —— 上游 help/readaloud/playback/OpenAiCloudTtsProvider.kt（73 行）逐项复刻。
 * OkHttp 同步调用 -> CloudTtsHttpClientPort（HTTP 伪造面沿 #555 惯例）。
 */
export class OpenAiCloudTtsProvider implements CloudTtsProvider {
  readonly type: string = CloudTtsProviderType.OpenAiSpeech;

  private static readonly DEFAULT_BASE_URL: string = 'https://api.openai.com/v1';
  private static readonly FORMATS: string[] = ['mp3', 'opus', 'aac', 'flac', 'wav', 'pcm'];
  private static readonly VOICES: string[] = [
    'alloy', 'ash', 'ballad', 'coral', 'echo', 'fable', 'nova', 'onyx',
    'sage', 'shimmer', 'verse', 'marin', 'cedar',
  ];

  async fetchVoices(engine: CloudTtsEngine): Promise<CloudTtsVoiceDescriptor[]> {
    return OpenAiCloudTtsProvider.VOICES.map((voice) =>
      new CloudTtsVoiceDescriptor(voice, voice.charAt(0).toUpperCase() + voice.slice(1)));
  }

  async synthesize(engine: CloudTtsEngine, request: CloudTtsSynthesisRequest): Promise<CloudTtsAudio> {
    if (engine.apiKey.trim() === '') throw new Error('OpenAI API Key 不能为空');
    if (engine.model.trim() === '') throw new Error('OpenAI TTS 模型不能为空');
    if (request.voiceId.trim() === '') throw new Error('OpenAI 音色不能为空');
    if (!(isFinite(request.speed) && request.speed >= 0.25 && request.speed <= 4)) {
      throw new Error('OpenAI TTS 速度必须在 0.25 到 4.0 之间');
    }
    const format = request.format.toLowerCase();
    if (!OpenAiCloudTtsProvider.FORMATS.includes(format)) {
      throw new Error('OpenAI TTS 不支持音频格式：' + format);
    }
    const instructionParts: string[] = [];
    if (request.style.trim() !== '') { instructionParts.push(request.style); }
    if (request.instructions.trim() !== '') { instructionParts.push(request.instructions); }
    const instructions = instructionParts.join(' ');
    const voicePayload: Record<string, Object> = { 'id': request.voiceId };
    const body: Record<string, Object> = {
      'model': engine.model,
      'input': request.text,
      'voice': request.voiceId.startsWith('voice_') ? voicePayload as Object : request.voiceId as Object,
      'response_format': format,
      'speed': request.speed as Object,
    };
    if (instructions.trim() !== '' && !engine.model.startsWith('tts-1')) {
      body['instructions'] = instructions;
    }
    const rawBaseUrl = engine.baseUrl.trim() === '' ? OpenAiCloudTtsProvider.DEFAULT_BASE_URL : engine.baseUrl;
    const baseUrl = rawBaseUrl.replace(/\/+$/, '');
    const endpoint = baseUrl.endsWith('/audio/speech') ? baseUrl : baseUrl + '/audio/speech';
    const httpRequest: CloudTtsHttpRequest = {
      url: endpoint,
      method: 'POST',
      headers: { 'Authorization': 'Bearer ' + engine.apiKey, 'Content-Type': 'application/json' },
      body: utf8Encode(JSON.stringify(body)),
    };
    const response = await requireCloudTtsHttpClient().newCall(httpRequest);
    requireCloudTtsSuccessful(response, 'OpenAI TTS');
    if (response.body.length === 0) {
      throw new Error('OpenAI TTS 没有返回音频数据');
    }
    return new CloudTtsAudio(response.body, format);
  }
}
