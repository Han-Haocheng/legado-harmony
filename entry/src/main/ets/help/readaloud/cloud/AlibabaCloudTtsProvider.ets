import { CloudTtsAudio, CloudTtsEngine, CloudTtsProviderType, CloudTtsSynthesisRequest, CloudTtsVoiceDescriptor } from '../../../domain/model/readaloud/CloudTtsModels';
import { CloudTtsHttpRequest, CloudTtsProvider, decodeBase64, pcm16MonoToWav, requireCloudTtsHttpClient, requireCloudTtsSuccessful, utf8Decode, utf8Encode } from './CloudTtsProvider';

/**
 * AlibabaCloudTtsProvider —— 上游 help/readaloud/playback/AlibabaCloudTtsProvider.kt（95 行）逐项复刻。
 * 阿里云百炼 DashScope 多模态生成：SSE 分片音频（base64 PCM）或音频 URL 回退下载。
 */
export class AlibabaCloudTtsProvider implements CloudTtsProvider {
  readonly type: string = CloudTtsProviderType.AlibabaCloud;

  private static readonly DEFAULT_ENDPOINT: string = 'https://dashscope.aliyuncs.com/api/v1';
  private static readonly SAMPLE_RATE: number = 24000;
  private static readonly BUILT_IN_VOICES: CloudTtsVoiceDescriptor[] = [
    new CloudTtsVoiceDescriptor('Cherry', 'Cherry', 'Chinese', 'Female', [], [], [], 24000),
    new CloudTtsVoiceDescriptor('Serena', 'Serena', 'Chinese', 'Female', [], [], [], 24000),
    new CloudTtsVoiceDescriptor('Ethan', 'Ethan', 'Chinese', 'Male', [], [], [], 24000),
    new CloudTtsVoiceDescriptor('Chelsie', 'Chelsie', 'English', 'Female', [], [], [], 24000),
  ];

  async fetchVoices(engine: CloudTtsEngine): Promise<CloudTtsVoiceDescriptor[]> {
    return AlibabaCloudTtsProvider.BUILT_IN_VOICES;
  }

  async synthesize(engine: CloudTtsEngine, request: CloudTtsSynthesisRequest): Promise<CloudTtsAudio> {
    if (engine.apiKey.trim() === '') throw new Error('阿里云百炼 API Key 不能为空');
    if (engine.model.trim() === '') throw new Error('阿里云 TTS 模型不能为空');
    if (request.text.trim() === '') throw new Error('朗读文本不能为空');
    const input: Record<string, Object> = {
      'text': request.text,
      'voice': request.voiceId,
      'language_type': request.locale.trim() !== '' ? request.locale : 'Auto',
    };
    const instructionParts: string[] = [];
    if (request.style.trim() !== '') { instructionParts.push(request.style); }
    if (request.instructions.trim() !== '') { instructionParts.push(request.instructions); }
    const instructions = instructionParts.join('；');
    if (instructions.trim() !== '' && engine.model.toLowerCase().includes('instruct')) {
      input['instructions'] = instructions;
    }
    const body: Record<string, Object> = {
      'model': engine.model,
      'input': input,
    };
    const rawBase = engine.baseUrl.trim() !== '' ? engine.baseUrl : AlibabaCloudTtsProvider.DEFAULT_ENDPOINT;
    const base = rawBase.replace(/\/+$/, '');
    const endpoint = base.endsWith('/generation') ? base : base + '/services/aigc/multimodal-generation/generation';
    const httpRequest: CloudTtsHttpRequest = {
      url: endpoint,
      method: 'POST',
      headers: {
        'Authorization': 'Bearer ' + engine.apiKey,
        'X-DashScope-SSE': 'enable',
        'Content-Type': 'application/json',
      },
      body: utf8Encode(JSON.stringify(body)),
    };
    const response = await requireCloudTtsHttpClient().newCall(httpRequest);
    requireCloudTtsSuccessful(response, '阿里云百炼 TTS');
    const pcm: number[] = [];
    let audioUrl = '';
    const lines = utf8Decode(response.body).split('\n');
    for (const rawLine of lines) {
      const line = rawLine.trim();
      if (!line.startsWith('data:')) continue;
      let json: Record<string, Object>;
      try {
        const parsed = JSON.parse(line.substring('data:'.length).trim()) as Object;
        if (parsed === null || typeof parsed !== 'object' || Array.isArray(parsed)) continue;
        json = parsed as Record<string, Object>;
      } catch (error) {
        continue;
      }
      const output = json['output'] as Record<string, Object> | undefined;
      const audio = output !== undefined && output !== null ? output['audio'] as Record<string, Object> | undefined : undefined;
      const data = audio !== undefined && audio !== null && typeof audio['data'] === 'string' ? audio['data'] as string : '';
      if (data.trim() !== '') {
        const decoded = decodeBase64(data);
        for (const byte of decoded) { pcm.push(byte); }
      }
      const url = audio !== undefined && audio !== null && typeof audio['url'] === 'string' ? audio['url'] as string : '';
      if (url.trim() !== '') { audioUrl = url; }
    }
    const pcmBytes = new Uint8Array(pcm);
    let bytes: Uint8Array;
    if (pcmBytes.length > 0) {
      bytes = pcmBytes;
    } else if (audioUrl.trim() !== '') {
      bytes = await this.downloadAudio(audioUrl);
    } else {
      throw new Error('阿里云百炼 TTS 没有返回音频数据');
    }
    if (pcmBytes.length > 0) {
      return new CloudTtsAudio(pcm16MonoToWav(bytes, AlibabaCloudTtsProvider.SAMPLE_RATE), 'wav', AlibabaCloudTtsProvider.SAMPLE_RATE);
    }
    return new CloudTtsAudio(bytes, request.format, AlibabaCloudTtsProvider.SAMPLE_RATE);
  }

  private async downloadAudio(url: string): Promise<Uint8Array> {
    const httpRequest: CloudTtsHttpRequest = { url: url, method: 'GET', headers: {}, body: null };
    const response = await requireCloudTtsHttpClient().newCall(httpRequest);
    requireCloudTtsSuccessful(response, '阿里云百炼音频下载');
    return response.body;
  }
}
