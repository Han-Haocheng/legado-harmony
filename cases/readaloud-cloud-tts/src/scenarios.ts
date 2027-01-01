// cases/readaloud-cloud-tts/src/scenarios.ts —— stages[1]：15 场景重放（逐厂商请求构造/响应解析 + 工具函数）。
import { mkdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = join(fileURLToPath(import.meta.url), '..');
const REPO = join(HERE, '..', '..', '..');
const TREE = join(HERE, '..', '.tmp', 'tree');

type Page = { text: string };
type Scenario = { scenario: string; pages: Page[] };

const ets = 'file://' + TREE + '/entry/src/main/ets';
const BASE = await import(ets + '/help/readaloud/cloud/CloudTtsProvider.ts');
const REG = await import(ets + '/help/readaloud/cloud/CloudTtsProviderRegistry.ts');
const MODELS = await import(ets + '/domain/model/readaloud/CloudTtsModels.ts');
const EMO = await import(ets + '/help/readaloud/cloud/CloudTtsEmotionMapper.ts');
const ROLE = await import(ets + '/help/readaloud/cloud/CloudTtsRoleInstructionMapper.ts');
const CHAR = await import(ets + '/help/readaloud/cloud/CharacterPerformanceInstructionBuilder.ts');
const RAT = await import(ets + '/domain/model/readaloud/ReadAloudSpeechModels.ts');
const OPENAI = await import(ets + '/help/readaloud/cloud/OpenAiCloudTtsProvider.ts');
const GEMINI = await import(ets + '/help/readaloud/cloud/GeminiCloudTtsProvider.ts');
const MIMO = await import(ets + '/help/readaloud/cloud/MimoCloudTtsProvider.ts');
const AZURE = await import(ets + '/help/readaloud/cloud/AzureSpeechCloudTtsProvider.ts');
const ALIBABA = await import(ets + '/help/readaloud/cloud/AlibabaCloudTtsProvider.ts');
const AWS = await import(ets + '/help/readaloud/cloud/AwsPollyCloudTtsProvider.ts');
const VOLC = await import(ets + '/help/readaloud/cloud/VolcengineCloudTtsProvider.ts');
const T = MODELS.CloudTtsProviderType;

function bytesOf(body: any): Uint8Array {
  return typeof body === 'string' ? new Uint8Array(Buffer.from(body, 'utf8')) : body;
}
function mkEngine(provider: string, fields: Record<string, any> = {}): any {
  return new MODELS.CloudTtsEngine(
    fields.id ?? 'e1', fields.name ?? '引擎', provider,
    fields.baseUrl ?? '', fields.apiKey ?? '', fields.secretKey ?? '', fields.region ?? '',
    fields.appId ?? '', fields.model ?? '', fields.optionsJson ?? '{}', true, 0, 0);
}
function mkRequest(text: string, voiceId: string, fields: Record<string, any> = {}): any {
  return new MODELS.CloudTtsSynthesisRequest(
    text, voiceId, fields.locale ?? '', fields.style ?? '', fields.role ?? '', fields.instructions ?? '',
    fields.speed ?? 1, fields.pitch ?? 1, fields.volume ?? 1, fields.format ?? 'mp3', fields.sampleRate ?? null);
}
const responses = new Map<string, { code: number; body: Uint8Array }>();
const httpLog: Array<{ url: string; method: string; headers: Record<string, string>; body: string | null }> = [];
const fakeClient = {
  async newCall(req: any): Promise<any> {
    httpLog.push({ url: req.url, method: req.method, headers: { ...req.headers },
      body: req.body ? Buffer.from(req.body).toString('utf8') : null });
    const hit = responses.get(req.url);
    if (hit === undefined) throw new Error('no fake response for ' + req.url);
    return { code: hit.code, body: hit.body, isSuccessful() { return hit.code >= 200 && hit.code < 300; } };
  },
};
BASE.installCloudTtsHttpClient(fakeClient);
function respond(url: string, body: any, code = 200): void {
  responses.set(url, { code, body: bytesOf(body) });
}
function reqPage(entry: { url: string; method: string; headers: Record<string, string>; body: string | null } | undefined): string {
  if (entry === undefined) return 'REQUEST <missing>';
  const headers: Record<string, string> = {};
  for (const k of Object.keys(entry.headers).sort()) headers[k] = entry.headers[k];
  return 'REQUEST ' + entry.method + ' ' + entry.url + '\nHEADERS ' + JSON.stringify(headers) + '\nBODY ' + (entry.body ?? '');
}
function audioPage(a: any): string {
  return 'AUDIO format=' + a.format + ';sampleRate=' + String(a.sampleRate) + ';bytes=' + Buffer.from(a.bytes).toString('hex');
}
function voiceLine(v: any): string {
  return [v.id, v.displayName, v.locale, v.gender, v.styles.join('/'), v.roles.join('/'), v.supportedModels.join('/'), String(v.sampleRate)].join('|');
}
function voicesPage(list: any[]): string {
  return 'VOICES ' + list.length + '\n' + list.map(voiceLine).join('\n');
}
function errText(e: any): string {
  return 'ERROR ' + (e instanceof Error ? e.message : String(e));
}
async function thrown(fn: () => Promise<any>): Promise<string> {
  try { await fn(); return 'ERROR <no-throw>'; } catch (e) { return errText(e); }
}
const RealDate = globalThis.Date;
function setFixedDate(): void {
  class FixedDate extends RealDate {
    constructor(...args: any[]) {
      if (args.length === 0) super('2026-01-02T03:04:05.000Z'); else super(...args);
    }
    static now(): number { return new RealDate('2026-01-02T03:04:05.000Z').getTime(); }
  }
  (globalThis as any).Date = FixedDate;
}
function restoreDate(): void { (globalThis as any).Date = RealDate; }
function maskReqid(body: string): { masked: string; valid: boolean } {
  try {
    const obj = JSON.parse(body);
    const reqid = obj?.request?.reqid;
    const valid = typeof reqid === 'string' && /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/.test(reqid);
    if (obj?.request) obj.request.reqid = '<uuid>';
    return { masked: JSON.stringify(obj), valid };
  } catch (e) { return { masked: body, valid: false }; }
}

async function main(): Promise<void> {
  const out: Scenario[] = [];
  const push = (scenario: string, pages: string[]): void => { out.push({ scenario, pages: pages.map((text) => ({ text })) }); };

  // 01 注册表/工具函数
  {
    const reg = new REG.CloudTtsProviderRegistry();
    const types = [T.OpenAiSpeech, T.GeminiTts, T.Mimo, T.AzureSpeech, T.AlibabaCloud, T.AwsPolly, T.Volcengine];
    const order = types.map((t) => reg.get(t).type).join(',');
    const emptyErr = await thrown(async () => new REG.CloudTtsProviderRegistry([]).get(T.Mimo));
    const unknownErr = await thrown(async () => reg.get('nope'));
    let httpErr = '';
    try {
      BASE.requireCloudTtsSuccessful({ code: 400, body: bytesOf('  detail  '), isSuccessful: () => false }, '测试');
    } catch (e) { httpErr = errText(e); }
    let httpErr2 = '';
    try {
      BASE.requireCloudTtsSuccessful({ code: 500, body: new Uint8Array(0), isSuccessful: () => false }, '测试');
    } catch (e) { httpErr2 = errText(e); }
    push('01 注册表与工具函数', [
      'REGISTRY ' + order + '|' + reg.get(T.Mimo).type,
      emptyErr,
      unknownErr,
      'XML ' + BASE.escapeXml('a&<> "\' b'),
      'WAV ' + Buffer.from(BASE.pcm16MonoToWav(new Uint8Array([1, 2, 3, 4]), 8000)).toString('hex'),
      'B64 ' + Buffer.from(BASE.decodeBase64('AQID /w==')).toString('hex') + '|' + Buffer.from(BASE.decodeBase64('AQID')).toString('hex'),
      httpErr,
      httpErr2,
    ]);
  }

  // 02 情绪/角色/角色表演映射
  {
    const pairs = [
      EMO.CloudTtsEmotionMapper.map(T.OpenAiSpeech, 'cheerful'),
      EMO.CloudTtsEmotionMapper.map(T.Mimo, 'cheerful'),
      EMO.CloudTtsEmotionMapper.map(T.AzureSpeech, 'sad'),
      EMO.CloudTtsEmotionMapper.map(T.AlibabaCloud, 'whispering'),
      EMO.CloudTtsEmotionMapper.map(T.AwsPolly, 'angry'),
      EMO.CloudTtsEmotionMapper.map(T.Volcengine, 'calm'),
      EMO.CloudTtsEmotionMapper.map(T.OpenAiSpeech, 'SURPRISED'),
      EMO.CloudTtsEmotionMapper.map(T.Mimo, 'weird'),
    ];
    const roles = [
      ROLE.CloudTtsRoleInstructionMapper.map(T.OpenAiSpeech, RAT.SpeechRoleType.Thought),
      ROLE.CloudTtsRoleInstructionMapper.map(T.AzureSpeech, RAT.SpeechRoleType.Thought),
      ROLE.CloudTtsRoleInstructionMapper.map(T.GeminiTts, RAT.SpeechRoleType.Character),
    ];
    const builder = new CHAR.CharacterPerformanceInstructionBuilder({ poolNameOrEmpty: (raw: string) => raw === '男青年' ? '男青年' : '' });
    const profile = new RAT.CharacterPerformanceProfile();
    profile.role = 'male_lead'; profile.voiceAgeBand = '男青年'; profile.personality = '沉稳\t可靠\u0007';
    push('02 情绪/角色/表演指令映射', [
      'EMOTION\n' + pairs.map((c: any) => c.style + '|' + c.instruction).join('\n'),
      'ROLE\n' + roles.join('\n'),
      'CHAR\n' + builder.build(T.OpenAiSpeech, profile) + '\n' + builder.build(T.AwsPolly, profile) + '|' + builder.build(T.Mimo, null),
    ]);
  }

  // 03 OpenAI 成功请求/响应 + voices
  {
    const engine = mkEngine(T.OpenAiSpeech, { apiKey: 'sk-test', model: 'gpt-4o-mini-tts' });
    const provider = new OPENAI.OpenAiCloudTtsProvider();
    const voices = await provider.fetchVoices(engine);
    respond('https://api.openai.com/v1/audio/speech', new Uint8Array([0, 1, 2, 255]));
    httpLog.length = 0;
    const audio = await provider.synthesize(engine, mkRequest('你好', 'nova', { style: '高兴', instructions: '要温柔', speed: 1.25, format: 'MP3' }));
    push('03 OpenAI 请求/响应与音色表', [
      voicesPage(voices),
      reqPage(httpLog[0]),
      audioPage(audio),
    ]);
  }

  // 04 OpenAI 分支与错误面
  {
    const provider = new OPENAI.OpenAiCloudTtsProvider();
    const engine = mkEngine(T.OpenAiSpeech, { apiKey: 'sk-x', model: 'tts-1' });
    respond('https://api.openai.com/v1/audio/speech', new Uint8Array([9, 8]));
    httpLog.length = 0;
    const audio = await provider.synthesize(engine, mkRequest('hi', 'voice_custom', { style: 'cheerful', instructions: 'soft', speed: 0.5, format: 'opus' }));
    const pages = [reqPage(httpLog[0]), audioPage(audio)];
    pages.push(await thrown(async () => new OPENAI.OpenAiCloudTtsProvider().synthesize(mkEngine(T.OpenAiSpeech, { model: 'x' }), mkRequest('a', 'v'))));
    pages.push(await thrown(async () => provider.synthesize(mkEngine(T.OpenAiSpeech, { apiKey: 'k', model: 'x' }), mkRequest('a', 'v', { speed: 4.5 }))));
    pages.push(await thrown(async () => provider.synthesize(mkEngine(T.OpenAiSpeech, { apiKey: 'k', model: 'x' }), mkRequest('a', 'v', { format: 'aiff' }))));
    respond('https://api.openai.com/v1/audio/speech', 'bad key', 400);
    pages.push(await thrown(async () => provider.synthesize(mkEngine(T.OpenAiSpeech, { apiKey: 'k', model: 'x' }), mkRequest('a', 'v'))));
    respond('https://api.openai.com/v1/audio/speech', new Uint8Array(0));
    pages.push(await thrown(async () => provider.synthesize(mkEngine(T.OpenAiSpeech, { apiKey: 'k', model: 'x' }), mkRequest('a', 'v'))));
    push('04 OpenAI 分支与错误面', pages);
  }

  // 05 Gemini 默认 URL + inlineData 透传
  {
    const engine = mkEngine(T.GeminiTts, { apiKey: 'gk', model: 'gemini-3.1-flash-tts-preview' });
    const provider = new GEMINI.GeminiCloudTtsProvider();
    const voices = await provider.fetchVoices(engine);
    const url = 'https://generativelanguage.googleapis.com/v1beta/models/gemini-3.1-flash-tts-preview:generateContent';
    respond(url, JSON.stringify({ candidates: [{ content: { parts: [{ inlineData: { data: 'AQMF/8A=', mimeType: 'audio/wav' } }] } }] }));
    httpLog.length = 0;
    const audio = await provider.synthesize(engine, mkRequest('你好世界', 'Kore', { style: '开心', instructions: '低语' }));
    push('05 Gemini 请求/响应与音色表', [
      voicesPage(voices),
      reqPage(httpLog[0]),
      audioPage(audio),
    ]);
  }

  // 06 Gemini PCM 包装 + 自定义 baseUrl + 错误面
  {
    const provider = new GEMINI.GeminiCloudTtsProvider();
    const engine = mkEngine(T.GeminiTts, { apiKey: 'gk', model: 'models/custom-model', baseUrl: 'https://proxy.example.com/v1beta/openai/' });
    const url = 'https://proxy.example.com/v1beta/models/custom-model:generateContent';
    respond(url, JSON.stringify({ candidates: [{ content: { parts: [{ inlineData: { data: 'AQIDBA==', mimeType: 'audio/L16;codecs=pcm' } }] } }] }));
    httpLog.length = 0;
    const audio = await provider.synthesize(engine, mkRequest('abc', 'Puck'));
    const pages = [reqPage(httpLog[0]), audioPage(audio)];
    respond(url, JSON.stringify({ candidates: [] }));
    pages.push(await thrown(async () => provider.synthesize(engine, mkRequest('abc', 'Puck'))));
    pages.push(await thrown(async () => provider.synthesize(mkEngine(T.GeminiTts, { apiKey: '', model: 'm' }), mkRequest('a', 'v'))));
    pages.push(await thrown(async () => provider.synthesize(mkEngine(T.GeminiTts, { apiKey: 'k', model: '' }), mkRequest('a', 'v'))));
    push('06 Gemini PCM 包装与错误面', pages);
  }

  // 07 Mimo SSE 解析 + 错误面
  {
    const engine = mkEngine(T.Mimo, { apiKey: 'mk', model: 'mimo-v2.5-tts' });
    const provider = new MIMO.MimoCloudTtsProvider();
    const voices = await provider.fetchVoices(engine);
    const url = 'https://api.xiaomimimo.com/v1/chat/completions';
    const sse = [
      'data: {"choices":[{"delta":{"audio":{"data":"AQID"}}}]}',
      'data: notjson',
      'data: {"choices":[{"delta":{"audio":{"data":" /w=="}}}]}',
      'data: [DONE]',
      'data: {"choices":[{"delta":{"audio":{"data":"AQ=="}}}]}',
    ].join('\n');
    respond(url, sse);
    httpLog.length = 0;
    const audio = await provider.synthesize(engine, mkRequest('你好', '冰糖', { style: '开心', instructions: '温柔一点' }));
    const pages = [voicesPage(voices), reqPage(httpLog[0]), audioPage(audio)];
    respond(url, 'data: [DONE]\n');
    pages.push(await thrown(async () => provider.synthesize(engine, mkRequest('你好', '冰糖'))));
    pages.push(await thrown(async () => provider.synthesize(mkEngine(T.Mimo, { model: 'm' }), mkRequest('a', 'v'))));
    pages.push(await thrown(async () => provider.synthesize(engine, mkRequest('  ', 'v'))));
    push('07 Mimo SSE 与音色表', pages);
  }

  // 08 Azure 音色表解析
  {
    const engine = mkEngine(T.AzureSpeech, { apiKey: 'ak', region: 'eastasia' });
    const provider = new AZURE.AzureSpeechCloudTtsProvider();
    const voicesJson = [
      { ShortName: 'zh-CN-XiaoxiaoNeural', LocalName: '晓晓', Locale: 'zh-CN', Gender: 'Female', StyleList: ['cheerful', 'sad'], RolePlayList: ['Girl'], SampleRateHertz: '24000' },
      { ShortName: 'en-US-GuyNeural', LocalName: '', DisplayName: 'Guy', Locale: 'en-US', Gender: 'Male', SampleRateHertz: '48000' },
    ];
    const url = 'https://eastasia.tts.speech.microsoft.com/cognitiveservices/voices/list';
    respond(url, JSON.stringify(voicesJson));
    httpLog.length = 0;
    const voices = await provider.fetchVoices(engine);
    const pages = [voicesPage(voices), reqPage(httpLog[0])];
    pages.push(await thrown(async () => provider.fetchVoices(mkEngine(T.AzureSpeech, { apiKey: ' ', region: 'eastasia' }))));
    push('08 Azure 音色表解析', pages);
  }

  // 09 Azure SSML 合成（风格/角色/转义/格式）+ 错误面
  {
    const engine = mkEngine(T.AzureSpeech, { apiKey: 'ak', region: 'eastasia' });
    const provider = new AZURE.AzureSpeechCloudTtsProvider();
    const url = 'https://eastasia.tts.speech.microsoft.com/cognitiveservices/v1';
    respond(url, new Uint8Array([9, 8, 7]));
    httpLog.length = 0;
    const audio1 = await provider.synthesize(engine, mkRequest('a&b<c> "d" \'e\'', 'zh-CN-XiaoxiaoNeural', { style: 'cheerful', role: 'Girl', speed: 1.25, pitch: 1.1, volume: 0.8, format: 'wav' }));
    const audio2 = await provider.synthesize(engine, mkRequest('hi', 'X', { locale: 'en-US', format: 'OGG' }));
    const pages = [reqPage(httpLog[0]), audioPage(audio1), reqPage(httpLog[1]), audioPage(audio2)];
    pages.push(await thrown(async () => provider.synthesize(engine, mkRequest('hi', '  '))));
    pages.push(await thrown(async () => provider.synthesize(mkEngine(T.AzureSpeech, { apiKey: 'ak', region: '' }), mkRequest('hi', 'v'))));
    push('09 Azure SSML 与错误面', pages);
  }

  // 10 Alibaba SSE PCM 合成
  {
    const engine = mkEngine(T.AlibabaCloud, { apiKey: 'bk', model: 'qwen3-tts-instruct-flash' });
    const provider = new ALIBABA.AlibabaCloudTtsProvider();
    const voices = await provider.fetchVoices(engine);
    const url = 'https://dashscope.aliyuncs.com/api/v1/services/aigc/multimodal-generation/generation';
    const sse = [
      'data: {"output":{"audio":{"data":"AQID"}}}',
      'data: invalid',
      'data: {"output":{"audio":{"data":"BAU="}}}',
    ].join('\n');
    respond(url, sse);
    httpLog.length = 0;
    const audio = await provider.synthesize(engine, mkRequest('你好', 'Cherry', { style: '开心', instructions: '慢一点', format: 'wav' }));
    push('10 Alibaba SSE PCM 合成', [voicesPage(voices), reqPage(httpLog[0]), audioPage(audio)]);
  }

  // 11 Alibaba URL 回退下载 + 错误面
  {
    const provider = new ALIBABA.AlibabaCloudTtsProvider();
    const engine = mkEngine(T.AlibabaCloud, { apiKey: 'bk', model: 'qwen3-tts-flash' });
    const url = 'https://dashscope.aliyuncs.com/api/v1/services/aigc/multimodal-generation/generation';
    const audioUrl = 'https://cdn.example.com/a.mp3';
    respond(url, 'data: {"output":{"audio":{"url":"' + audioUrl + '"}}}\n');
    respond(audioUrl, new Uint8Array([7, 7, 7, 7]));
    httpLog.length = 0;
    const audio = await provider.synthesize(engine, mkRequest('你好', 'Cherry', { locale: 'zh-CN' }));
    const pages = [reqPage(httpLog[0]), reqPage(httpLog[1]), audioPage(audio)];
    respond(url, 'data: {}\n');
    pages.push(await thrown(async () => provider.synthesize(engine, mkRequest('你好', 'Cherry'))));
    pages.push(await thrown(async () => provider.synthesize(mkEngine(T.AlibabaCloud, { apiKey: '', model: 'm' }), mkRequest('a', 'v'))));
    pages.push(await thrown(async () => provider.synthesize(engine, mkRequest('a', 'v', { format: 'wav' }))));
    respond(url, 'down', 502);
    pages.push(await thrown(async () => provider.synthesize(engine, mkRequest('a', 'v'))));
    push('11 Alibaba URL 回退与错误面', pages);
  }

  // 12 AWS Polly 音色分页 + 签名 GET
  {
    setFixedDate();
    try {
      const engine = mkEngine(T.AwsPolly, { apiKey: 'AKID', secretKey: 'SECRET', region: 'us-east-1' });
      const provider = new AWS.AwsPollyCloudTtsProvider();
      const url1 = 'https://polly.us-east-1.amazonaws.com/v1/voices?Engine=neural&IncludeAdditionalLanguageCodes=yes';
      const url2 = 'https://polly.us-east-1.amazonaws.com/v1/voices?Engine=neural&IncludeAdditionalLanguageCodes=yes&NextToken=tok%2B1%2F2%3D3';
      respond(url1, JSON.stringify({ Voices: [
        { Id: 'Joanna', Name: 'Joanna', LanguageCode: 'en-US', Gender: 'Female', SupportedEngines: ['neural', 'generative'] },
        { Id: 'Zhiyu', Name: 'Zhiyu', LanguageCode: 'cmn-CN', Gender: 'Female' },
      ], NextToken: 'tok+1/2=3' }));
      respond(url2, JSON.stringify({ Voices: [
        { Id: 'Joanna', Name: 'Joanna Dup', LanguageCode: 'en-US', Gender: 'Female', SupportedEngines: ['neural'] },
        { Id: 'Kendra', LanguageCode: 'en-US', Gender: 'Female' },
      ] }));
      httpLog.length = 0;
      const voices = await provider.fetchVoices(engine);
      push('12 AWS Polly 音色分页与签名 GET', [
        voicesPage(voices),
        reqPage(httpLog[0]),
        reqPage(httpLog[1]),
      ]);
    } finally { restoreDate(); }
  }

  // 13 AWS Polly 合成 PCM→WAV / mp3 + 错误面
  {
    setFixedDate();
    try {
      const provider = new AWS.AwsPollyCloudTtsProvider();
      const engine = mkEngine(T.AwsPolly, { apiKey: 'AKID', secretKey: 'SECRET', region: 'us-east-1', model: 'neural' });
      const url = 'https://polly.us-east-1.amazonaws.com/v1/speech';
      respond(url, new Uint8Array([1, 2, 3, 4]));
      httpLog.length = 0;
      const audio1 = await provider.synthesize(engine, mkRequest('你好', 'Zhiyu', { locale: 'cmn-CN', format: 'wav', sampleRate: 16000 }));
      const audio2 = await provider.synthesize(engine, mkRequest('abc', 'Joanna', { format: 'mp3' }));
      const pages = [reqPage(httpLog[0]), audioPage(audio1), reqPage(httpLog[1]), audioPage(audio2)];
      pages.push(await thrown(async () => provider.synthesize(engine, mkRequest('a', 'v', { format: 'wavx' }))));
      pages.push(await thrown(async () => provider.synthesize(engine, mkRequest(' ', 'v'))));
      pages.push(await thrown(async () => provider.synthesize(mkEngine(T.AwsPolly, { apiKey: 'k', secretKey: '', region: 'us-east-1' }), mkRequest('a', 'v'))));
      respond(url, 'boom', 500);
      pages.push(await thrown(async () => provider.synthesize(engine, mkRequest('a', 'v'))));
      push('13 AWS Polly 合成与错误面', pages);
    } finally { restoreDate(); }
  }

  // 14 Volcengine 请求/响应（optionsJson 覆盖 + reqid 形态）
  {
    const engine = mkEngine(T.Volcengine, { appId: 'app1', apiKey: 'tok', optionsJson: '{"cluster":"volcano_custom","uid":"u1"}' });
    const provider = new VOLC.VolcengineCloudTtsProvider();
    const voices = await provider.fetchVoices(engine);
    const url = 'https://openspeech.bytedance.com/api/v1/tts';
    respond(url, JSON.stringify({ code: 3000, message: 'ok', data: 'AQIDBA==' }));
    httpLog.length = 0;
    const audio = await provider.synthesize(engine, mkRequest('你好', 'BV001_streaming', { style: 'happy', speed: 1.2, pitch: 0.9, volume: 1.1, format: 'mp3' }));
    const masked = maskReqid(httpLog[0]?.body ?? '');
    const reqView = httpLog[0] === undefined ? undefined : { ...httpLog[0], body: masked.masked };
    push('14 Volcengine 请求/响应', [voicesPage(voices), reqPage(reqView), 'REQID valid=' + masked.valid, audioPage(audio)]);
  }

  // 15 Volcengine options 回退 + 校验/响应错误面
  {
    const provider = new VOLC.VolcengineCloudTtsProvider();
    const url = 'https://openspeech.bytedance.com/api/v1/tts';
    const engine = mkEngine(T.Volcengine, { appId: 'app1', apiKey: 'tok', optionsJson: '{bad' });
    respond(url, JSON.stringify({ code: 0, message: 'ok', data: 'BQ==' }));
    httpLog.length = 0;
    const audio = await provider.synthesize(engine, mkRequest('abc', 'BV002_streaming', { format: 'ogg_opus' }));
    const masked = maskReqid(httpLog[0]?.body ?? '');
    const reqView = httpLog[0] === undefined ? undefined : { ...httpLog[0], body: masked.masked };
    const pages = [reqPage(reqView), 'REQID valid=' + masked.valid, audioPage(audio)];
    pages.push(await thrown(async () => provider.synthesize(mkEngine(T.Volcengine, { appId: '', apiKey: 'k' }), mkRequest('a', 'v'))));
    pages.push(await thrown(async () => provider.synthesize(mkEngine(T.Volcengine, { appId: 'a', apiKey: 'k' }), mkRequest('a', 'v', { speed: 3.5 }))));
    pages.push(await thrown(async () => provider.synthesize(mkEngine(T.Volcengine, { appId: 'a', apiKey: 'k' }), mkRequest('a', 'v', { pitch: 0.05 }))));
    pages.push(await thrown(async () => provider.synthesize(mkEngine(T.Volcengine, { appId: 'a', apiKey: 'k' }), mkRequest('a', 'v', { volume: 4 }))));
    pages.push(await thrown(async () => provider.synthesize(mkEngine(T.Volcengine, { appId: 'a', apiKey: 'k' }), mkRequest('a', 'v', { format: 'aac' }))));
    respond(url, JSON.stringify({ code: 40000, message: 'bad', data: '' }));
    pages.push(await thrown(async () => provider.synthesize(mkEngine(T.Volcengine, { appId: 'a', apiKey: 'k' }), mkRequest('a', 'v'))));
    respond(url, JSON.stringify({ code: 0, message: 'ok', data: '' }));
    pages.push(await thrown(async () => provider.synthesize(mkEngine(T.Volcengine, { appId: 'a', apiKey: 'k' }), mkRequest('a', 'v'))));
    push('15 Volcengine 回退与错误面', pages);
  }

  const target = join(REPO, 'out', 'case', 'readaloud-cloud-tts', 'actual.json');
  mkdirSync(join(REPO, 'out', 'case', 'readaloud-cloud-tts'), { recursive: true });
  writeFileSync(target, JSON.stringify(out, null, 2) + '\n');
  process.stdout.write(JSON.stringify({ ok: true, scenarios: out.length, pages: out.reduce((n, s) => n + s.pages.length, 0), target }) + '\n');
}

await main();
