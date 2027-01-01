// cases/readaloud-cloud-tts-synth/src/scenarios.ts —— stages[1]：10 场景重放（CloudTtsAudioSynthesizer 编排层）。
import { mkdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = join(fileURLToPath(import.meta.url), '..');
const REPO = join(HERE, '..', '..', '..');
const TREE = join(HERE, '..', '.tmp', 'tree');

type Page = { text: string };
type Scenario = { scenario: string; pages: Page[] };

const ets = 'file://' + TREE + '/entry/src/main/ets';
const SYNTH = await import(ets + '/help/readaloud/cloud/CloudTtsAudioSynthesizer.ts');
const BASE = await import(ets + '/help/readaloud/cloud/CloudTtsProvider.ts');
const MODELS = await import(ets + '/domain/model/readaloud/CloudTtsModels.ts');
const RAT = await import(ets + '/domain/model/readaloud/ReadAloudSpeechModels.ts');
const FILEIO = await import(ets + '/stubs/KitCoreFile.ts');
const T = MODELS.CloudTtsProviderType;

function bytesOf(body: any): Uint8Array {
  return typeof body === 'string' ? new Uint8Array(Buffer.from(body, 'utf8')) : body;
}
function mkEngine(provider: string, fields: Record<string, any> = {}): any {
  return new MODELS.CloudTtsEngine(
    fields.id ?? 'e1', fields.name ?? '引擎', provider,
    fields.baseUrl ?? '', fields.apiKey ?? '', fields.secretKey ?? '', fields.region ?? '',
    fields.appId ?? '', fields.model ?? '', fields.optionsJson ?? '{}', fields.enabled ?? true, 0, 0);
}
function mkVoice(engineId: string, fields: Record<string, any> = {}): any {
  const v = new RAT.ReadAloudVoice();
  v.id = fields.id ?? 'v1';
  v.engineType = RAT.ReadAloudVoice.ENGINE_CLOUD;
  v.engineId = engineId;
  v.speakerId = fields.speakerId ?? 'nova';
  v.displayName = fields.displayName ?? 'Nova';
  v.traitsJson = fields.traitsJson ?? '[]';
  v.emotionCatalogJson = fields.emotionCatalogJson ?? '[]';
  return v;
}
function mkRequest(text: string, voiceId: string, fields: Record<string, any> = {}): any {
  return new MODELS.CloudTtsSynthesisRequest(
    text, voiceId, fields.locale ?? '', fields.style ?? '', fields.role ?? '', fields.instructions ?? '',
    fields.speed ?? 1, fields.pitch ?? 1, fields.volume ?? 1, fields.format ?? 'mp3', fields.sampleRate ?? null);
}
function mkProfile(role: string, personality: string): any {
  const profile = new RAT.CharacterPerformanceProfile();
  profile.characterId = 'c1';
  profile.role = role;
  profile.voiceAgeBand = 'young_adult';
  profile.personality = personality;
  return profile;
}

const engines = new Map<string, any>();
const fakeGateway = {
  async observeAll(): Promise<any[]> { return [...engines.values()]; },
  async getAll(): Promise<any[]> { return [...engines.values()]; },
  async get(id: string): Promise<any> { return engines.get(id) ?? null; },
  async upsert(engine: any): Promise<void> { engines.set(engine.id, engine); },
  async delete(engine: any): Promise<void> { engines.delete(engine.id); },
};
const poolNames = {
  poolNameOrEmpty(raw: string | null): string {
    if (raw === 'young_adult') return '男青年';
    return '';
  },
};
const synth = new SYNTH.CloudTtsAudioSynthesizer(fakeGateway, poolNames);
const synthDefaultPort = new SYNTH.CloudTtsAudioSynthesizer(fakeGateway);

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
function fileInfo(path: string): string {
  const bytes = FILEIO.fileTable.get(path);
  if (bytes === undefined) return 'FILE ' + path + ' exists=false';
  return 'FILE ' + path + ' bytes=' + Buffer.from(bytes).toString('hex') + ' len=' + bytes.length;
}
function errText(e: any): string {
  return 'ERROR ' + (e instanceof Error ? e.message : String(e));
}
async function thrown(fn: () => Promise<any>): Promise<string> {
  try { await fn(); return 'ERROR <no-throw>'; } catch (e) { return errText(e); }
}
function resetAll(): void {
  engines.clear();
  responses.clear();
  httpLog.length = 0;
  FILEIO.fileTable.clear();
  FILEIO.dirTable.clear();
}
function baseEngines(): void {
  engines.set('openai1', mkEngine(T.OpenAiSpeech, { id: 'openai1', apiKey: 'sk-test', model: 'gpt-4o-mini-tts' }));
  engines.set('azure1', mkEngine(T.AzureSpeech, { id: 'azure1', apiKey: 'ak', region: 'eastasia' }));
  engines.set('mimo1', mkEngine(T.Mimo, { id: 'mimo1', apiKey: 'mk', model: 'mimo-v2.5-tts' }));
  engines.set('off1', mkEngine(T.OpenAiSpeech, { id: 'off1', apiKey: 'sk-test', model: 'gpt-4o-mini-tts', enabled: false }));
  engines.set('bad1', mkEngine('nope', { id: 'bad1', apiKey: 'sk-test', model: 'gpt-4o-mini-tts' }));
  engines.set('nokey1', mkEngine(T.OpenAiSpeech, { id: 'nokey1', apiKey: '', model: 'gpt-4o-mini-tts' }));
}

const OPENAI_URL = 'https://api.openai.com/v1/audio/speech';
const AZURE_URL = 'https://eastasia.tts.speech.microsoft.com/cognitiveservices/v1';
const MIMO_URL = 'https://api.xiaomimimo.com/v1/chat/completions';
const AZURE_VOICES_URL = 'https://eastasia.tts.speech.microsoft.com/cognitiveservices/voices/list';

async function main(): Promise<void> {
  const out: Scenario[] = [];
  const push = (scenario: string, pages: string[]): void => { out.push({ scenario, pages: pages.map((text) => ({ text })) }); };

  // 01 fetchVoices 校验与双签名
  {
    resetAll(); baseEngines();
    const openaiVoices = await synth.fetchVoices('openai1');
    const pages: string[] = [
      'VOICES ' + openaiVoices.length + ' first=' + openaiVoices[0].id + ' last=' + openaiVoices[12].id,
      await thrown(async () => synth.fetchVoices('missing')),
      await thrown(async () => synth.fetchVoices('off1')),
    ];
    const direct = await synth.fetchVoices(engines.get('off1'));
    pages.push('DIRECT disabled=' + direct.length);
    pages.push(await thrown(async () => synth.fetchVoices(engines.get('bad1'))));
    pages.push(await thrown(async () => synth.fetchVoices('bad1')));
    respond(AZURE_VOICES_URL, JSON.stringify([
      { ShortName: 'zh-CN-XiaoxiaoNeural', LocalName: '晓晓', Locale: 'zh-CN', Gender: 'Female' },
    ]));
    const azureVoices = await synth.fetchVoices('azure1');
    pages.push('AZURE ' + azureVoices.length + ' ' + azureVoices[0].id + '|' + azureVoices[0].displayName);
    pages.push('AZURE_REQ ' + httpLog[0].method + ' ' + httpLog[0].url + ' key=' + httpLog[0].headers['Ocp-Apim-Subscription-Key']);
    push('01 fetchVoices 校验与双签名', pages);
  }

  // 02 synthesize(engine, request, output) 直通与落盘
  {
    resetAll(); baseEngines();
    const engine = engines.get('openai1');
    respond(OPENAI_URL, new Uint8Array([1, 2, 3, 4]));
    const ok1 = await synth.synthesize(engine,
      mkRequest('你好', 'nova', { speed: 1.25, format: 'mp3', instructions: 'hi' }), 'mem/b8/direct.mp3');
    const pages: string[] = [reqPage(httpLog[0]), 'RET ' + ok1, fileInfo('mem/b8/direct.mp3'), 'DIR mem/b8=' + FILEIO.dirTable.has('mem/b8')];
    respond(OPENAI_URL, new Uint8Array([9, 9]));
    const ok2 = await synth.synthesize(engine, mkRequest('覆盖', 'alloy'), 'mem/b8/direct.mp3');
    pages.push(reqPage(httpLog[1]));
    pages.push('RET2 ' + ok2);
    pages.push(fileInfo('mem/b8/direct.mp3'));
    const ok3 = await synth.synthesize(engine, mkRequest('根', 'echo'), 'plain.mp3');
    pages.push('RET3 ' + ok3);
    pages.push(fileInfo('plain.mp3'));
    push('02 synthesize(engine/request/output) 直通与落盘', pages);
  }

  // 03 synthesize(voice) 默认配置全链路（OpenAI，traitsJson/emotionCatalogJson 都是 []）
  {
    resetAll(); baseEngines();
    respond(OPENAI_URL, new Uint8Array([7, 7, 7]));
    const voice = mkVoice('openai1', { speakerId: 'nova' });
    const ok = await synth.synthesize(voice, '你好', 'mem/b8/voice-default.mp3');
    push('03 voice 默认配置全链路（OpenAI）', [
      reqPage(httpLog[0]),
      'RET ' + ok,
      fileInfo('mem/b8/voice-default.mp3'),
    ]);
  }

  // 04 引擎缺失/停用短路（无 HTTP、不落盘）
  {
    resetAll(); baseEngines();
    const r1 = await synth.synthesize(mkVoice('missing'), '你好', 'mem/b8/none.mp3');
    const r2 = await synth.synthesize(mkVoice('off1'), '你好', 'mem/b8/off.mp3');
    push('04 引擎缺失/停用短路', [
      'RET missing=' + r1 + ' disabled=' + r2,
      'HTTP ' + httpLog.length,
      fileInfo('mem/b8/none.mp3'),
      fileInfo('mem/b8/off.mp3'),
    ]);
  }

  // 05 Azure 全配置字段透传（locale/style/role/instructions 不在 Azure 输出，prosody/format 在）
  {
    resetAll(); baseEngines();
    respond(AZURE_URL, new Uint8Array([9, 8, 7]));
    const traits = JSON.stringify({ locale: 'zh-CN', style: 'general', role: 'Girl', instructions: '温柔一点',
      automaticEmotion: false, characterPersonality: false, thoughtPerformance: false,
      speed: 1.25, pitch: 1.1, volume: 0.9, format: 'wav', sampleRate: 24000 });
    const voice = mkVoice('azure1', { speakerId: 'zh-CN-XiaoxiaoNeural', traitsJson: traits });
    const ok = await synth.synthesize(voice, 'a&b', 'mem/b8/azure.wav');
    push('05 Azure 全配置字段透传', [reqPage(httpLog[0]), 'RET ' + ok, fileInfo('mem/b8/azure.wav')]);
  }

  // 06 OpenAI 指令拼接（配置 -> 角色表演 -> 心声 -> 情绪）
  {
    resetAll(); baseEngines();
    respond(OPENAI_URL, new Uint8Array([1]));
    const traits = JSON.stringify({ instructions: '自定义指令', characterPersonality: true, thoughtPerformance: true, automaticEmotion: true });
    const voice = mkVoice('openai1', { speakerId: 'nova', traitsJson: traits, emotionCatalogJson: '["cheerful","sad"]' });
    const profile = mkProfile('male_lead', '沉稳 可靠');
    const ok = await synth.synthesize(voice, '你好', 'mem/b8/instr.mp3', 'cheerful', profile, RAT.SpeechRoleType.Thought);
    push('06 OpenAI 指令拼接', [reqPage(httpLog[0]), 'RET ' + ok, fileInfo('mem/b8/instr.mp3')]);
  }

  // 07 情绪 style 命中/开关/回落（Azure + Mimo）
  {
    resetAll(); baseEngines();
    const pages: string[] = [];
    respond(AZURE_URL, new Uint8Array([5]));
    const vA = mkVoice('azure1', { speakerId: 'zh-CN-XiaoxiaoNeural',
      traitsJson: JSON.stringify({ style: 'base-style', role: 'Girl', automaticEmotion: true, thoughtPerformance: false, characterPersonality: false, format: 'mp3' }),
      emotionCatalogJson: '["cheerful","sad"]' });
    const rA = await synth.synthesize(vA, '你好', 'mem/b8/emo-a.mp3', 'cheerful');
    pages.push('RET_A ' + rA);
    pages.push(reqPage(httpLog[0]));
    const vB = mkVoice('azure1', { speakerId: 'zh-CN-XiaoxiaoNeural',
      traitsJson: JSON.stringify({ style: 'base-style', automaticEmotion: false, format: 'mp3' }),
      emotionCatalogJson: '["cheerful"]' });
    httpLog.length = 0;
    const rB = await synth.synthesize(vB, '你好', 'mem/b8/emo-b.mp3', 'cheerful');
    pages.push('RET_B ' + rB);
    pages.push(reqPage(httpLog[0]));
    const vC = mkVoice('azure1', { speakerId: 'zh-CN-XiaoxiaoNeural',
      traitsJson: JSON.stringify({ automaticEmotion: true, format: 'mp3' }),
      emotionCatalogJson: '[]' });
    httpLog.length = 0;
    const rC = await synth.synthesize(vC, '你好', 'mem/b8/emo-c.mp3', 'cheerful');
    pages.push('RET_C ' + rC);
    pages.push(reqPage(httpLog[0]));
    respond(MIMO_URL, 'data: {"choices":[{"delta":{"audio":{"data":"AQID"}}}]}\ndata: [DONE]\n');
    httpLog.length = 0;
    const vD = mkVoice('mimo1', { speakerId: '冰糖',
      traitsJson: JSON.stringify({ automaticEmotion: true, thoughtPerformance: false, characterPersonality: false, format: 'wav' }),
      emotionCatalogJson: '["开心","平静"]' });
    const rD = await synth.synthesize(vD, '你好', 'mem/b8/emo-d.wav', 'cheerful');
    pages.push('RET_D ' + rD);
    pages.push(reqPage(httpLog[0]));
    pages.push(fileInfo('mem/b8/emo-d.wav'));
    push('07 情绪 style 命中/开关/回落', pages);
  }

  // 08 默认 VoicePoolNamesPort 与空档案
  {
    resetAll(); baseEngines();
    const pages: string[] = [];
    respond(OPENAI_URL, new Uint8Array([3]));
    const traits = JSON.stringify({ characterPersonality: true, automaticEmotion: false, thoughtPerformance: false });
    const v1 = mkVoice('openai1', { speakerId: 'nova', traitsJson: traits });
    const r1 = await synthDefaultPort.synthesize(v1, '你好', 'mem/b8/pool-default.mp3', '', mkProfile('male_lead', ''));
    pages.push('RET1 ' + r1);
    pages.push(reqPage(httpLog[0]));
    httpLog.length = 0;
    const v2 = mkVoice('openai1', { speakerId: 'nova', traitsJson: traits });
    const r2 = await synthDefaultPort.synthesize(v2, '你好', 'mem/b8/pool-null.mp3', '', null);
    pages.push('RET2 ' + r2);
    pages.push(reqPage(httpLog[0]));
    push('08 默认 VoicePoolNamesPort 与空档案', pages);
  }

  // 09 非法 JSON 回退 + 空白 instructions 过滤 + 未知情绪
  {
    resetAll(); baseEngines();
    const pages: string[] = [];
    respond(OPENAI_URL, new Uint8Array([4]));
    const vA = mkVoice('openai1', { speakerId: 'nova', traitsJson: '{bad' });
    const rA = await synth.synthesize(vA, 'hi', 'mem/b8/fallback-a.mp3', 'cheerful');
    pages.push('RET_A ' + rA);
    pages.push(reqPage(httpLog[0]));
    httpLog.length = 0;
    const vB = mkVoice('openai1', { speakerId: 'nova', traitsJson: JSON.stringify({ instructions: '   ', automaticEmotion: true }) });
    const rB = await synth.synthesize(vB, 'hi', 'mem/b8/fallback-b.mp3', 'cheerful');
    pages.push('RET_B ' + rB);
    pages.push(reqPage(httpLog[0]));
    httpLog.length = 0;
    const vC = mkVoice('azure1', { speakerId: 'zh-CN-XiaoxiaoNeural',
      traitsJson: JSON.stringify({ style: 'base-style', format: 'mp3' }), emotionCatalogJson: '{bad' });
    respond(AZURE_URL, new Uint8Array([6]));
    const rC = await synth.synthesize(vC, 'hi', 'mem/b8/fallback-c.mp3', 'cheerful');
    pages.push('RET_C ' + rC);
    pages.push(reqPage(httpLog[0]));
    httpLog.length = 0;
    const vD = mkVoice('openai1', { speakerId: 'nova', traitsJson: 'null' });
    const rD = await synth.synthesize(vD, 'hi', 'mem/b8/fallback-d.mp3', 'xyz');
    pages.push('RET_D ' + rD);
    pages.push(reqPage(httpLog[0]));
    push('09 非法 JSON 回退与空白过滤', pages);
  }

  // 10 错误传播面
  {
    resetAll(); baseEngines();
    const pages: string[] = [];
    respond(OPENAI_URL, 'boom', 500);
    pages.push(await thrown(async () =>
      synth.synthesize(engines.get('openai1'), mkRequest('a', 'nova'), 'mem/b8/err1.mp3')));
    pages.push(await thrown(async () =>
      synth.synthesize(mkVoice('openai1'), 'a', 'mem/b8/err2.mp3')));
    pages.push('FILES ' + FILEIO.fileTable.size + ' DIRS ' + FILEIO.dirTable.size);
    pages.push(await thrown(async () =>
      synth.synthesize(engines.get('bad1'), mkRequest('a', 'nova'), 'mem/b8/err3.mp3')));
    pages.push(await thrown(async () =>
      synth.synthesize(mkVoice('nokey1'), 'a', 'mem/b8/err4.mp3')));
    push('10 错误传播面', pages);
  }

  const target = join(REPO, 'out', 'case', 'readaloud-cloud-tts-synth', 'actual.json');
  mkdirSync(join(REPO, 'out', 'case', 'readaloud-cloud-tts-synth'), { recursive: true });
  writeFileSync(target, JSON.stringify(out, null, 2) + '\n');
  process.stdout.write(JSON.stringify({ ok: true, scenarios: out.length, pages: out.reduce((n, s) => n + s.pages.length, 0), target }) + '\n');
}

await main();
