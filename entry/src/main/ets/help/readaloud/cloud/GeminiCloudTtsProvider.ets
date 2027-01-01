import { CloudTtsAudio, CloudTtsEngine, CloudTtsProviderType, CloudTtsSynthesisRequest, CloudTtsVoiceDescriptor } from '../../../domain/model/readaloud/CloudTtsModels';
import { CloudTtsHttpRequest, CloudTtsProvider, decodeBase64, pcm16MonoToWav, requireCloudTtsHttpClient, requireCloudTtsSuccessful, utf8Decode, utf8Encode } from './CloudTtsProvider';

/**
 * GeminiCloudTtsProvider —— 上游 help/readaloud/playback/GeminiCloudTtsProvider.kt（94 行）逐项复刻。
 * android.util.Base64 -> decodeBase64；PCM 裸流 -> pcm16MonoToWav 包装（SAMPLE_RATE 24000）。
 */
export class GeminiCloudTtsProvider implements CloudTtsProvider {
  readonly type: string = CloudTtsProviderType.GeminiTts;

  private static readonly DEFAULT_BASE_URL: string = 'https://generativelanguage.googleapis.com/v1beta';
  private static readonly SAMPLE_RATE: number = 24000;
  private static readonly ENCODED_AUDIO_TYPES: string[] = [
    'audio/wav', 'audio/wave', 'audio/x-wav', 'audio/mpeg', 'audio/mp3',
    'audio/ogg', 'audio/opus', 'audio/flac',
  ];
  private static readonly VOICES: string[] = [
    'Kore', 'Puck', 'Charon', 'Fenrir', 'Leda', 'Orus', 'Aoede', 'Callirrhoe',
    'Autonoe', 'Enceladus', 'Iapetus', 'Umbriel', 'Algieba', 'Despina', 'Erinome',
    'Algenib', 'Rasalgethi', 'Laomedeia', 'Achernar', 'Alnilam', 'Schedar', 'Gacrux',
    'Pulcherrima', 'Achird', 'Zubenelgenubi', 'Vindemiatrix', 'Sadachbia',
    'Sadaltager', 'Sulafat',
  ];

  async fetchVoices(engine: CloudTtsEngine): Promise<CloudTtsVoiceDescriptor[]> {
    return GeminiCloudTtsProvider.VOICES.map((voice) => new CloudTtsVoiceDescriptor(voice, voice));
  }

  async synthesize(engine: CloudTtsEngine, request: CloudTtsSynthesisRequest): Promise<CloudTtsAudio> {
    if (engine.apiKey.trim() === '') throw new Error('Gemini API Key 不能为空');
    if (engine.model.trim() === '') throw new Error('Gemini TTS 模型不能为空');
    const directionParts: string[] = [];
    if (request.style.trim() !== '') { directionParts.push(request.style); }
    if (request.instructions.trim() !== '') { directionParts.push(request.instructions); }
    const directions = directionParts.join('\n');
    let prompt = 'Synthesize the following transcript as speech.\n';
    if (directions.trim() !== '') {
      prompt += '### DIRECTOR\'S NOTES\n' + directions + '\n';
    }
    prompt += '### TRANSCRIPT\n' + request.text;
    const textPart: Record<string, Object> = { 'text': prompt };
    const contentParts: Array<Record<string, Object>> = [textPart];
    const contentPart: Record<string, Object> = { 'parts': contentParts };
    const contents: Array<Record<string, Object>> = [contentPart];
    const prebuiltVoiceConfig: Record<string, Object> = { 'voiceName': request.voiceId };
    const voiceConfig: Record<string, Object> = { 'prebuiltVoiceConfig': prebuiltVoiceConfig };
    const speechConfig: Record<string, Object> = { 'voiceConfig': voiceConfig };
    const responseModalities: string[] = ['AUDIO'];
    const generationConfig: Record<string, Object> = {
      'responseModalities': responseModalities,
      'speechConfig': speechConfig,
    };
    const body: Record<string, Object> = {
      'contents': contents,
      'generationConfig': generationConfig,
    };
    const rawBaseUrl = engine.baseUrl.trim() === '' ? GeminiCloudTtsProvider.DEFAULT_BASE_URL : engine.baseUrl;
    const baseUrl = rawBaseUrl.replace(/\/+$/, '').replace(/\/openai$/, '');
    const model = engine.model.replace(/^models\//, '');
    const httpRequest: CloudTtsHttpRequest = {
      url: baseUrl + '/models/' + model + ':generateContent',
      method: 'POST',
      headers: { 'x-goog-api-key': engine.apiKey, 'Content-Type': 'application/json' },
      body: utf8Encode(JSON.stringify(body)),
    };
    const response = await requireCloudTtsHttpClient().newCall(httpRequest);
    requireCloudTtsSuccessful(response, 'Gemini TTS');
    const json = JSON.parse(utf8Decode(response.body)) as Record<string, Object>;
    const candidates = json['candidates'] as Array<Record<string, Object>> | undefined;
    const content = candidates !== undefined && candidates.length > 0 ? candidates[0]['content'] as Record<string, Object> | undefined : undefined;
    const parts = content !== undefined ? content['parts'] as Array<Record<string, Object>> | undefined : undefined;
    const inlineData = parts !== undefined && parts.length > 0 ? parts[0]['inlineData'] as Record<string, Object> | undefined : undefined;
    if (inlineData === undefined) {
      throw new Error('Gemini TTS 没有返回音频数据');
    }
    const data = inlineData['data'] as string;
    const bytes = decodeBase64(data);
    const mimeType = (typeof inlineData['mimeType'] === 'string' ? inlineData['mimeType'] as string : '').toLowerCase();
    if (GeminiCloudTtsProvider.ENCODED_AUDIO_TYPES.includes(mimeType)) {
      return new CloudTtsAudio(bytes, mimeType.substring(mimeType.indexOf('/') + 1));
    }
    return new CloudTtsAudio(pcm16MonoToWav(bytes, GeminiCloudTtsProvider.SAMPLE_RATE), 'wav', GeminiCloudTtsProvider.SAMPLE_RATE);
  }
}
